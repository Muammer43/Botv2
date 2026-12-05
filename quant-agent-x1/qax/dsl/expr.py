"""Whitelisted, causal expression language for strategy rules.

Source text uses a tiny subset of Python *expression* syntax. It is parsed with `ast.parse(...,
mode="eval")` (parsing never executes anything) and every node is checked against a whitelist;
the result is compiled into our own node objects. There is no eval/exec, no attribute access,
no subscripts, no strings, no keyword arguments, no names outside the tables below.

Evaluation is columnar: an expression evaluates to one value per bar of a price series, and the
value at bar i uses bars 0..i only (every primitive is causal; tested by prefix invariance).
Future-reading operators do not exist: `lag(x, k)` requires a constant 1 <= k <= 500.
Missing values are None; arithmetic with None is None, a comparison with None is False.

Only + - * / , comparisons and sqrt (IEEE-754 correctly rounded) are used, so results are
bit-identical across platforms.
"""

from __future__ import annotations

import ast
import math
from bisect import bisect_left, insort
from collections import deque
from datetime import datetime

from ..core.timeutil import NY, UTC

MAX_SOURCE = 600
MAX_NODES = 120
MAX_DEPTH = 16
MAX_WINDOW = 500
MAX_LOOKBACK = 1500
DSL_VERSION = "1"


class DSLError(ValueError):
    pass


# ---------------------------------------------------------------------------------------------
# Frame: base series derived from a PriceSeries (+ standard features). All causal.
# ---------------------------------------------------------------------------------------------
NUM_VARS = {
    "open", "high", "low", "close", "spread", "range", "ret", "atr", "swing_high", "swing_low",
    "hour", "minute", "dow", "bar_of_day", "day_open", "day_high", "day_low",
    "prev_day_high", "prev_day_low", "prev_day_close", "asia_high", "asia_low",
}
BOOL_VARS = {"gap", "sess_asia", "sess_london", "sess_ny_am", "sess_ny_pm", "sess_rollover"}
VAR_LOOKBACK = {"ret": 1, "atr": 14}


class Frame:
    """Holds base arrays for one PriceSeries and memoises evaluated sub-expressions."""

    def __init__(self, ps, features: dict | None = None):
        from ..backtest.features import standard
        from ..research.analyses import session_of
        self.ps, self.n = ps, len(ps)
        feats = features or standard(ps)
        n = self.n
        mid = lambda f: [(getattr(ps, "b" + f)[i] + getattr(ps, "a" + f)[i]) / 2 for i in range(n)]  # noqa: E731
        o, h, l, c = mid("o"), mid("h"), mid("l"), mid("c")
        base = {"open": o, "high": h, "low": l, "close": c,
                "spread": [ps.ac[i] - ps.bc[i] for i in range(n)],
                "range": [h[i] - l[i] for i in range(n)],
                "ret": [None] + [c[i] / c[i - 1] - 1 for i in range(1, n)],
                "atr": list(feats["atr14"]), "swing_high": list(feats["swing_high"]), "swing_low": list(feats["swing_low"]),
                "gap": [bool(x) for x in ps.brk]}
        hour, minute, dow, sess, tday = [], [], [], [], []
        for t in ps.ts:
            ny = datetime.fromtimestamp(t / 1000, tz=UTC).astimezone(NY)
            hour.append(ny.hour); minute.append(ny.minute); dow.append(ny.weekday())
            sess.append(session_of(t))
            # trading day: rolls at 17:00 New York (approximate for H4 bars straddling the roll)
            tday.append(ny.date().toordinal() + (1 if ny.hour >= 17 else 0))
        base.update(hour=hour, minute=minute, dow=dow)
        for s in ("asia", "london", "ny_am", "ny_pm", "rollover"):
            base["sess_" + s] = [x == s for x in sess]
        # per trading-day levels (current day so far; previous completed day; Asia range once Asia is over)
        keys = ("bar_of_day", "day_open", "day_high", "day_low", "prev_day_high", "prev_day_low",
                "prev_day_close", "asia_high", "asia_low")
        cols = {k: [None] * n for k in keys}
        cur = None
        dh = dl = do = None
        ph = pl = pc = None
        ah = al = None
        k = 0
        asia_done = False
        for i in range(n):
            if tday[i] != cur:
                if cur is not None:
                    ph, pl, pc = dh, dl, c[i - 1]
                cur, do, dh, dl, k = tday[i], o[i], h[i], l[i], 0
                ah = al = None
                asia_done = False
            else:
                dh, dl, k = max(dh, h[i]), min(dl, l[i]), k + 1
            if sess[i] == "asia" and not asia_done:
                ah = h[i] if ah is None else max(ah, h[i])
                al = l[i] if al is None else min(al, l[i])
            elif sess[i] != "rollover" and ah is not None:
                asia_done = True
            vals = (k, do, dh, dl, ph, pl, pc, ah if asia_done else None, al if asia_done else None)
            for key, v in zip(keys, vals):
                cols[key][i] = v
        base.update(cols)
        self.base = base
        self.memo: dict[str, list] = {}

    def var(self, name: str) -> list:
        return self.base[name]


# ---------------------------------------------------------------------------------------------
# Causal primitives on lists (None = missing)
# ---------------------------------------------------------------------------------------------
_REANCHOR = 1024  # exact re-summation schedule (depends on the index only -> prefix invariant)


def _lag(x, k):
    return [None] * k + x[:-k] if k < len(x) else [None] * len(x)


def _rolling_sums(x, n, sq=False):
    """(sum, sumsq) of the last n values, or None if the window is short or holds a None."""
    out = [None] * len(x)
    s = q = 0.0
    nones = 0
    for i, v in enumerate(x):
        if v is None:
            nones += 1
        else:
            s += v
            q += v * v if sq else 0.0
        if i >= n:
            u = x[i - n]
            if u is None:
                nones -= 1
            else:
                s -= u
                q -= u * u if sq else 0.0
        if i % _REANCHOR == 0 and i >= n - 1 and nones == 0:  # periodic exact recomputation
            w = x[i - n + 1:i + 1]
            s = math.fsum(w)
            q = math.fsum(v * v for v in w) if sq else 0.0
        if i >= n - 1 and nones == 0:
            out[i] = (s, q)
    return out


def _sma(x, n):
    return [None if r is None else r[0] / n for r in _rolling_sums(x, n)]


def _std(x, n):
    out = []
    for r in _rolling_sums(x, n, sq=True):
        if r is None:
            out.append(None)
            continue
        s, q = r
        var = (q - s * s / n) / (n - 1)
        out.append(math.sqrt(var) if var > 0 else 0.0)
    return out


def _ema(x, n):
    a = 2.0 / (n + 1)
    out, cur, seed = [None] * len(x), None, []
    for i, v in enumerate(x):
        if v is None:
            cur, seed = None, []
            continue
        if cur is None:
            seed.append(v)
            if len(seed) == n:
                cur = sum(seed) / n
                out[i] = cur
            continue
        cur = cur + a * (v - cur)
        out[i] = cur
    return out


def _extreme(x, n, hi):
    out, dq, last_none = [None] * len(x), deque(), -1
    for i, v in enumerate(x):
        if v is None:
            last_none, dq = i, deque()
            continue
        while dq and ((x[dq[-1]] <= v) if hi else (x[dq[-1]] >= v)):
            dq.pop()
        dq.append(i)
        while dq[0] <= i - n:
            dq.popleft()
        if i - last_none >= n:
            out[i] = x[dq[0]]
    return out


def _roc(x, n):
    xl = _lag(x, n)
    return [None if a is None or b is None or b == 0 else a / b - 1 for a, b in zip(x, xl)]


def _rsi(x, n):
    out, ag, al, prev, seed = [None] * len(x), None, None, None, []
    for i, v in enumerate(x):
        if v is None or prev is None:
            prev, ag, al, seed = v, None, None, []
            continue
        d = v - prev
        prev = v
        g, l = (d, 0.0) if d > 0 else (0.0, -d)
        if ag is None:
            seed.append((g, l))
            if len(seed) < n:
                continue
            ag, al = sum(s[0] for s in seed) / n, sum(s[1] for s in seed) / n
        else:
            ag, al = (ag * (n - 1) + g) / n, (al * (n - 1) + l) / n
        out[i] = 100.0 if al == 0 else 100.0 - 100.0 / (1 + ag / al)
    return out


def _er(c, n):
    d = [None] + [abs(c[i] - c[i - 1]) for i in range(1, len(c))]
    path = [None if r is None else r[0] for r in _rolling_sums(d, n)]
    cl = _lag(c, n)
    return [None if p is None or b is None or p == 0 else abs(a - b) / p for a, b, p in zip(c, cl, path)]


def _pct_rank(x, n):
    """Share of the previous n values strictly below the current value (0..1)."""
    out, win, srt, nones = [None] * len(x), deque(), [], 0
    for i, v in enumerate(x):
        if len(win) == n and nones == 0 and v is not None:
            out[i] = bisect_left(srt, v) / n
        win.append(v)
        if v is None:
            nones += 1
        else:
            insort(srt, v)
        if len(win) > n:
            u = win.popleft()
            if u is None:
                nones -= 1
            else:
                del srt[bisect_left(srt, u)]
    return out


def _count(b, n):
    out, s = [None] * len(b), 0
    for i, v in enumerate(b):
        s += 1 if v else 0
        if i >= n:
            s -= 1 if b[i - n] else 0
        if i >= n - 1:
            out[i] = s
    return out


def _bars_since(b):
    out, last = [None] * len(b), None
    for i, v in enumerate(b):
        if v:
            last = i
        out[i] = None if last is None else i - last
    return out


def _zip(f, *xs):
    return [None if any(v is None for v in t) else f(*t) for t in zip(*xs)]


def _div(a, b):
    return [None if u is None or v is None or v == 0 else u / v for u, v in zip(a, b)]


# name -> (arg kinds, result kind, lookback(args), implementation(frame, evaluated args))
# arg kinds: "num", "bool", "int" (constant window/lag).
FUNCS = {
    "lag":        (("num", "int"), "num", lambda I, S: S[0] + I[0], lambda F, a: _lag(a[0], a[1])),
    "lagb":       (("bool", "int"), "bool", lambda I, S: S[0] + I[0], lambda F, a: [bool(v) for v in _lag(a[0], a[1])]),
    "sma":        (("num", "int"), "num", lambda I, S: S[0] + I[0] - 1, lambda F, a: _sma(a[0], a[1])),
    "ema":        (("num", "int"), "num", lambda I, S: S[0] + 3 * I[0], lambda F, a: _ema(a[0], a[1])),
    "std":        (("num", "int"), "num", lambda I, S: S[0] + I[0] - 1, lambda F, a: _std(a[0], a[1])),
    "zscore":     (("num", "int"), "num", lambda I, S: S[0] + I[0] - 1,
                   lambda F, a: _zip(lambda x, m, s: (x - m) / s if s > 0 else None, a[0], _sma(a[0], a[1]), _std(a[0], a[1]))),
    "highest":    (("num", "int"), "num", lambda I, S: S[0] + I[0] - 1, lambda F, a: _extreme(a[0], a[1], True)),
    "lowest":     (("num", "int"), "num", lambda I, S: S[0] + I[0] - 1, lambda F, a: _extreme(a[0], a[1], False)),
    "roc":        (("num", "int"), "num", lambda I, S: S[0] + I[0], lambda F, a: _roc(a[0], a[1])),
    "rsi":        (("num", "int"), "num", lambda I, S: S[0] + 3 * I[0], lambda F, a: _rsi(a[0], a[1])),
    "pct_rank":   (("num", "int"), "num", lambda I, S: S[0] + I[0], lambda F, a: _pct_rank(a[0], a[1])),
    "er":         (("int",), "num", lambda I, S: I[0], lambda F, a: _er(F.var("close"), a[0])),
    "count":      (("bool", "int"), "num", lambda I, S: S[0] + I[0] - 1, lambda F, a: _count(a[0], a[1])),
    "bars_since": (("bool",), "num", lambda I, S: S[0], lambda F, a: _bars_since(a[0])),
    "cross_above": (("num", "num"), "bool", lambda I, S: max(S) + 1,
                    lambda F, a: [bool(x is not None and y is not None and px is not None and py is not None and x > y and px <= py)
                                  for x, y, px, py in zip(a[0], a[1], _lag(a[0], 1), _lag(a[1], 1))]),
    "cross_below": (("num", "num"), "bool", lambda I, S: max(S) + 1,
                    lambda F, a: [bool(x is not None and y is not None and px is not None and py is not None and x < y and px >= py)
                                  for x, y, px, py in zip(a[0], a[1], _lag(a[0], 1), _lag(a[1], 1))]),
    "abs":        (("num",), "num", lambda I, S: S[0], lambda F, a: _zip(abs, a[0])),
    "sqrt":       (("num",), "num", lambda I, S: S[0], lambda F, a: _zip(lambda v: math.sqrt(v) if v >= 0 else None, a[0])),
    "min":        (("num", "num"), "num", lambda I, S: max(S), lambda F, a: _zip(min, a[0], a[1])),
    "max":        (("num", "num"), "num", lambda I, S: max(S), lambda F, a: _zip(max, a[0], a[1])),
}
INT_RANGE = {"lag": (1, MAX_WINDOW), "lagb": (1, MAX_WINDOW), "roc": (1, MAX_WINDOW), "count": (1, MAX_WINDOW)}  # others: 2..MAX_WINDOW

_BIN = {ast.Add: "+", ast.Sub: "-", ast.Mult: "*", ast.Div: "/"}
_CMP = {ast.Lt: "<", ast.LtE: "<=", ast.Gt: ">", ast.GtE: ">=", ast.Eq: "==", ast.NotEq: "!="}


# ---------------------------------------------------------------------------------------------
# Compiled nodes
# ---------------------------------------------------------------------------------------------
class Node:
    __slots__ = ("op", "args", "kind", "lookback", "key", "value")

    def __init__(self, op, args, kind, lookback, key, value=None):
        self.op, self.args, self.kind, self.lookback, self.key, self.value = op, args, kind, lookback, key, value

    def variables(self) -> set:
        if self.op == "var":
            return {self.value}
        out = set()
        for a in self.args:
            if isinstance(a, Node):
                out |= a.variables()
        if self.op == "call" and self.value == "er":
            out.add("close")
        return out

    def evaluate(self, F: Frame) -> list:
        m = F.memo.get(self.key)
        if m is not None:
            return m
        op = self.op
        if op == "const":
            r = [self.value] * F.n
        elif op == "var":
            r = F.var(self.value)
        elif op in ("+", "-", "*"):
            f = {"+": lambda a, b: a + b, "-": lambda a, b: a - b, "*": lambda a, b: a * b}[op]
            r = _zip(f, self.args[0].evaluate(F), self.args[1].evaluate(F))
        elif op == "/":
            r = _div(self.args[0].evaluate(F), self.args[1].evaluate(F))
        elif op == "neg":
            r = _zip(lambda a: -a, self.args[0].evaluate(F))
        elif op in _CMP.values():
            f = {"<": lambda a, b: a < b, "<=": lambda a, b: a <= b, ">": lambda a, b: a > b, ">=": lambda a, b: a >= b,
                 "==": lambda a, b: a == b, "!=": lambda a, b: a != b}[op]
            a, b = self.args[0].evaluate(F), self.args[1].evaluate(F)
            r = [u is not None and v is not None and f(u, v) for u, v in zip(a, b)]
        elif op == "and":
            vals = [a.evaluate(F) for a in self.args]
            r = [all(t) for t in zip(*vals)]
        elif op == "or":
            vals = [a.evaluate(F) for a in self.args]
            r = [any(t) for t in zip(*vals)]
        elif op == "not":
            r = [not v for v in self.args[0].evaluate(F)]
        elif op == "call":
            spec = FUNCS[self.value]
            ev = [a if isinstance(a, int) and not isinstance(a, Node) else a.evaluate(F) for a in self.args]
            r = spec[3](F, ev)
        else:  # pragma: no cover
            raise DSLError(f"unknown op {op}")
        F.memo[self.key] = r
        return r


class Expr:
    """A validated expression. `source` is the canonical text (stable for hashing)."""

    def __init__(self, root: Node):
        self.root = root
        self.source = root.key
        self.kind = root.kind
        self.lookback = root.lookback

    def evaluate(self, F: Frame) -> list:
        return self.root.evaluate(F)

    def variables(self) -> set:
        return self.root.variables()


def _count_nodes(t, depth=0):
    if depth > MAX_DEPTH:
        raise DSLError(f"expression nested deeper than {MAX_DEPTH}")
    n = 1
    for c in ast.iter_child_nodes(t):
        n += _count_nodes(c, depth + 1)
    return n


def _num_const(v) -> bool:
    return isinstance(v, (int, float)) and not isinstance(v, bool) and math.isfinite(v) and abs(v) <= 1e7


def _compile(t) -> Node:
    if isinstance(t, ast.Constant):
        if isinstance(t.value, bool):
            return Node("const", (), "bool", 0, repr(t.value), t.value)
        if not _num_const(t.value):
            raise DSLError(f"constant not allowed: {t.value!r}")
        v = float(t.value)
        return Node("const", (), "num", 0, repr(v), v)
    if isinstance(t, ast.Name):
        if t.id in NUM_VARS:
            return Node("var", (), "num", VAR_LOOKBACK.get(t.id, 0), t.id, t.id)
        if t.id in BOOL_VARS:
            return Node("var", (), "bool", 0, t.id, t.id)
        raise DSLError(f"unknown name {t.id!r}")
    if isinstance(t, ast.UnaryOp):
        a = _compile(t.operand)
        if isinstance(t.op, ast.USub):
            if a.kind != "num":
                raise DSLError("unary minus needs a number")
            if a.op == "const":
                return Node("const", (), "num", 0, repr(-a.value), -a.value)
            return Node("neg", (a,), "num", a.lookback, f"(-{a.key})")
        if isinstance(t.op, ast.Not):
            if a.kind != "bool":
                raise DSLError("'not' needs a condition")
            return Node("not", (a,), "bool", a.lookback, f"(not {a.key})")
        raise DSLError(f"operator not allowed: {type(t.op).__name__}")
    if isinstance(t, ast.BinOp):
        op = _BIN.get(type(t.op))
        if op is None:
            raise DSLError(f"operator not allowed: {type(t.op).__name__}")
        a, b = _compile(t.left), _compile(t.right)
        if a.kind != "num" or b.kind != "num":
            raise DSLError(f"'{op}' needs numbers")
        return Node(op, (a, b), "num", max(a.lookback, b.lookback), f"({a.key} {op} {b.key})")
    if isinstance(t, ast.BoolOp):
        op = "and" if isinstance(t.op, ast.And) else "or"
        args = [_compile(v) for v in t.values]
        if any(a.kind != "bool" for a in args):
            raise DSLError(f"'{op}' needs conditions")
        return Node(op, tuple(args), "bool", max(a.lookback for a in args), "(" + f" {op} ".join(a.key for a in args) + ")")
    if isinstance(t, ast.Compare):
        parts, left = [], _compile(t.left)
        for o, rt in zip(t.ops, t.comparators):
            op = _CMP.get(type(o))
            if op is None:
                raise DSLError(f"comparison not allowed: {type(o).__name__}")
            right = _compile(rt)
            if left.kind != "num" or right.kind != "num":
                raise DSLError("comparisons need numbers")
            parts.append(Node(op, (left, right), "bool", max(left.lookback, right.lookback), f"({left.key} {op} {right.key})"))
            left = right
        if len(parts) == 1:
            return parts[0]
        return Node("and", tuple(parts), "bool", max(p.lookback for p in parts), "(" + " and ".join(p.key for p in parts) + ")")
    if isinstance(t, ast.Call):
        if not isinstance(t.func, ast.Name) or t.func.id not in FUNCS:
            raise DSLError(f"function not allowed: {ast.dump(t.func)[:60]}")
        if t.keywords:
            raise DSLError("keyword arguments are not allowed")
        name = t.func.id
        kinds, rkind, lbf, _ = FUNCS[name]
        if len(t.args) != len(kinds):
            raise DSLError(f"{name}() takes {len(kinds)} arguments")
        args, ints, subs = [], [], []
        for a, k in zip(t.args, kinds):
            if isinstance(a, ast.Starred):
                raise DSLError("*args not allowed")
            if k == "int":
                if not (isinstance(a, ast.Constant) and isinstance(a.value, int) and not isinstance(a.value, bool)):
                    raise DSLError(f"{name}(): window/lag must be an integer constant")
                lo, hi = INT_RANGE.get(name, (2, MAX_WINDOW))
                if not lo <= a.value <= hi:
                    raise DSLError(f"{name}(): {a.value} outside [{lo}, {hi}]" + (" (a lag < 1 would read the future)" if name.startswith("lag") else ""))
                args.append(a.value); ints.append(a.value)
            else:
                c = _compile(a)
                if c.kind != k:
                    raise DSLError(f"{name}(): expected {k} argument")
                args.append(c); subs.append(c.lookback)
        lb = lbf(ints, subs)
        key = f"{name}(" + ", ".join(str(x) if isinstance(x, int) else x.key for x in args) + ")"
        return Node("call", tuple(args), rkind, lb, key, name)
    raise DSLError(f"syntax not allowed: {type(t).__name__}")


def parse(source: str, kind: str = "bool") -> Expr:
    if not isinstance(source, str):
        raise DSLError("expression must be text")
    if len(source) > MAX_SOURCE:
        raise DSLError(f"expression longer than {MAX_SOURCE} characters")
    if any(ch in source for ch in "\\'\"`;@[]{}#$"):  # quick reject of syntax we never accept
        raise DSLError("forbidden character in expression")
    try:
        tree = ast.parse(source.strip(), mode="eval")
    except (SyntaxError, ValueError, RecursionError, MemoryError) as e:
        raise DSLError(f"cannot parse expression: {type(e).__name__}") from None
    if _count_nodes(tree.body) > MAX_NODES:
        raise DSLError(f"expression has more than {MAX_NODES} nodes")
    root = _compile(tree.body)
    if root.kind != kind:
        raise DSLError(f"expected a {kind} expression, got {root.kind}")
    if root.lookback > MAX_LOOKBACK:
        raise DSLError(f"lookback {root.lookback} exceeds {MAX_LOOKBACK}")
    return Expr(root)
