"""Columnar price frame for research, built ONLY through a phase-limited DataView.

Prices: mid OHLC plus real bid/ask open and close (EV history has true bid/ask). Bars flagged
out-of-session are dropped (decision for V0.3, see report). `brk[i]` is True when data is missing
between bar i-1 and bar i inside a regular open session (an unexpected provider gap); horizon
statistics never span such a break.
"""

from __future__ import annotations

import math
from array import array
from dataclasses import dataclass, field

from ..core.errors import LockedDataError
from ..core.timeutil import tf_ms
from ..data.bar import FLAG_OUT_OF_SESSION
from ..data.calendar import classify_gap
from ..data.resample import resample


@dataclass
class Frame:
    tf: str
    phase: str
    ts: array = field(default_factory=lambda: array("q"))
    o: array = field(default_factory=lambda: array("d"))
    h: array = field(default_factory=lambda: array("d"))
    l: array = field(default_factory=lambda: array("d"))
    c: array = field(default_factory=lambda: array("d"))
    bid_o: array = field(default_factory=lambda: array("d"))
    ask_o: array = field(default_factory=lambda: array("d"))
    bid_c: array = field(default_factory=lambda: array("d"))
    ask_c: array = field(default_factory=lambda: array("d"))
    brk: array = field(default_factory=lambda: array("b"))
    dropped_out_of_session: int = 0
    partial_buckets: int = 0

    def __len__(self) -> int:
        return len(self.ts)

    def log_returns(self) -> tuple[list[float], list[int]]:
        """Close-to-close log returns (bps) between consecutive bars without a break; index of the later bar."""
        r, idx = [], []
        c = self.c
        for i in range(1, len(c)):
            if not self.brk[i]:
                r.append(1e4 * math.log(c[i] / c[i - 1]))
                idx.append(i)
        return r, idx

    def clean_until(self) -> list[int]:
        """nb[i] = index of the first break strictly after i (len if none): horizons must stay < nb[i]."""
        n = len(self)
        nb = [n] * n
        nxt = n
        for i in range(n - 1, -1, -1):
            nb[i] = nxt
            if self.brk[i]:
                nxt = i
        return nb


def build_frame(view, tf: str = "M15") -> Frame:
    if view.phase != "development":
        raise LockedDataError(f"V0.3 research may only use development data, got phase {view.phase!r}")
    fr = Frame(tf=tf, phase=view.phase)
    src = (b for b in view.bars(tf="M15") if not (b.flags & FLAG_OUT_OF_SESSION) or _count(fr))
    if tf == "M15":
        bars = src
    else:
        bars = resample(src, tf, asof=view.end)
    step = tf_ms(tf)
    full = step // tf_ms("M15")
    prev = None
    for b in bars:
        if b.basis != "bid_ask":
            continue  # development data is bid/ask only; mid bars would carry no real spread
        if tf != "M15" and b.n < full:
            fr.partial_buckets += 1
        mo, mh, ml, mc = (b.mo, b.mh, b.ml, b.mc) if tf != "M15" else b.mid()
        fr.ts.append(b.ts); fr.o.append(mo); fr.h.append(mh); fr.l.append(ml); fr.c.append(mc)
        fr.bid_o.append(b.bo); fr.ask_o.append(b.ao); fr.bid_c.append(b.bc); fr.ask_c.append(b.ac)
        brk = 0
        if prev is not None:
            kind, _ = classify_gap(prev, b.ts, step)
            brk = 1 if kind == "unexpected" else 0
        fr.brk.append(brk if prev is not None else 1)
        prev = b.ts
    if view.end is not None and len(fr) and fr.ts[-1] >= view.end:
        raise LockedDataError("frame contains data beyond the phase end")
    return fr


def _count(fr: Frame) -> bool:
    fr.dropped_out_of_session += 1
    return False
