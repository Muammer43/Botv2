"""Compare an independently fetched Twelve Data window with stored EV Trading Labs bars (mid).
Nothing fetched here is stored as market data; only the summary goes into `crosschecks`."""

from __future__ import annotations

import json
import statistics
import time


def compare(reference: dict, other: dict) -> dict:
    """reference/other: {ts: (o,h,l,c) mid}. Statistics over the common timestamps."""
    common = sorted(set(reference) & set(other))
    out = {"reference_bars": len(reference), "other_bars": len(other), "common": len(common),
           "only_reference": len(set(reference) - set(other)), "only_other": len(set(other) - set(reference))}
    if not common:
        return out
    for i, name in enumerate(("open", "high", "low", "close")):
        d = [abs(other[t][i] - reference[t][i]) for t in common]
        d.sort()
        out[f"abs_diff_{name}"] = {"median": round(statistics.median(d), 4),
                                   "p95": round(d[int(0.95 * (len(d) - 1))], 4), "max": round(d[-1], 4)}
    rc = [reference[t][3] for t in common]
    oc = [other[t][3] for t in common]
    if len(common) > 2:
        r1 = [rc[i] - rc[i - 1] for i in range(1, len(rc))]
        o1 = [oc[i] - oc[i - 1] for i in range(1, len(oc))]
        try:
            out["close_return_corr"] = round(statistics.correlation(r1, o1), 4)
        except statistics.StatisticsError:
            out["close_return_corr"] = None
    return out


def record(con, ref_src: str, other_src: str, tf: str, start: int, end: int, result: dict) -> None:
    con.execute("INSERT INTO crosschecks(at, reference_source, other_source, tf, from_ts, to_ts, result) "
                "VALUES (?,?,?,?,?,?,?)", (int(time.time() * 1000), ref_src, other_src, tf, start, end,
                                          json.dumps(result, sort_keys=True)))
    con.commit()
