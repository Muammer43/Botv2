"""FRED (Federal Reserve Bank of St. Louis) daily interest-rate series - used ONLY for the swap /
financing cost model, never as a trading signal source in V0.5.

Endpoint: https://fred.stlouisfed.org/graph/fredgraph.csv?id=<SERIES> (public CSV, no API key).
The response is untrusted input: size-limited, strict header and row validation, no value is
invented for missing days ('.' rows are skipped, gaps are left as gaps; the lookup layer decides
how stale a value may be).
"""

from __future__ import annotations

import re
import urllib.request
from datetime import date
from typing import Callable

from ...core.errors import ProviderError

SOURCE = "fred"
URL = "https://fred.stlouisfed.org/graph/fredgraph.csv?id={series}"
MAX_BYTES = 5_000_000
_SERIES = re.compile(r"^[A-Z0-9]{2,20}$")
_DAY = re.compile(r"^\d{4}-\d{2}-\d{2}$")

Transport = Callable[[str, float], bytes]


def urllib_transport(url: str, timeout: float) -> bytes:
    req = urllib.request.Request(url, headers={"User-Agent": "qax-research/0.5"})
    with urllib.request.urlopen(req, timeout=timeout) as r:  # noqa: S310 (fixed https host)
        data = r.read(MAX_BYTES + 1)
    return data


def parse_csv(raw: bytes, series: str) -> list[tuple[str, float]]:
    if len(raw) > MAX_BYTES:
        raise ProviderError("FRED response exceeds size limit")
    try:
        text = raw.decode("ascii")
    except UnicodeDecodeError as e:
        raise ProviderError("FRED response is not ASCII CSV") from e
    lines = [ln.strip() for ln in text.splitlines() if ln.strip()]
    if not lines or lines[0].lower() not in (f"observation_date,{series.lower()}", f"date,{series.lower()}"):
        raise ProviderError(f"unexpected FRED header: {lines[0][:80] if lines else ''!r}")
    out, prev = [], ""
    for ln in lines[1:]:
        parts = ln.split(",")
        if len(parts) != 2 or not _DAY.match(parts[0]):
            raise ProviderError(f"malformed FRED row: {ln[:80]!r}")
        d, v = parts
        try:
            date.fromisoformat(d)
        except ValueError:
            raise ProviderError(f"impossible date in FRED row: {d!r}") from None
        if d <= prev:
            raise ProviderError(f"FRED rows not strictly increasing at {d}")
        prev = d
        if v in (".", ""):
            continue  # missing observation: skipped, never filled
        try:
            x = float(v)
        except ValueError:
            raise ProviderError(f"non-numeric FRED value on {d}") from None
        if x != x:
            raise ProviderError(f"NaN FRED value on {d}")
        if not (-5.0 <= x <= 30.0):
            raise ProviderError(f"implausible rate {x} on {d}")
        out.append((d, x))
    if not out:
        raise ProviderError("FRED series is empty")
    return out


def fetch(series: str = "DFF", transport: Transport | None = None, timeout: float = 30.0) -> list[tuple[str, float]]:
    if not _SERIES.match(series):
        raise ProviderError(f"invalid series id {series!r}")
    try:
        raw = (transport or urllib_transport)(URL.format(series=series), timeout)
    except ProviderError:
        raise
    except Exception as e:  # network errors -> ProviderError (no retry storm; command can be re-run)
        raise ProviderError(f"FRED download failed: {type(e).__name__}: {e}") from e
    return parse_csv(raw, series)


def store_rates(con, series: str, rows: list[tuple[str, float]], run: int) -> dict:
    """Idempotent insert; a changed historical value (FRED revision) is updated and counted."""
    ins = upd = same = 0
    cur = {d: v for d, v in con.execute("SELECT day, value FROM rates WHERE series=?", (series,))}
    with con:
        for d, v in rows:
            old = cur.get(d)
            if old is None:
                con.execute("INSERT INTO rates VALUES (?,?,?,?,?)", (series, d, v, SOURCE, run)); ins += 1
            elif old != v:
                con.execute("UPDATE rates SET value=?, ingest_run=? WHERE series=? AND day=?", (v, run, series, d)); upd += 1
            else:
                same += 1
    return {"inserted": ins, "revised": upd, "identical": same, "first": rows[0][0], "last": rows[-1][0]}
