"""Normalised bar record used by every provider before storage."""

from __future__ import annotations

from dataclasses import dataclass
from typing import Optional


@dataclass
class Bar:
    symbol: str
    tf: str
    ts: int  # open time, epoch ms UTC
    basis: str  # "bid_ask" | "mid"
    source: str
    bo: Optional[float] = None
    bh: Optional[float] = None
    bl: Optional[float] = None
    bc: Optional[float] = None
    ao: Optional[float] = None
    ah: Optional[float] = None
    al: Optional[float] = None
    ac: Optional[float] = None
    mo: Optional[float] = None
    mh: Optional[float] = None
    ml: Optional[float] = None
    mc: Optional[float] = None
    flags: int = 0

    PRICE_FIELDS = ("bo", "bh", "bl", "bc", "ao", "ah", "al", "ac", "mo", "mh", "ml", "mc")

    def prices(self) -> tuple:
        return tuple(getattr(self, f) for f in self.PRICE_FIELDS)

    def mid(self) -> tuple[float, float, float, float]:
        if self.basis == "mid":
            return self.mo, self.mh, self.ml, self.mc
        return ((self.bo + self.ao) / 2, (self.bh + self.ah) / 2, (self.bl + self.al) / 2, (self.bc + self.ac) / 2)

    def close_mid(self) -> float:
        return self.mc if self.basis == "mid" else (self.bc + self.ac) / 2


FLAG_OUTLIER = 1
FLAG_ZERO_RANGE = 2
FLAG_OUT_OF_SESSION = 4
FLAG_WIDE_SPREAD = 8
FLAG_NAMES = {FLAG_OUTLIER: "outlier", FLAG_ZERO_RANGE: "zero_range", FLAG_OUT_OF_SESSION: "out_of_session",
              FLAG_WIDE_SPREAD: "wide_spread"}
