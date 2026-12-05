#!/usr/bin/env python3
"""Data-quality audit of the EV Trading Labs XAUUSD archive (standard library only).

Input layout (as delivered):  <root>/XAUUSD/{M15,H1}/<year>.json.gz  + <root>/manifest.json
Each file is a JSON list of bars: ts (epoch s, UTC), o/h/l/c (bid), ao/ah/al/ac (ask), v.

The audit reads, never modifies, the data. Every check counts problems; nothing is repaired.

    python3 -I tools/data_audit/evtradelabs_audit.py <root> --json reports/v0.2-pre/evtradelabs_audit.json
"""

from __future__ import annotations

import argparse
import gzip
import json
import math
import statistics
import sys
from collections import Counter, defaultdict
from datetime import datetime, timezone
from pathlib import Path
from zoneinfo import ZoneInfo

NY = ZoneInfo("America/New_York")
STEP = {"M15": 900, "H1": 3600}
FIELDS = ("ts", "o", "h", "l", "c", "ao", "ah", "al", "ac", "v")


def utc(ts: int) -> datetime:
    return datetime.fromtimestamp(ts, tz=timezone.utc)


def market_closed(ts: int) -> bool:
    """Spot gold weekly session in New York time: Sun 18:00 -> Fri 17:00 (bar-open time)."""
    t = utc(ts).astimezone(NY)
    wd, hm = t.weekday(), t.hour + t.minute / 60
    if wd == 5:
        return True
    if wd == 6 and hm < 18:
        return True
    if wd == 4 and hm >= 17:
        return True
    return False


def pct(xs: list[float], q: float) -> float:
    if not xs:
        return float("nan")
    xs = sorted(xs)
    return xs[min(len(xs) - 1, int(q * (len(xs) - 1)))]


def load(root: Path, tf: str) -> list[dict]:
    bars: list[dict] = []
    for f in sorted((root / "XAUUSD" / tf).glob("*.json.gz")):
        with gzip.open(f, "rt") as fh:
            rows = json.load(fh)
        for r in rows:
            r["_file"] = f.name
        bars.extend(rows)
    return bars


def audit_tf(bars: list[dict], tf: str) -> dict:
    step = STEP[tf]
    out: dict = {"bars": len(bars)}
    missing_fields = sum(1 for b in bars if any(k not in b or b[k] is None for k in FIELDS))
    out["missing_fields"] = missing_fields
    ts = [b["ts"] for b in bars]
    out["first"] = utc(ts[0]).isoformat()
    out["last"] = utc(ts[-1]).isoformat()
    out["sorted"] = all(ts[i] < ts[i + 1] for i in range(len(ts) - 1))
    out["duplicates"] = len(ts) - len(set(ts))
    out["misaligned"] = sum(1 for t in ts if t % step)
    bad_bid = bad_ask = neg_spread = flat = zero_vol = closed = 0
    spreads: list[float] = []
    spread_by_hour: dict[int, list[float]] = defaultdict(list)
    per_year = Counter()
    rets: list[tuple[float, int]] = []
    for i, b in enumerate(bars):
        per_year[utc(b["ts"]).year] += 1
        if not (b["h"] >= max(b["o"], b["c"]) and b["l"] <= min(b["o"], b["c"]) and b["h"] >= b["l"] > 0):
            bad_bid += 1
        if not (b["ah"] >= max(b["ao"], b["ac"]) and b["al"] <= min(b["ao"], b["ac"]) and b["ah"] >= b["al"] > 0):
            bad_ask += 1
        sp = b["ac"] - b["c"]
        if sp < 0:
            neg_spread += 1
        spreads.append(sp)
        spread_by_hour[utc(b["ts"]).hour].append(sp)
        if b["h"] == b["l"]:
            flat += 1
        if not b["v"]:
            zero_vol += 1
        if market_closed(b["ts"]):
            closed += 1
        if i:
            rets.append((math.log(b["c"] / bars[i - 1]["c"]), i))
    out.update(bid_ohlc_invalid=bad_bid, ask_ohlc_invalid=bad_ask, negative_spread=neg_spread,
               zero_range_bars=flat, zero_volume_bars=zero_vol, bars_in_closed_market=closed,
               bars_per_year=dict(sorted(per_year.items())))
    out["spread_close_usd"] = {"median": round(statistics.median(spreads), 3), "p95": round(pct(spreads, 0.95), 3),
                               "p99": round(pct(spreads, 0.99), 3), "max": round(max(spreads), 3)}
    out["spread_median_by_utc_hour"] = {h: round(statistics.median(v), 3) for h, v in sorted(spread_by_hour.items())}
    # gaps: classify into weekend / daily-break / other
    gap_kind = Counter()
    other_gaps = []
    for i in range(1, len(ts)):
        d = ts[i] - ts[i - 1]
        if d <= step:
            continue
        missing = [t for t in range(ts[i - 1] + step, ts[i], step)]
        if all(market_closed(t) for t in missing):
            gap_kind["weekend"] += 1
            continue
        ny_hours = {utc(t).astimezone(NY).hour for t in missing}
        if ny_hours <= {17} and d <= 3600 + step:
            gap_kind["daily_break_17_18_NY"] += 1
            continue
        gap_kind["other"] += 1
        other_gaps.append((d, utc(ts[i - 1]).isoformat(), utc(ts[i]).isoformat()))
    out["gaps"] = dict(gap_kind)
    other_gaps.sort(reverse=True)
    out["largest_other_gaps"] = [{"hours": round(d / 3600, 2), "from": a, "to": b} for d, a, b in other_gaps[:8]]
    out["other_gap_hours_total"] = round(sum(d for d, _, _ in other_gaps) / 3600, 1)
    # outliers: robust z of log returns
    r = [x for x, _ in rets]
    med = statistics.median(r)
    mad = statistics.median([abs(x - med) for x in r]) or 1e-12
    big = sorted(((abs(x - med) / (1.4826 * mad), x, i) for x, i in rets), reverse=True)[:8]
    out["largest_moves"] = [{"robust_z": round(z, 1), "log_ret_pct": round(x * 100, 2),
                             "bar": utc(bars[i]["ts"]).isoformat()} for z, x, i in big]
    out["moves_over_20_robust_z"] = sum(1 for x, _ in rets if abs(x - med) / (1.4826 * mad) > 20)
    return out


def m15_vs_h1(m15: list[dict], h1: list[dict]) -> dict:
    """Aggregate M15 bid bars to H1 and compare with the delivered H1 bars."""
    groups: dict[int, list[dict]] = defaultdict(list)
    for b in m15:
        groups[b["ts"] - b["ts"] % 3600].append(b)
    compared = complete = mism = 0
    worst = []
    for b in h1:
        g = groups.get(b["ts"])
        if not g:
            continue
        compared += 1
        if len(g) != 4:
            continue
        complete += 1
        agg = (g[0]["o"], max(x["h"] for x in g), min(x["l"] for x in g), g[-1]["c"])
        diff = max(abs(a - c) for a, c in zip(agg, (b["o"], b["h"], b["l"], b["c"])))
        if diff > 0.011:
            mism += 1
            worst.append((diff, utc(b["ts"]).isoformat()))
    worst.sort(reverse=True)
    h1_without_m15 = sum(1 for b in h1 if b["ts"] not in groups)
    return {"h1_bars_compared": compared, "with_4_m15": complete, "mismatch_gt_1cent": mism,
            "worst": [{"usd": round(d, 3), "bar": t} for d, t in worst[:5]], "h1_bars_without_m15": h1_without_m15}


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("root")
    ap.add_argument("--json")
    a = ap.parse_args()
    root = Path(a.root)
    manifest = json.loads((root / "manifest.json").read_text())
    m15, h1 = load(root, "M15"), load(root, "H1")
    rep = {"manifest": {k: manifest.get(k) for k in ("generated_at", "source", "license", "requested", "included", "failed")},
           "M15": audit_tf(m15, "M15"), "H1": audit_tf(h1, "H1"), "M15_vs_H1": m15_vs_h1(m15, h1)}
    print(json.dumps(rep, indent=1))
    if a.json:
        Path(a.json).parent.mkdir(parents=True, exist_ok=True)
        Path(a.json).write_text(json.dumps(rep, indent=1))
    return 0


if __name__ == "__main__":
    sys.exit(main())
