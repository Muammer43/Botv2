"""Derive H1/H4 (or any multiple) from stored M15 bars, anchored at UTC 00:00.

No look-ahead: a higher-timeframe bar is emitted only once its bucket has ended (bucket end <= asof),
and carries `available_at` = bucket end. Emitted bars are prefix-invariant: feeding more M15 data
later never changes an HTF bar that was already emitted. `n` = number of M15 bars in the bucket
(fewer than tf/15m at session edges, holidays or data gaps).
"""

from __future__ import annotations

from dataclasses import dataclass
from typing import Iterable, Iterator, Optional

from ..core.timeutil import tf_ms
from .bar import Bar


@dataclass
class HTFBar:
    symbol: str
    tf: str
    ts: int
    available_at: int
    n: int
    basis: str  # "bid_ask" if every component bar had bid/ask, else "mid"
    mo: float
    mh: float
    ml: float
    mc: float
    bo: Optional[float] = None
    bh: Optional[float] = None
    bl: Optional[float] = None
    bc: Optional[float] = None
    ao: Optional[float] = None
    ah: Optional[float] = None
    al: Optional[float] = None
    ac: Optional[float] = None
    flags: int = 0


def _agg(symbol: str, tf: str, start: int, step: int, group: list[Bar]) -> HTFBar:
    mids = [b.mid() for b in group]
    out = HTFBar(symbol, tf, start, start + step, len(group), "mid",
                 mids[0][0], max(m[1] for m in mids), min(m[2] for m in mids), mids[-1][3])
    for b in group:
        out.flags |= b.flags
    if all(b.basis == "bid_ask" for b in group):
        out.basis = "bid_ask"
        out.bo, out.bc = group[0].bo, group[-1].bc
        out.bh, out.bl = max(b.bh for b in group), min(b.bl for b in group)
        out.ao, out.ac = group[0].ao, group[-1].ac
        out.ah, out.al = max(b.ah for b in group), min(b.al for b in group)
    return out


def resample(bars: Iterable[Bar], tf: str, asof: int | None = None, base_tf: str = "M15") -> Iterator[HTFBar]:
    """bars: ascending base-timeframe bars. asof: emit only buckets ending <= asof
    (default: close time of the last input bar)."""
    step, base = tf_ms(tf), tf_ms(base_tf)
    if step % base:
        raise ValueError(f"{tf} is not a multiple of {base_tf}")
    group: list[Bar] = []
    cur = None
    last_close = None
    sym = None
    for b in bars:
        if b.tf != base_tf:
            raise ValueError(f"expected {base_tf} bars, got {b.tf}")
        if last_close is not None and b.ts < last_close:
            raise ValueError("bars must be strictly ascending")
        last_close = b.ts + base
        sym = b.symbol
        bucket = b.ts - b.ts % step
        if cur is not None and bucket != cur:
            yield _agg(sym, tf, cur, step, group)
            group = []
        cur = bucket
        group.append(b)
    if group:
        limit = last_close if asof is None else asof
        if cur + step <= limit:
            yield _agg(sym, tf, cur, step, group)
