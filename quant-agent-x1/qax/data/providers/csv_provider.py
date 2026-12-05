"""Optional CSV import (user-supplied files). Untrusted input: strict parsing, no evaluation.

Header must contain `time` (ISO UTC or epoch seconds/ms) and either open,high,low,close (mid) or
bid_open..bid_close + ask_open..ask_close (bid/ask).
"""

from __future__ import annotations

import csv
from pathlib import Path
from typing import Iterator

from ...core.errors import DataError
from ...core.timeutil import parse_utc
from ..bar import Bar

MAX_BYTES = 500_000_000
BIDASK = ("bid_open", "bid_high", "bid_low", "bid_close", "ask_open", "ask_high", "ask_low", "ask_close")


def _ts(s: str) -> int:
    s = s.strip()
    if s.isdigit():
        n = int(s)
        return n if n > 10**11 else n * 1000
    return parse_utc(s)


def _f(s: str):
    try:
        return float(s)
    except (TypeError, ValueError):
        return None


def read_csv(path: str | Path, *, symbol: str, tf: str, source: str = "csv") -> Iterator[Bar]:
    p = Path(path)
    if p.stat().st_size > MAX_BYTES:
        raise DataError("CSV too large")
    with open(p, newline="", encoding="utf-8") as f:
        rd = csv.DictReader(f)
        cols = {c.strip().lower() for c in rd.fieldnames or []}
        if "time" not in cols:
            raise DataError("CSV needs a 'time' column")
        bidask = set(BIDASK) <= cols
        if not bidask and not {"open", "high", "low", "close"} <= cols:
            raise DataError("CSV needs open/high/low/close or bid_*/ask_* columns")
        for row in rd:
            r = {k.strip().lower(): v for k, v in row.items() if k}
            ts = _ts(r["time"])
            if bidask:
                vals = [_f(r[c]) for c in BIDASK]
                yield Bar(symbol, tf, ts, "bid_ask", source, *vals)
            else:
                yield Bar(symbol, tf, ts, "mid", source, mo=_f(r["open"]), mh=_f(r["high"]),
                          ml=_f(r["low"]), mc=_f(r["close"]))
