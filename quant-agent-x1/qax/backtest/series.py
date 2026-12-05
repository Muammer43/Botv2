"""Columnar bid/ask price series for the backtest engine (one timeframe)."""

from __future__ import annotations

from array import array
from dataclasses import dataclass, field

from ..core.errors import DataError
from ..core.timeutil import tf_ms
from ..data.bar import FLAG_OUT_OF_SESSION
from ..data.calendar import classify_gap
from ..data.resample import resample

FIELDS = ("bo", "bh", "bl", "bc", "ao", "ah", "al", "ac")


@dataclass
class PriceSeries:
    tf: str
    ts: array = field(default_factory=lambda: array("q"))
    bo: array = field(default_factory=lambda: array("d"))
    bh: array = field(default_factory=lambda: array("d"))
    bl: array = field(default_factory=lambda: array("d"))
    bc: array = field(default_factory=lambda: array("d"))
    ao: array = field(default_factory=lambda: array("d"))
    ah: array = field(default_factory=lambda: array("d"))
    al: array = field(default_factory=lambda: array("d"))
    ac: array = field(default_factory=lambda: array("d"))
    brk: array = field(default_factory=lambda: array("b"))  # 1 = unexpected data gap before this bar

    def __len__(self) -> int:
        return len(self.ts)

    def mid_c(self, i: int) -> float:
        return (self.bc[i] + self.ac[i]) / 2

    def mid(self, name: str, i: int) -> float:
        return (getattr(self, "b" + name)[i] + getattr(self, "a" + name)[i]) / 2

    def append(self, ts, bo, bh, bl, bc, ao, ah, al, ac, brk=0) -> None:
        if len(self.ts) and ts <= self.ts[-1]:
            raise DataError("bars must be strictly ascending")
        self.ts.append(ts)
        for f, v in zip(FIELDS, (bo, bh, bl, bc, ao, ah, al, ac)):
            getattr(self, f).append(v)
        self.brk.append(brk)

    def head(self, n: int) -> "PriceSeries":
        out = PriceSeries(self.tf)
        for f in ("ts",) + FIELDS + ("brk",):
            setattr(out, f, getattr(self, f)[:n])
        return out


def from_bars(bars, tf: str) -> PriceSeries:
    """bars: Bar (M15) or HTFBar objects with bid/ask fields, ascending."""
    ps = PriceSeries(tf)
    step = tf_ms(tf)
    prev = None
    for b in bars:
        if b.basis != "bid_ask":
            raise DataError("backtest needs bid/ask bars (apply the spread model to mid data first)")
        brk = 0 if prev is None else int(classify_gap(prev, b.ts, step)[0] == "unexpected")
        ps.append(b.ts, b.bo, b.bh, b.bl, b.bc, b.ao, b.ah, b.al, b.ac, brk)
        prev = b.ts
    return ps


def from_view(view, tf: str) -> PriceSeries:
    m15 = (b for b in view.bars(tf="M15") if not (b.flags & FLAG_OUT_OF_SESSION))
    bars = m15 if tf == "M15" else resample(m15, tf, asof=view.end)
    return from_bars(bars, tf)
