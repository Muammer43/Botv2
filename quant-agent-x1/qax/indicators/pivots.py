"""(promoted from the V0.1 prototype, unchanged logic) causal swing pivots with explicit confirmation delay.

Derived in idea from the TradingView "AI Agent Lens" Pine script (MIT), which uses
ta.pivothigh(high, L, R): a pivot at bar p is only KNOWN at bar p + R, after R right-hand bars
have closed. A backtest that marks the signal on bar p uses information from the future.

This module returns pivots as events stamped with BOTH indices:
    pivot_index      - bar where the extreme happened (for charts / research only)
    confirmed_index  - first bar at whose close the pivot is knowable (the ONLY index a
                       trading rule may use)

Tie rule (documented, conservative): a pivot high must be strictly greater than every bar in the
left and right windows; equal highs do not form a pivot. TradingView's exact tie behaviour has
not been verified against a live chart in V0.1.
"""

from __future__ import annotations

from dataclasses import dataclass
from typing import Sequence


@dataclass(frozen=True)
class Pivot:
    kind: str  # "high" | "low"
    price: float
    pivot_index: int
    confirmed_index: int


def confirmed_pivots(high: Sequence[float], low: Sequence[float], left: int, right: int) -> list[Pivot]:
    if left < 1 or right < 1:
        raise ValueError("left and right must be >= 1")
    n = len(high)
    out: list[Pivot] = []
    # evaluate at every bar t: the candidate pivot is p = t - right (exactly what a live system can do)
    for t in range(n):
        p = t - right
        if p - left < 0:
            continue
        hp, lp = high[p], low[p]
        if all(hp > high[j] for j in range(p - left, p)) and all(hp > high[j] for j in range(p + 1, t + 1)):
            out.append(Pivot("high", hp, p, t))
        if all(lp < low[j] for j in range(p - left, p)) and all(lp < low[j] for j in range(p + 1, t + 1)):
            out.append(Pivot("low", lp, p, t))
    return out


def known_levels_at(pivots: list[Pivot], t: int) -> tuple[float | None, float | None]:
    """Most recent confirmed swing high / low that a decision at the close of bar t may use."""
    hi = lo = None
    for pv in pivots:
        if pv.confirmed_index > t:
            break
        if pv.kind == "high":
            hi = pv.price
        else:
            lo = pv.price
    return hi, lo
