import math
import random

from qax.core.timeutil import parse_utc
from qax.data.bar import Bar
from qax.data.calendar import session_state
from qax.research.frame import Frame


def synth_bars(start="2026-01-05 00:00", n=3000, seed=5, spread=0.4, phi=0.0, vol=0.0008):
    rnd = random.Random(seed)
    t = parse_utc(start)
    out, p, prev_r = [], 2000.0, 0.0
    while len(out) < n:
        if session_state(t) != "closed":
            r = phi * prev_r + rnd.gauss(0, vol)
            prev_r = r
            o = p
            c = p * math.exp(r)
            hi, lo = max(o, c) * (1 + abs(rnd.gauss(0, vol / 3))), min(o, c) * (1 - abs(rnd.gauss(0, vol / 3)))
            h = spread / 2
            out.append(Bar("XAUUSD", "M15", t, "bid_ask", "evtradelabs", o - h, hi - h, lo - h, c - h, o + h, hi + h, lo + h, c + h))
            p = c
        t += 900_000
    return out


def frame_from(bars, tf="M15"):
    fr = Frame(tf=tf, phase="development")
    prev = None
    for b in bars:
        mo, mh, ml, mc = b.mid()
        fr.ts.append(b.ts); fr.o.append(mo); fr.h.append(mh); fr.l.append(ml); fr.c.append(mc)
        fr.bid_o.append(b.bo); fr.ask_o.append(b.ao); fr.bid_c.append(b.bc); fr.ask_c.append(b.ac)
        fr.brk.append(1 if prev is None else 0)
        prev = b.ts
    return fr
