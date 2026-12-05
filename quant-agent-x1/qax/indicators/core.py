"""(promoted from the V0.1 prototype, unchanged logic) dependency-free reference indicators (batch + streaming).

Purpose: prove that QUANT AGENT X1 can compute its core indicators with the Python standard
library only (Termux fallback when NumPy/TA-Lib are unavailable), with results equal to TA-Lib
and with incremental (streaming) results equal to batch results.

Conventions follow TA-Lib's defaults so parity can be tested:
  * SMA(n): first value at index n-1.
  * EMA(n): seeded with SMA of the first n values at index n-1, then k = 2/(n+1).
  * RSI(n): Wilder; first value at index n (average of the first n changes), then Wilder smoothing.
  * ATR(n): Wilder; TR undefined at index 0; first value at index n = mean(TR[1..n]).
Warm-up positions are None. Every function is causal: output[i] depends on input[:i+1] only.
"""

from __future__ import annotations

from collections import deque
from typing import Optional, Sequence

Num = Optional[float]


# ----------------------------------------------------------------------------------------------
# streaming (incremental) calculators - the batch functions are defined in terms of these, so a
# separate batch/stream equality test still guards against state bugs (see tests/v01).
# ----------------------------------------------------------------------------------------------
class SMA:
    def __init__(self, n: int):
        if n < 1:
            raise ValueError("n must be >= 1")
        self.n = n
        self._win: deque[float] = deque()
        self._sum = 0.0

    def update(self, x: float) -> Num:
        self._win.append(x)
        self._sum += x
        if len(self._win) > self.n:
            self._sum -= self._win.popleft()
        self._count = getattr(self, "_count", 0) + 1
        if self._count % 1024 == 0:  # resync to stop floating-point drift of the running sum
            self._sum = sum(self._win)
        if len(self._win) < self.n:
            return None
        return self._sum / self.n


class EMA:
    def __init__(self, n: int):
        if n < 1:
            raise ValueError("n must be >= 1")
        self.n = n
        self.k = 2.0 / (n + 1.0)
        self._seed: list[float] = []
        self.value: Num = None

    def update(self, x: float) -> Num:
        if self.value is None:
            self._seed.append(x)
            if len(self._seed) == self.n:
                self.value = sum(self._seed) / self.n
                self._seed = []
            return self.value
        self.value = (x - self.value) * self.k + self.value
        return self.value


class RSI:
    def __init__(self, n: int):
        if n < 1:
            raise ValueError("n must be >= 1")
        self.n = n
        self._prev: Num = None
        self._gains: list[float] = []
        self._losses: list[float] = []
        self._ag: Num = None
        self._al: Num = None

    @staticmethod
    def _rsi(ag: float, al: float) -> float:
        tot = ag + al
        return 0.0 if tot == 0.0 else 100.0 * ag / tot

    def update(self, x: float) -> Num:
        if self._prev is None:
            self._prev = x
            return None
        ch = x - self._prev
        self._prev = x
        g, l = (ch, 0.0) if ch > 0 else (0.0, -ch)
        if self._ag is None:
            self._gains.append(g)
            self._losses.append(l)
            if len(self._gains) < self.n:
                return None
            self._ag = sum(self._gains) / self.n
            self._al = sum(self._losses) / self.n
            self._gains, self._losses = [], []
            return self._rsi(self._ag, self._al)
        n = self.n
        self._ag = (self._ag * (n - 1) + g) / n
        self._al = (self._al * (n - 1) + l) / n
        return self._rsi(self._ag, self._al)


class ATR:
    def __init__(self, n: int):
        if n < 1:
            raise ValueError("n must be >= 1")
        self.n = n
        self._prev_close: Num = None
        self._trs: list[float] = []
        self.value: Num = None

    def update(self, high: float, low: float, close: float) -> Num:
        if high < low:
            raise ValueError("high < low: invalid bar must be rejected by data validation, not repaired")
        if self._prev_close is None:
            self._prev_close = close
            return None
        pc = self._prev_close
        tr = max(high - low, abs(high - pc), abs(low - pc))
        self._prev_close = close
        if self.value is None:
            self._trs.append(tr)
            if len(self._trs) == self.n:
                self.value = sum(self._trs) / self.n
                self._trs = []
            return self.value
        self.value = (self.value * (self.n - 1) + tr) / self.n
        return self.value


# ----------------------------------------------------------------------------------------------
# batch API
# ----------------------------------------------------------------------------------------------
def sma(x: Sequence[float], n: int) -> list[Num]:
    s = SMA(n)
    return [s.update(float(v)) for v in x]


def ema(x: Sequence[float], n: int) -> list[Num]:
    s = EMA(n)
    return [s.update(float(v)) for v in x]


def rsi(x: Sequence[float], n: int) -> list[Num]:
    s = RSI(n)
    return [s.update(float(v)) for v in x]


def atr(high: Sequence[float], low: Sequence[float], close: Sequence[float], n: int) -> list[Num]:
    s = ATR(n)
    return [s.update(float(h), float(l), float(c)) for h, l, c in zip(high, low, close)]
