"""Hourly (UTC) spread model fitted on EV Trading Labs bid/ask history.

Twelve Data delivers mid prices only. To keep live/paper fills realistic the model gives, per UTC
hour, a normal spread (median) and a conservative spread (90th percentile) of the M15 close spread
over the last `lookback_days` of bid/ask history. Applying it: bid = mid - s/2, ask = mid + s/2.
The conservative quantile is the default for paper fills (costs are never understated on purpose).
"""

from __future__ import annotations

import hashlib
import json
import time
from datetime import datetime

from ..core.errors import DataError
from ..core.timeutil import UTC
from .bar import Bar


def quantile(sorted_vals: list[float], q: float) -> float:
    if not sorted_vals:
        raise ValueError("empty")
    pos = (len(sorted_vals) - 1) * q
    lo = int(pos)
    hi = min(lo + 1, len(sorted_vals) - 1)
    return sorted_vals[lo] + (sorted_vals[hi] - sorted_vals[lo]) * (pos - lo)


def hour_utc(ts: int) -> int:
    return datetime.fromtimestamp(ts / 1000, tz=UTC).hour


def fit(bars, q_normal: float = 0.5, q_conservative: float = 0.9, min_n: int = 50) -> dict:
    by_hour: dict[int, list[float]] = {h: [] for h in range(24)}
    first = last = None
    for b in bars:
        if b.basis != "bid_ask":
            continue
        by_hour[hour_utc(b.ts)].append(b.ac - b.bc)
        first = b.ts if first is None else first
        last = b.ts
    hours = {}
    for h, vals in by_hour.items():
        if len(vals) < min_n:
            continue
        vals.sort()
        hours[h] = {"q_normal": round(quantile(vals, q_normal), 4),
                    "q_conservative": round(quantile(vals, q_conservative), 4), "n": len(vals)}
    if not hours:
        raise DataError("not enough bid/ask bars to fit a spread model")
    # hours without enough data (closed hours) borrow the widest conservative estimate
    worst = max(v["q_conservative"] for v in hours.values())
    for h in range(24):
        hours.setdefault(h, {"q_normal": worst, "q_conservative": worst, "n": 0})
    model = {"hours": hours, "data_from": first, "data_to": last, "q": [q_normal, q_conservative]}
    model["model_id"] = "sp-" + hashlib.sha256(json.dumps(model, sort_keys=True).encode()).hexdigest()[:12]
    return model


def save(con, model: dict, symbol: str) -> None:
    now = int(time.time() * 1000)
    con.execute("DELETE FROM spread_model WHERE model_id=?", (model["model_id"],))
    con.executemany("INSERT INTO spread_model VALUES (?,?,?,?,?,?,?,?,?)",
                    [(model["model_id"], symbol, h, v["q_normal"], v["q_conservative"], v["n"], now,
                      model["data_from"], model["data_to"]) for h, v in sorted(model["hours"].items())])
    con.commit()


def load_latest(con, symbol: str) -> dict | None:
    r = con.execute("SELECT model_id FROM spread_model WHERE symbol=? ORDER BY fitted_at DESC LIMIT 1", (symbol,)).fetchone()
    if not r:
        return None
    rows = con.execute("SELECT * FROM spread_model WHERE model_id=?", (r[0],)).fetchall()
    return {"model_id": r[0], "data_from": rows[0]["data_from"], "data_to": rows[0]["data_to"],
            "hours": {row["hour_utc"]: {"q_normal": row["q_normal"], "q_conservative": row["q_conservative"],
                                        "n": row["n"]} for row in rows}}


def spread_for(model: dict, ts: int, conservative: bool = True) -> float:
    v = model["hours"][hour_utc(ts)]
    return v["q_conservative" if conservative else "q_normal"]


def apply(model: dict, bar: Bar, conservative: bool = True) -> Bar:
    """Return a bid/ask view of a mid bar using the modelled spread (source tag kept, basis bid_ask)."""
    if bar.basis != "mid":
        return bar
    half = spread_for(model, bar.ts, conservative) / 2
    return Bar(bar.symbol, bar.tf, bar.ts, "bid_ask", bar.source + "+spread_model",
               bo=bar.mo - half, bh=bar.mh - half, bl=bar.ml - half, bc=bar.mc - half,
               ao=bar.mo + half, ah=bar.mh + half, al=bar.ml + half, ac=bar.mc + half, flags=bar.flags)


def evaluate(model: dict, bars) -> dict:
    """Out-of-sample check on bid/ask bars: how often the real spread exceeds the modelled one."""
    n = over_n = over_c = 0
    for b in bars:
        if b.basis != "bid_ask":
            continue
        s = b.ac - b.bc
        n += 1
        over_n += s > spread_for(model, b.ts, False) + 1e-9
        over_c += s > spread_for(model, b.ts, True) + 1e-9
    return {"n": n, "exceed_normal_pct": round(100 * over_n / n, 2) if n else None,
            "exceed_conservative_pct": round(100 * over_c / n, 2) if n else None}
