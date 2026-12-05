#!/usr/bin/env python3
"""Cross-check EV Trading Labs XAUUSD bars against saved Twelve Data responses (stdlib only).

    python3 -I tools/data_audit/compare_twelvedata.py <evtl_root> <td_json> [<td_json> ...]

For every Twelve Data bar with a matching EVTL bar (same UTC open time, same timeframe) it
reports level differences of close (TD close vs EVTL bid close and mid close) and the
correlation of bar-to-bar returns. Twelve Data bars in closed-market hours are counted apart.
"""

from __future__ import annotations

import json
import math
import statistics
import sys
from datetime import datetime, timezone
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from evtradelabs_audit import load, market_closed  # noqa: E402

TF = {"1h": "H1", "15min": "M15"}


def corr(a, b):
    ma, mb = statistics.fmean(a), statistics.fmean(b)
    num = sum((x - ma) * (y - mb) for x, y in zip(a, b))
    den = math.sqrt(sum((x - ma) ** 2 for x in a) * sum((y - mb) ** 2 for y in b))
    return num / den if den else float("nan")


def main() -> int:
    root = Path(sys.argv[1])
    cache = {}
    report = []
    for f in sys.argv[2:]:
        d = json.loads(Path(f).read_text())
        itv = d["meta"]["interval"]
        tf = TF[itv]
        if tf not in cache:
            cache[tf] = {b["ts"]: b for b in load(root, tf)}
        ev = cache[tf]
        rows, closed_td, unmatched = [], 0, 0
        for v in d["values"]:
            ts = int(datetime.strptime(v["datetime"], "%Y-%m-%d %H:%M:%S").replace(tzinfo=timezone.utc).timestamp())
            if market_closed(ts):
                closed_td += 1
                continue
            b = ev.get(ts)
            if b is None:
                unmatched += 1
                continue
            rows.append((ts, float(v["close"]), b["c"], (b["c"] + b["ac"]) / 2))
        rows.sort()
        dbid = [td - bid for _, td, bid, _ in rows]
        dmid = [td - mid for _, td, _, mid in rows]
        rt = [math.log(rows[i][1] / rows[i - 1][1]) for i in range(1, len(rows))]
        rm = [math.log(rows[i][3] / rows[i - 1][3]) for i in range(1, len(rows))]
        rep = {"file": Path(f).name, "interval": itv, "td_bars": len(d["values"]), "td_bars_in_closed_market": closed_td,
               "matched": len(rows), "td_open_bars_without_evtl_bar": unmatched,
               "close_minus_evtl_bid": {"median": round(statistics.median(dbid), 3), "max_abs": round(max(map(abs, dbid)), 3)} if rows else None,
               "close_minus_evtl_mid": {"median": round(statistics.median(dmid), 3), "p95_abs": round(sorted(map(abs, dmid))[int(.95 * (len(dmid) - 1))], 3),
                                        "max_abs": round(max(map(abs, dmid)), 3)} if rows else None,
               "return_correlation": round(corr(rt, rm), 4) if len(rt) > 2 else None}
        report.append(rep)
    print(json.dumps(report, indent=1))
    return 0


if __name__ == "__main__":
    sys.exit(main())
