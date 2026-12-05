"""XAU/USD spot market calendar (New York based, DST-aware, historical).

Rules were measured on the EV Trading Labs 2010-2026 M15 history (see DATA_INTAKE_REPORT):

* Era 1 (trading days before 2011-12-12): week opens Sunday 17:00 NY, closes Friday 17:00 NY,
  no daily maintenance break.
* Era 2 (from 2011-12-12): week opens Sunday 18:00 NY, closes Friday 17:00 NY, daily break
  17:00-18:00 NY Monday-Thursday.
* Full closures (whole NY day, reopening 18:00 that day): 1 January, 25 December, Good Friday.
  Good Friday also has no Thursday-evening session: the market is shut from Thursday 17:00 NY
  until the Sunday open (measured: 24 missing M15 bars every year 2012-2026 otherwise).
* US holidays / early-close days (shortened or thin sessions): New Year's Day observed, MLK day,
  Presidents' Day, Memorial Day, Juneteenth (from 2022), Independence Day (observed),
  Labor Day, Thanksgiving, the Friday after Thanksgiving, 24 and 31 December.

A bar is identified by its OPEN time. `session_state` answers for one bar-open instant:
    "open"        regular session
    "closed"      weekend / daily break / full closure
    "holiday"     inside a regular session but on a US holiday or early-close day
                  (data may legitimately be missing)
"""

from __future__ import annotations

from datetime import date, datetime, timedelta
from functools import lru_cache

from ..core.timeutil import NY, UTC

ERA2_START = date(2011, 12, 12)


def _easter(y: int) -> date:
    # Anonymous Gregorian algorithm
    a, b, c = y % 19, y // 100, y % 100
    d, e = b // 4, b % 4
    f = (b + 8) // 25
    g = (b - f + 1) // 3
    h = (19 * a + b - d - g + 15) % 30
    i, k = c // 4, c % 4
    l = (32 + 2 * e + 2 * i - h - k) % 7
    m = (a + 11 * h + 22 * l) // 451
    month = (h + l - 7 * m + 114) // 31
    day = ((h + l - 7 * m + 114) % 31) + 1
    return date(y, month, day)


def _nth_weekday(y: int, month: int, weekday: int, n: int) -> date:
    d = date(y, month, 1)
    d += timedelta(days=(weekday - d.weekday()) % 7)
    return d + timedelta(weeks=n - 1)


def _last_weekday(y: int, month: int, weekday: int) -> date:
    d = date(y + (month == 12), month % 12 + 1, 1) - timedelta(days=1)
    return d - timedelta(days=(d.weekday() - weekday) % 7)


def _observed(d: date) -> date:
    if d.weekday() == 5:
        return d - timedelta(days=1)
    if d.weekday() == 6:
        return d + timedelta(days=1)
    return d


@lru_cache(maxsize=64)
def full_closures(y: int) -> frozenset[date]:
    return frozenset({date(y, 1, 1), date(y, 12, 25), _easter(y) - timedelta(days=2)})


@lru_cache(maxsize=64)
def holiday_days(y: int) -> frozenset[date]:
    days = {
        _observed(date(y, 1, 1)), _nth_weekday(y, 1, 0, 3), _nth_weekday(y, 2, 0, 3),
        _last_weekday(y, 5, 0), _observed(date(y, 7, 4)), _nth_weekday(y, 9, 0, 1),
        _nth_weekday(y, 11, 3, 4), _nth_weekday(y, 11, 3, 4) + timedelta(days=1),
        date(y, 12, 24), date(y, 12, 31), _observed(date(y, 12, 25)),
    }
    if y >= 2022:
        days.add(_observed(date(y, 6, 19)))
    return frozenset(days)


def _ny(ts_ms: int) -> datetime:
    return datetime.fromtimestamp(ts_ms / 1000, tz=UTC).astimezone(NY)


def trading_day(ts_ms: int) -> date:
    """NY trading day a bar belongs to (a session starting Sunday 18:00 belongs to Monday)."""
    t = _ny(ts_ms)
    cut = 17 if t.date() < ERA2_START else 18
    return (t + timedelta(days=1)).date() if t.hour >= cut else t.date()


def session_state(ts_ms: int) -> str:
    t = _ny(ts_ms)
    d, wd, h = t.date(), t.weekday(), t.hour
    era2 = d >= ERA2_START
    open_hour = 18 if era2 else 17
    if wd == 5:
        return "closed"
    if wd == 6 and h < open_hour:
        return "closed"
    if wd == 4 and h >= 17:
        return "closed"
    if era2 and wd in (0, 1, 2, 3) and h == 17:
        return "closed"
    # full closure: the whole NY calendar day until the evening reopen
    if d in full_closures(d.year) and h < open_hour:
        return "closed"
    td = trading_day(ts_ms)
    # Good Friday: the evening session that would belong to it (Thursday after the break) is closed too
    if td == _easter(td.year) - timedelta(days=2):
        return "closed"
    if td in holiday_days(td.year) or d in holiday_days(d.year):
        return "holiday"
    return "open"


def is_open(ts_ms: int) -> bool:
    return session_state(ts_ms) != "closed"


def classify_gap(prev_ts: int, next_ts: int, step_ms: int) -> tuple[str, int]:
    """Classify the bars missing strictly between two consecutive bars.

    Returns (kind, n_unexpected): kind is "none", "expected" (all missing bars closed or on
    holiday days) or "unexpected" (some missing bar fell in a regular open session).
    """
    unexpected = 0
    any_missing = False
    t = prev_ts + step_ms
    while t < next_ts:
        any_missing = True
        if session_state(t) == "open":
            unexpected += 1
        t += step_ms
    if not any_missing:
        return "none", 0
    return ("unexpected" if unexpected else "expected"), unexpected
