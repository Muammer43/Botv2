"""Bar finality. A bar (identified by its open time) is final once now >= open + tf + grace.
Forming bars are never stored or used."""

from __future__ import annotations

from ..core.timeutil import now_ms, tf_ms


def is_final(ts: int, tf: str, now: int | None = None, grace_s: int = 60) -> bool:
    now = now_ms() if now is None else now
    return now >= ts + tf_ms(tf) + grace_s * 1000


def last_final_bar_open(tf: str, now: int | None = None, grace_s: int = 60) -> int:
    """Open time of the newest bar that is final at `now` (regardless of market hours)."""
    now = now_ms() if now is None else now
    step = tf_ms(tf)
    return ((now - grace_s * 1000) // step) * step - step
