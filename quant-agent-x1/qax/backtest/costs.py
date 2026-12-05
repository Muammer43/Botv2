"""XAU/USD cost model: real bid/ask spread (optionally widened), commission, slippage, swap."""

from __future__ import annotations

from dataclasses import dataclass, replace
from datetime import datetime, timedelta
from functools import lru_cache

from ..core.timeutil import NY, UTC


@dataclass(frozen=True)
class CostModel:
    commission_per_oz_side: float = 0.035
    slippage_per_oz: float = 0.02
    slippage_atr_fraction: float = 0.01
    swap_long_rate: float = 0.055
    swap_short_rate: float = 0.015
    swap_triple_weekday: int = 2
    spread_mult: float = 1.0
    broker_leverage: float = 20.0
    stop_out_level: float = 0.5

    @classmethod
    def from_config(cls, cfg) -> "CostModel":
        c = cfg["costs"]
        return cls(c["commission_usd_per_oz_per_side"], c["slippage_usd_per_oz"], c["slippage_atr_fraction"],
                   c["swap_long_annual_rate"], c["swap_short_annual_rate"], int(c["swap_triple_weekday"]), 1.0,
                   float(c["broker_leverage"]), float(c.get("stop_out_margin_level", 0.5)))

    def stressed(self, k: float) -> "CostModel":
        """All cost components multiplied by k (spread via its half-width around mid)."""
        return replace(self, commission_per_oz_side=self.commission_per_oz_side * k,
                       slippage_per_oz=self.slippage_per_oz * k, slippage_atr_fraction=self.slippage_atr_fraction * k,
                       swap_long_rate=self.swap_long_rate * k, swap_short_rate=self.swap_short_rate * k,
                       spread_mult=self.spread_mult * k)

    def slippage(self, atr_value: float | None) -> float:
        return self.slippage_per_oz + self.slippage_atr_fraction * (atr_value or 0.0)

    def quote(self, bid: float, ask: float) -> tuple[float, float]:
        """Bid/ask after spread widening around mid."""
        if self.spread_mult == 1.0:
            return bid, ask
        mid, half = (bid + ask) / 2, (ask - bid) / 2 * self.spread_mult
        return mid - half, mid + half

    def swap_per_night(self, direction: int, units: float, price: float) -> float:
        rate = self.swap_long_rate if direction > 0 else self.swap_short_rate
        return units * price * rate / 360


@lru_cache(maxsize=8192)
def _rollover_ms(d) -> int:
    return int(datetime(d.year, d.month, d.day, 17, tzinfo=NY).timestamp() * 1000)


def rollovers_between(a_ms: int, b_ms: int, triple_weekday: int = 2) -> int:
    """Number of swap nights charged for holding across (a, b]: one per 17:00 NY rollover Mon-Fri,
    three on `triple_weekday` (covers the weekend)."""
    if b_ms <= a_ms:
        return 0
    d = datetime.fromtimestamp(a_ms / 1000, tz=UTC).astimezone(NY).date()
    end = datetime.fromtimestamp(b_ms / 1000, tz=UTC).astimezone(NY).date()
    n = 0
    while d <= end:
        if d.weekday() < 5:
            r = _rollover_ms(d)
            if a_ms < r <= b_ms:
                n += 3 if d.weekday() == triple_weekday else 1
        d += timedelta(days=1)
    return n
