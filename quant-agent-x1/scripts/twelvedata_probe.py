#!/usr/bin/env python3
"""QUANT AGENT X1 - V0.1 Twelve Data probe for XAU/USD (standard library only).

Checks: earliest available timestamp per interval, the newest bars, whether the newest bar is
still forming, weekend bars, flat/stale bars, duplicate timestamps, OHLC consistency and the
plan's rate limits. Uses ~6 API credits.

The API key is read from the TWELVEDATA_API_KEY environment variable and is never printed.
(In the V0.1 build container the key is injected by an outbound proxy, so it may be unset.)

    python3 scripts/twelvedata_probe.py --json reports/v0.1/twelvedata_probe.json
"""

from __future__ import annotations

import argparse
import json
import os
import sys
import time
import urllib.parse
import urllib.request
from datetime import datetime, timedelta, timezone

BASE = "https://api.twelvedata.com"
SYMBOL = "XAU/USD"
STEP = {"5min": 5, "15min": 15, "1h": 60, "4h": 240}


def get(path: str, **params) -> dict:
    key = os.environ.get("TWELVEDATA_API_KEY")
    if key:
        params["apikey"] = key
    url = f"{BASE}/{path}?{urllib.parse.urlencode(params)}"
    req = urllib.request.Request(url, headers={"User-Agent": "quant-agent-x1-probe/0.1"})
    with urllib.request.urlopen(req, timeout=30) as r:
        return json.loads(r.read().decode())


def analyse(values: list[dict], interval: str, now: datetime) -> dict:
    rows = sorted(values, key=lambda v: v["datetime"])
    step = timedelta(minutes=STEP[interval])
    out = {"n": len(rows), "first": rows[0]["datetime"] if rows else None, "last": rows[-1]["datetime"] if rows else None}
    ts = [datetime.strptime(v["datetime"], "%Y-%m-%d %H:%M:%S").replace(tzinfo=timezone.utc) for v in rows]
    out["last_bar_still_forming"] = bool(ts) and ts[-1] + step > now
    out["duplicates"] = len(ts) - len(set(ts))
    out["weekend_bars"] = sum(1 for t in ts if t.weekday() == 5 or (t.weekday() == 6 and t.hour < 21))
    bad = 0
    flat_open = 0
    decimals = set()
    for i, v in enumerate(rows):
        o, h, l, c = (float(v[k]) for k in ("open", "high", "low", "close"))
        if not (h >= max(o, c) and l <= min(o, c) and h >= l):
            bad += 1
        if i and v["open"] == rows[i - 1]["open"]:
            flat_open += 1
        decimals.add(len(v["close"].split(".")[1]) if "." in v["close"] else 0)
    out["ohlc_inconsistent"] = bad
    out["repeated_open_values"] = flat_open
    out["close_decimal_places_seen"] = sorted(decimals)
    gaps = [(ts[i - 1].isoformat(), ts[i].isoformat()) for i in range(1, len(ts)) if ts[i] - ts[i - 1] > step]
    out["gaps"] = len(gaps)
    out["gap_examples"] = gaps[:3]
    return out


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--json")
    args = ap.parse_args()
    now = datetime.now(timezone.utc)
    report: dict = {"utc": now.isoformat(timespec="seconds"), "symbol": SYMBOL, "earliest": {}, "recent": {}}
    for itv in ("15min", "1h", "4h"):
        report["earliest"][itv] = get("earliest_timestamp", symbol=SYMBOL, interval=itv).get("datetime")
        time.sleep(8)  # stay below the basic plan's per-minute limit
    for itv in ("15min", "1h"):
        d = get("time_series", symbol=SYMBOL, interval=itv, outputsize=200, timezone="UTC")
        report["recent"][itv] = analyse(d.get("values", []), itv, now) if d.get("status") == "ok" else d
        time.sleep(8)
    usage = get("api_usage")
    report["plan"] = {k: usage.get(k) for k in ("plan_category", "plan_limit", "plan_daily_limit")}
    print(json.dumps(report, indent=2))
    if args.json:
        with open(args.json, "w") as f:
            json.dump(report, f, indent=2)
    return 0


if __name__ == "__main__":
    sys.exit(main())
