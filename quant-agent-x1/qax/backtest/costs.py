"""XAU/USD cost model: real bid/ask spread (optionally widened), commission, slippage, swap."""

from __future__ import annotations

from dataclasses import dataclass, field, replace
from datetime import date, datetime, timedelta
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
    # Financing model. "fixed": swap_long_rate / swap_short_rate p.a. (V0.4 behaviour, the default of
    # the dataclass so the frozen regression hash is unchanged). "rate_plus_markup": time-varying
    # benchmark rate r(day) from `rates` (FRED DFF): long pays r + long_markup, short pays
    # short_markup - r (a credit only if swap_allow_credit). "none": no financing (spot comparison).
    swap_model: str = "fixed"
    swap_long_markup: float = 0.025
    swap_short_markup: float = 0.015
    swap_allow_credit: bool = False
    swap_scale: float = 1.0
    rates: object = field(default=None, compare=False, repr=False)

    def __post_init__(self):
        if self.swap_model not in ("fixed", "rate_plus_markup", "none"):
            raise ValueError(f"unknown swap_model {self.swap_model}")
        if self.swap_model == "rate_plus_markup" and self.rates is None:
            raise ValueError("swap_model rate_plus_markup needs a RateTable (run: main.py sync-fred)")

    @classmethod
    def from_config(cls, cfg, rates=None) -> "CostModel":
        c = cfg["costs"]
        return cls(c["commission_usd_per_oz_per_side"], c["slippage_usd_per_oz"], c["slippage_atr_fraction"],
                   c["swap_long_annual_rate"], c["swap_short_annual_rate"], int(c["swap_triple_weekday"]), 1.0,
                   float(c["broker_leverage"]), float(c.get("stop_out_margin_level", 0.5)),
                   swap_model=c.get("swap_model", "fixed"), swap_long_markup=float(c.get("swap_long_markup", 0.025)),
                   swap_short_markup=float(c.get("swap_short_markup", 0.015)),
                   swap_allow_credit=bool(c.get("swap_allow_credit", False)), rates=rates)

    def describe(self) -> dict:
        d = {k: v for k, v in self.__dict__.items() if k != "rates"}
        if self.rates is not None:
            d["rates"] = self.rates.describe()
        return d

    def without_financing(self) -> "CostModel":
        return replace(self, swap_model="none", swap_long_rate=0.0, swap_short_rate=0.0)

    def stressed(self, k: float) -> "CostModel":
        """All cost components multiplied by k (spread via its half-width around mid)."""
        return replace(self, commission_per_oz_side=self.commission_per_oz_side * k,
                       slippage_per_oz=self.slippage_per_oz * k, slippage_atr_fraction=self.slippage_atr_fraction * k,
                       swap_long_rate=self.swap_long_rate * k, swap_short_rate=self.swap_short_rate * k,
                       swap_scale=self.swap_scale * k, spread_mult=self.spread_mult * k)

    def slippage(self, atr_value: float | None) -> float:
        return self.slippage_per_oz + self.slippage_atr_fraction * (atr_value or 0.0)

    def quote(self, bid: float, ask: float) -> tuple[float, float]:
        """Bid/ask after spread widening around mid."""
        if self.spread_mult == 1.0:
            return bid, ask
        mid, half = (bid + ask) / 2, (ask - bid) / 2 * self.spread_mult
        return mid - half, mid + half

    def annual_swap_rate(self, direction: int, day: date | None = None) -> float:
        """Financing rate p.a. charged (positive) or credited (negative) for one night on `day`."""
        if self.swap_model == "none":
            return 0.0
        if self.swap_model == "fixed":
            return self.swap_long_rate if direction > 0 else self.swap_short_rate
        r = self.rates.rate(day)
        rate = r + self.swap_long_markup if direction > 0 else self.swap_short_markup - r
        if not self.swap_allow_credit:
            rate = max(rate, 0.0)
        return rate * self.swap_scale if rate > 0 else rate  # stress scales charges, never credits

    def swap_per_night(self, direction: int, units: float, price: float, day: date | None = None) -> float:
        return units * price * self.annual_swap_rate(direction, day) / 360


@lru_cache(maxsize=8192)
def _rollover_ms(d) -> int:
    return int(datetime(d.year, d.month, d.day, 17, tzinfo=NY).timestamp() * 1000)


def rollover_days(a_ms: int, b_ms: int, triple_weekday: int = 2) -> list[tuple[date, int]]:
    """(NY date, nights) for each 17:00 NY rollover Mon-Fri in (a, b]; `triple_weekday` counts 3
    nights (covers the weekend)."""
    if b_ms <= a_ms:
        return []
    d = datetime.fromtimestamp(a_ms / 1000, tz=UTC).astimezone(NY).date()
    end = datetime.fromtimestamp(b_ms / 1000, tz=UTC).astimezone(NY).date()
    out = []
    while d <= end:
        if d.weekday() < 5:
            r = _rollover_ms(d)
            if a_ms < r <= b_ms:
                out.append((d, 3 if d.weekday() == triple_weekday else 1))
        d += timedelta(days=1)
    return out


def rollovers_between(a_ms: int, b_ms: int, triple_weekday: int = 2) -> int:
    """Number of swap nights charged for holding across (a, b]."""
    return sum(n for _, n in rollover_days(a_ms, b_ms, triple_weekday))
