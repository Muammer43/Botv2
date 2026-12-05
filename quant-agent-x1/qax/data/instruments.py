"""Instrument specifications (values come from config; these are the documented defaults)."""

from __future__ import annotations

from dataclasses import dataclass


@dataclass(frozen=True)
class Instrument:
    symbol: str
    contract_size_oz: float = 100.0
    unit_step_oz: float = 1.0
    min_units_oz: float = 1.0
    price_tick: float = 0.01

    @classmethod
    def from_config(cls, cfg, symbol: str) -> "Instrument":
        s = cfg.get(f"instrument.{symbol}") or {}
        return cls(symbol=symbol, **{k: float(v) for k, v in s.items()})
