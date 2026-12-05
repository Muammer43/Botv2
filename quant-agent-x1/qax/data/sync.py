"""Incremental Twelve Data sync: from the newest stored bar to the newest final bar."""

from __future__ import annotations

from ..core.timeutil import iso, now_ms, parse_utc, tf_ms
from . import calendar
from .clock import last_final_bar_open


def sync_live(store, client, cfg, *, tf: str = "M15", now: int | None = None, max_days: int = 30) -> dict:
    now = now_ms() if now is None else now
    symbol = cfg["market.symbol"]
    live_start = parse_utc(cfg.get("data.live_start", "2026-12-02"))
    step = tf_ms(tf)
    last = store.last_bar(symbol, tf)
    start = live_start if last is None else max(live_start, last.ts + step)
    end = last_final_bar_open(tf, now, int(cfg["data.final_grace_seconds"])) + step
    start = max(start, end - max_days * 86_400_000)
    result = {"from": iso(start), "to": iso(end), "fetched": 0}
    if start >= end:
        result["status"] = "up_to_date"
    else:
        bars = list(client.fetch_bars(tf, start, end, now=now, symbol=symbol))
        result["fetched"] = len(bars)
        stats = store.ingest(bars, "twelvedata", {"tf": tf, "from": iso(start), "to": iso(end)},
                             reject_closed_market=True, outlier_z=float(cfg["data.outlier_robust_z"]))
        result.update({k: stats[k] for k in ("inserted", "identical", "conflicts", "rejected", "flagged", "run")})
        result["status"] = "ok"
    result.update(freshness(store, symbol, tf, now, cfg))
    return result


def freshness(store, symbol: str, tf: str, now: int, cfg) -> dict:
    """Is the newest stored bar recent enough to trade on? Only meaningful while the market is open."""
    last = store.last_bar(symbol, tf)
    market_open = calendar.session_state(now) != "closed"
    if last is None:
        return {"last_bar": None, "market_open": market_open, "stale": True}
    age_min = (now - (last.ts + tf_ms(tf))) / 60000
    limit = float(cfg["data.max_live_staleness_minutes"])
    return {"last_bar": iso(last.ts), "last_bar_source": last.source, "age_minutes": round(age_min, 1),
            "market_open": market_open, "stale": market_open and age_min > limit}
