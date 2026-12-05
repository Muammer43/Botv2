import ast
import math
import pathlib
import random
import sys
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "v04"))
from bthelpers import random_walk, series  # noqa: E402

from qax.backtest.series import PriceSeries  # noqa: E402
from qax.dsl import expr as X  # noqa: E402
from qax.dsl.expr import DSLError, Frame, parse  # noqa: E402

ROOT = pathlib.Path(__file__).resolve().parents[2]

ATTACKS = [
    "__import__('os').system('id')", "open('x')", "eval('1')", "exec('1')", "compile('1','','eval')",
    "close.__class__", "close.real > 0", "().__class__.__bases__", "[c for c in close]", "{1: 2}",
    "lambda: 1", "(x := 1)", "close[0] > 1", "close ** 2 > 1", "close // 2 > 1", "close % 2 > 1",
    "close << 1 > 1", "~close > 1", "close if gap else open > 1", "f'{close}'", "'a' == 'a'",
    "sma(close, n=3) > 1", "sma(*close) > 1", "lag(close, -1) > 1", "lag(close, 0) > 1", "lag(close, 1.5) > 1",
    "lag(close, True) > 1", "sma(close, 1) > 1", "sma(close, 501) > 1", "sma(close, lag(close,1)) > 1",
    "unknown > 1", "getattr(close, 'x') > 1", "globals() > 1", "close is open", "close in open",
    "not close", "close and gap", "sma(gap, 5) > 1", "gap > 1", "1e400 > close", "close > 1e9",
    "close > open;", "close > open\nimport os", "# x", "", "   ", "close > open" + " and close > open" * 200,
    "(" * 400 + "close > 1" + ")" * 400, "not " * 20 + "gap", "abs(" * 18 + "close" + ")" * 18 + " > 1", "-" * 5000 + "1 > 0", "close@open > 1", "\\x41",
]


@pytest.mark.parametrize("src", ATTACKS, ids=[f"attack{i:02d}" for i in range(len(ATTACKS))])
def test_dsl_rejects_unsafe_or_invalid_input(src):
    with pytest.raises(DSLError):
        parse(src)


def test_no_eval_exec_or_io_in_dsl_and_discovery():
    banned = {"eval", "exec", "compile", "__import__", "open", "system", "popen", "subprocess"}
    for pkg in ("dsl", "discovery"):
        for f in (ROOT / "qax" / pkg).glob("*.py"):
            tree = ast.parse(f.read_text())
            for node in ast.walk(tree):
                if isinstance(node, ast.Call):
                    name = getattr(node.func, "id", None) or getattr(node.func, "attr", None)
                    assert name not in banned, f"{f.name}: {name}"
                if isinstance(node, (ast.Import, ast.ImportFrom)):
                    mods = [a.name for a in node.names] + [getattr(node, "module", "") or ""]
                    assert not any(m.split(".")[0] in ("os", "subprocess", "socket", "urllib", "shutil", "pickle") for m in mods), f.name


def test_canonical_form_and_types():
    a = parse("close>lag( highest(high,20) ,1)and not gap")
    b = parse("(close > lag(highest(high, 20), 1)) and (not gap)")
    assert a.source == b.source and a.lookback == 20
    assert parse("1 < close < 2").source == "((1.0 < close) and (close < 2.0))"
    assert parse("atr * 2", kind="num").kind == "num"
    assert parse("zscore(roc(close, 4), 250) > 2").lookback == 253  # first valid value at index 4 + 249


def _frame(ps):
    return Frame(ps)


def _cut(ps, n):
    out = PriceSeries(ps.tf)
    for i in range(n):
        out.append(ps.ts[i], ps.bo[i], ps.bh[i], ps.bl[i], ps.bc[i], ps.ao[i], ps.ah[i], ps.al[i], ps.ac[i], ps.brk[i])
    return out


ALL_EXPRS = [
    "lag(close, 3)", "sma(close, 10)", "ema(close, 10)", "std(ret, 20)", "zscore(close, 30)", "highest(high, 15)",
    "lowest(low, 15)", "roc(close, 1)", "rsi(close, 14)", "pct_rank(range, 40)", "er(20)", "count(ret > 0, 5)",
    "bars_since(ret > 0.003)", "abs(ret)", "sqrt(range)", "min(open, close)", "max(open, close)", "atr / sma(atr, 50)",
    "spread", "swing_high", "swing_low", "hour", "minute", "dow", "bar_of_day", "day_open", "day_high", "day_low",
    "prev_day_high", "prev_day_low", "prev_day_close", "asia_high", "asia_low", "-close + 2 * open / high - low",
    "lag(highest(high, 20), 1) - close",
]
BOOL_EXPRS = ["cross_above(close, sma(close, 20))", "cross_below(close, ema(close, 5))", "sess_london and not gap",
              "sess_asia or sess_ny_am or sess_ny_pm or sess_rollover", "lagb(close > open, 2)"]


def test_every_primitive_is_causal_prefix_invariant():
    """Value at bar i must not change when bars after i are removed or altered (no look-ahead)."""
    ps = random_walk(1600, seed=5, tf="H1")
    full = _frame(ps)
    cuts = [37, 250, 801, 1100, 1599]
    for src in ALL_EXPRS + BOOL_EXPRS:
        kind = "bool" if src in BOOL_EXPRS else "num"
        e = parse(src, kind=kind)
        whole = e.evaluate(full)
        for n in cuts:
            part = e.evaluate(_frame(_cut(ps, n)))
            assert part == whole[:n], (src, n)


def test_future_bars_changed_do_not_change_past_values():
    ps = random_walk(1200, seed=9, tf="H1")
    alt = _cut(ps, 1200)
    rnd = random.Random(3)
    for i in range(700, 1200):  # scramble the future
        k = 1 + rnd.uniform(-0.05, 0.05)
        for f in ("bo", "bh", "bl", "bc", "ao", "ah", "al", "ac"):
            getattr(alt, f)[i] *= k
    for src in ALL_EXPRS:
        a, b = parse(src, "num").evaluate(_frame(ps)), parse(src, "num").evaluate(_frame(alt))
        assert a[:700] == b[:700], src


def test_known_values():
    rows = [(float(c), c + 0.5, c - 0.5, float(c)) for c in (1, 2, 3, 4, 5, 4, 3, 2, 1, 2)]
    F = Frame(series(rows, tf="H1", spread=0.0))
    ev = lambda s, k="num": parse(s, k).evaluate(F)  # noqa: E731
    assert ev("close") == [1, 2, 3, 4, 5, 4, 3, 2, 1, 2]
    assert ev("lag(close, 2)") == [None, None, 1, 2, 3, 4, 5, 4, 3, 2]
    assert ev("sma(close, 3)")[2:5] == [2.0, 3.0, 4.0] and ev("sma(close, 3)")[:2] == [None, None]
    assert ev("highest(close, 3)")[2:] == [3, 4, 5, 5, 5, 4, 3, 2]
    assert ev("lowest(close, 3)")[2:] == [1, 2, 3, 4, 3, 2, 1, 1]
    assert ev("count(ret > 0, 3)")[3:] == [3, 3, 2, 1, 0, 0, 1]
    assert ev("bars_since(ret < 0)")[4:] == [None, 0, 0, 0, 0, 1]
    assert ev("cross_above(close, 1.5)", "bool") == [False, True] + [False] * 7 + [True]
    assert ev("roc(close, 1)")[1] == 1.0 and ev("close / 0") == [None] * 10
    assert ev("er(4)")[4] == 1.0 and ev("er(4)")[6] == 0.0 and ev("er(4)")[7] == 0.5
    s = ev("std(close, 3)")
    assert s[2] == pytest.approx(1.0) and s[5] == pytest.approx(math.sqrt(1 / 3))
    r = ev("rsi(close, 2)")
    assert r[2] == 100.0 and r[:2] == [None, None]
    assert ev("pct_rank(close, 3)")[3:6] == [1.0, 1.0, pytest.approx(1 / 3)]  # 4 vs (3,4,5): only 3 strictly below
    assert ev("close > 3 and close < 5", "bool") == [False, False, False, True, False, True, False, False, False, False]


def test_none_semantics_comparisons_are_false():
    F = Frame(random_walk(50, seed=1, tf="H1"))
    assert parse("lag(close, 10) > 0").evaluate(F)[:10] == [False] * 10
    assert parse("not (lag(close, 10) > 0)").evaluate(F)[:10] == [True] * 10


def test_day_levels_and_asia_range():
    ps = random_walk(24 * 15, seed=4, tf="H1")
    F = Frame(ps)
    b = F.base
    from datetime import datetime
    from qax.core.timeutil import NY, UTC
    days = []
    for i, t in enumerate(ps.ts):
        ny = datetime.fromtimestamp(t / 1000, tz=UTC).astimezone(NY)
        days.append(ny.date().toordinal() + (1 if ny.hour >= 17 else 0))
    for i in range(1, len(ps)):
        if days[i] != days[i - 1]:
            j = i - 1
            k = j
            while k > 0 and days[k - 1] == days[j]:
                k -= 1
            assert b["prev_day_high"][i] == max(b["high"][k:j + 1])
            assert b["prev_day_low"][i] == min(b["low"][k:j + 1])
            assert b["day_open"][i] == b["open"][i] and b["bar_of_day"][i] == 0
    for i in range(len(ps)):
        if b["sess_asia"][i]:
            assert b["asia_high"][i] is None      # Asia range is only known after Asia ends
        if b["sess_london"][i]:
            assert b["asia_high"][i] is not None and b["asia_high"][i] >= b["asia_low"][i]


def test_rolling_sums_reanchor_is_exact_enough():
    xs = [2000.0 + (i % 97) * 0.37 for i in range(5000)]
    got = X._sma(xs, 50)
    for i in (49, 1023, 1024, 3000, 4999):
        assert got[i] == pytest.approx(sum(xs[i - 49:i + 1]) / 50, abs=1e-9)


def test_ema_and_rsi_reference_values():
    xs = [float(v) for v in (10, 11, 12, 13, 12, 11, 15, 16, 14, 13)]
    e = X._ema(xs, 3)
    assert e[:2] == [None, None] and e[2] == 11.0          # seeded with the SMA of the first 3
    a = 2 / 4
    ref = 11.0
    for i in range(3, 10):
        ref = ref + a * (xs[i] - ref)
        assert e[i] == pytest.approx(ref)
    assert X._ema([1.0, None, 2.0, 3.0, 4.0], 2) == [None, None, None, 2.5, pytest.approx(2.5 + 2 / 3 * 1.5)]
