"""As-of lookup of a daily interest-rate series for the financing (swap) model.

`rate(day)` returns the latest observation STRICTLY BEFORE `day` (the rate known when the broker
sets that night's swap), as a fraction p.a. If there is no observation within `max_stale_days`
it raises: a missing rate is never invented.
"""

from __future__ import annotations

from bisect import bisect_left
from datetime import date


class RateUnavailable(RuntimeError):
    pass


class RateTable:
    def __init__(self, series: str, rows: list[tuple[str, float]], max_stale_days: int = 10):
        if not rows:
            raise RateUnavailable(f"no observations for {series}")
        self.series = series
        self.days = [date.fromisoformat(d).toordinal() for d, _ in rows]
        if any(b <= a for a, b in zip(self.days, self.days[1:])):
            raise ValueError("rate rows must be strictly increasing")
        self.values = [v / 100.0 for _, v in rows]
        self.max_stale = max_stale_days
        self.first, self.last = rows[0][0], rows[-1][0]

    @classmethod
    def from_db(cls, con, series: str = "DFF", max_stale_days: int = 10) -> "RateTable":
        rows = list(con.execute("SELECT day, value FROM rates WHERE series=? ORDER BY day", (series,)))
        return cls(series, [(d, v) for d, v in rows], max_stale_days)

    def rate(self, day: date) -> float:
        o = day.toordinal()
        k = bisect_left(self.days, o) - 1
        if k < 0 or o - self.days[k] > self.max_stale:
            raise RateUnavailable(f"{self.series}: no observation within {self.max_stale} days before {day}")
        return self.values[k]

    def describe(self) -> dict:
        return {"series": self.series, "first": self.first, "last": self.last, "n": len(self.days),
                "max_stale_days": self.max_stale}
