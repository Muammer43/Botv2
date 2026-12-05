"""Strategy core interface and reference strategies.

A strategy is a pure decision function called at the CLOSE of bar i. It sees the past only through
`Context`, whose accessors take a non-negative lag (0 = the bar that just closed): reading the
future is impossible by construction (negative lag -> LookAheadError). Strategies return an
Intent; they never size positions, never touch the account and never perform I/O.
Allowed imports for strategy code: this module, math, hashlib (enforced by a test).
"""

from __future__ import annotations

import hashlib
from dataclasses import dataclass
from typing import Optional


class LookAheadError(RuntimeError):
    pass


@dataclass(frozen=True)
class Enter:
    direction: int                     # +1 long, -1 short
    stop_distance: float               # price distance from the fill price (> 0)
    target_distance: Optional[float] = None
    max_bars: Optional[int] = None     # time exit: market exit at the open after this many closed bars


@dataclass(frozen=True)
class Exit:
    reason: str = "signal"


@dataclass(frozen=True)
class PositionInfo:
    direction: int
    units: float
    entry_price: float
    bars_held: int


class Context:
    __slots__ = ("_ps", "_feat", "i", "position", "ts")

    def __init__(self, ps, feat, i, position):
        self._ps, self._feat, self.i, self.position = ps, feat, i, position
        self.ts = ps.ts[i]

    def _idx(self, lag: int) -> int:
        if lag < 0:
            raise LookAheadError("negative lag would read the future")
        j = self.i - lag
        if j < 0:
            raise IndexError("not enough history")
        return j

    def mid(self, field: str, lag: int = 0) -> float:
        j = self._idx(lag)
        return (getattr(self._ps, "b" + field)[j] + getattr(self._ps, "a" + field)[j]) / 2

    def close(self, lag: int = 0) -> float:
        return self.mid("c", lag)

    def feature(self, name: str, lag: int = 0):
        return self._feat[name][self._idx(lag)]

    def gap_before(self, lag: int = 0) -> bool:
        return bool(self._ps.brk[self._idx(lag)])

    def history(self) -> int:
        return self.i + 1


class Strategy:
    name = "base"
    benchmark = False  # True only for buy-and-hold: sized by notional, exempt from the per-trade risk rule

    def params(self) -> dict:
        return {}

    def decide(self, ctx: Context):
        raise NotImplementedError


class BuyAndHold(Strategy):
    """Benchmark: long 1x notional from the first bar to the end. Not a strategy candidate."""
    name = "buy_and_hold"
    benchmark = True

    def decide(self, ctx):
        if ctx.position is None and ctx.i == 0:
            return Enter(1, stop_distance=float("inf"))
        return None


class RandomEntry(Strategy):
    """Null model: when flat, enter with probability p in a random direction (deterministic hash of
    seed and bar time, so restarts and re-runs reproduce it). Stop/target in ATR, time exit."""
    name = "random_entry"

    def __init__(self, seed: int = 0, p: float = 0.02, stop_atr: float = 2.0, target_atr: float = 3.0, max_bars: int = 20):
        self.seed, self.p, self.stop_atr, self.target_atr, self.max_bars = seed, p, stop_atr, target_atr, max_bars

    def params(self):
        return {"seed": self.seed, "p": self.p, "stop_atr": self.stop_atr, "target_atr": self.target_atr, "max_bars": self.max_bars}

    def _u(self, ts: int, salt: str) -> float:
        h = hashlib.sha256(f"{self.seed}:{ts}:{salt}".encode()).digest()
        return int.from_bytes(h[:8], "big") / 2 ** 64

    def decide(self, ctx):
        a = ctx.feature("atr14")
        if ctx.position is not None or a is None or self._u(ctx.ts, "enter") >= self.p:
            return None
        d = 1 if self._u(ctx.ts, "dir") < 0.5 else -1
        return Enter(d, self.stop_atr * a, self.target_atr * a, self.max_bars)


class PivotBreakout(Strategy):
    """Reference rule (not a validated strategy): close crosses the most recent confirmed swing
    high (low) known at the previous close -> enter long (short); stop k*ATR; time exit."""
    name = "pivot_breakout"

    def __init__(self, stop_atr: float = 2.0, max_bars: int = 5, longs: bool = True, shorts: bool = True):
        self.stop_atr, self.max_bars, self.longs, self.shorts = stop_atr, max_bars, longs, shorts

    def params(self):
        return {"stop_atr": self.stop_atr, "max_bars": self.max_bars, "longs": self.longs, "shorts": self.shorts,
                "pivot_left_right": 5}

    def decide(self, ctx):
        if ctx.position is not None or ctx.i < 1 or ctx.gap_before(0):
            return None
        a = ctx.feature("atr14")
        if a is None:
            return None
        hi, lo = ctx.feature("swing_high", 1), ctx.feature("swing_low", 1)
        c, c1 = ctx.close(0), ctx.close(1)
        if self.longs and hi is not None and c > hi >= c1:
            return Enter(1, self.stop_atr * a, None, self.max_bars)
        if self.shorts and lo is not None and c < lo <= c1:
            return Enter(-1, self.stop_atr * a, None, self.max_bars)
        return None
