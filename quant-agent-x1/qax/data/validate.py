"""Bar validation: reject what is impossible, flag what is suspicious, never repair.

Rejection reasons (bar is not stored): missing/non-finite/non-positive prices, inconsistent OHLC,
ask < bid, timestamp not aligned to the timeframe, basis/field mismatch, and - for live/mid sources -
bars in a closed market (indicative quotes).
Flags (bar is stored with a bit set): zero range, out-of-session bar from a historical bid/ask
source, wide spread, outlier move vs previous bar (set by the importer which knows the previous bar).
"""

from __future__ import annotations

import math

from ..core.timeutil import tf_ms
from . import calendar
from .bar import FLAG_OUT_OF_SESSION, FLAG_WIDE_SPREAD, FLAG_ZERO_RANGE, Bar

WIDE_SPREAD_FRACTION = 0.002  # 20 bp of price (~7.6 $ at 3800 $) -> flag only


def _ohlc_ok(o, h, l, c) -> bool:
    return h >= max(o, c) and l <= min(o, c) and h >= l > 0


def validate(bar: Bar, reject_closed_market: bool) -> tuple[list[str], list[tuple[int, str]]]:
    """Returns (rejection_reasons, [(flag_bit, detail)])."""
    rej: list[str] = []
    flags: list[tuple[int, str]] = []
    if bar.ts % tf_ms(bar.tf):
        rej.append(f"misaligned_ts:{bar.ts}")
    groups = {"bid_ask": (("bo", "bh", "bl", "bc"), ("ao", "ah", "al", "ac")), "mid": (("mo", "mh", "ml", "mc"),)}
    if bar.basis not in groups:
        return [f"unknown_basis:{bar.basis}"], []
    used = {f for g in groups[bar.basis] for f in g}
    for f in Bar.PRICE_FIELDS:
        v = getattr(bar, f)
        if f in used:
            if v is None or not isinstance(v, (int, float)) or not math.isfinite(v) or v <= 0:
                rej.append(f"bad_price:{f}={v!r}")
        elif v is not None:
            rej.append(f"unexpected_field:{f}")
    if rej:
        return rej, flags
    for g in groups[bar.basis]:
        o, h, l, c = (getattr(bar, f) for f in g)
        if not _ohlc_ok(o, h, l, c):
            rej.append(f"ohlc_inconsistent:{g[0][0]} o={o} h={h} l={l} c={c}")
        elif h == l:
            flags.append((FLAG_ZERO_RANGE, f"{g[0][0]} zero range"))
    if bar.basis == "bid_ask" and not rej:
        for b, a in (("bo", "ao"), ("bh", "ah"), ("bl", "al"), ("bc", "ac")):
            if getattr(bar, a) < getattr(bar, b):
                rej.append(f"ask_below_bid:{a}<{b}")
        sp = bar.ac - bar.bc
        if not rej and sp > WIDE_SPREAD_FRACTION * bar.bc:
            flags.append((FLAG_WIDE_SPREAD, f"close spread {sp:.2f}"))
    state = calendar.session_state(bar.ts)
    if state == "closed":
        if reject_closed_market:
            rej.append("closed_market_indicative_quote")
        else:
            flags.append((FLAG_OUT_OF_SESSION, "bar outside the modelled session"))
    return rej, flags
