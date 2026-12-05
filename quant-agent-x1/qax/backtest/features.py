"""Causal feature arrays. feature[i] uses bars 0..i only (tested: prefix invariance and
batch == streaming). Only + - * / and comparisons are used, so results are bit-identical across
platforms (no libm transcendental functions)."""

from __future__ import annotations

from ..indicators.core import ATR
from ..indicators.pivots import confirmed_pivots


def atr(ps, n: int = 14) -> list:
    a = ATR(n)
    out = []
    for i in range(len(ps)):
        prev = ps.mid_c(i - 1) if i else ps.mid_c(i)
        out.append(a.update(ps.mid("h", i), ps.mid("l", i), prev))
    return out


def swing_levels(ps, left: int = 5, right: int = 5) -> tuple[list, list]:
    """Most recent confirmed swing high / low KNOWN at the close of bar i (confirmed_index <= i)."""
    hs = [ps.mid("h", i) for i in range(len(ps))]
    ls = [ps.mid("l", i) for i in range(len(ps))]
    piv = sorted(confirmed_pivots(hs, ls, left, right), key=lambda p: p.confirmed_index)
    hi, lo = [None] * len(ps), [None] * len(ps)
    cur_h = cur_l = None
    k = 0
    for i in range(len(ps)):
        while k < len(piv) and piv[k].confirmed_index <= i:
            if piv[k].kind == "high":
                cur_h = piv[k].price
            else:
                cur_l = piv[k].price
            k += 1
        hi[i], lo[i] = cur_h, cur_l
    return hi, lo


def standard(ps) -> dict[str, list]:
    hi, lo = swing_levels(ps)
    return {"atr14": atr(ps, 14), "swing_high": hi, "swing_low": lo}
