"""Time helpers. Storage is always integer epoch milliseconds in UTC; display is Europe/Istanbul."""

from __future__ import annotations

import time
from datetime import datetime, timezone
from zoneinfo import ZoneInfo

UTC = timezone.utc
NY = ZoneInfo("America/New_York")
DISPLAY_TZ = ZoneInfo("Europe/Istanbul")

TF_SECONDS = {"M5": 300, "M15": 900, "H1": 3600, "H4": 14400, "D1": 86400}


def tf_ms(tf: str) -> int:
    try:
        return TF_SECONDS[tf] * 1000
    except KeyError:
        raise ValueError(f"unknown timeframe {tf!r}; known: {sorted(TF_SECONDS)}") from None


def now_ms() -> int:
    return int(time.time() * 1000)


def to_ms(dt: datetime) -> int:
    if dt.tzinfo is None:
        raise ValueError("naive datetime: attach a time zone (UTC) first")
    return int(dt.timestamp() * 1000)


def from_ms(ms: int, tz=UTC) -> datetime:
    return datetime.fromtimestamp(ms / 1000, tz=tz)


def parse_utc(s: str) -> int:
    """'YYYY-MM-DD' or 'YYYY-MM-DD HH:MM[:SS]' or ISO with offset -> epoch ms (naive = UTC)."""
    s = s.strip().replace("T", " ").replace("Z", "+00:00")
    for fmt in ("%Y-%m-%d %H:%M:%S%z", "%Y-%m-%d %H:%M%z", "%Y-%m-%d %H:%M:%S", "%Y-%m-%d %H:%M", "%Y-%m-%d"):
        try:
            dt = datetime.strptime(s, fmt)
            break
        except ValueError:
            continue
    else:
        raise ValueError(f"unrecognised timestamp {s!r}")
    if dt.tzinfo is None:
        dt = dt.replace(tzinfo=UTC)
    return to_ms(dt)


def iso(ms: int | None, tz=UTC) -> str | None:
    if ms is None:
        return None
    return from_ms(ms, tz).isoformat(timespec="minutes")
