"""Compare H1 bars derived from stored M15 (qax.data.resample) with the provider's own H1 file
(EV Trading Labs archive). Usage: python3 tools/data_audit/compare_derived_h1.py <zip> [--db var/market.db]"""

import argparse
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))

from qax.core.timeutil import iso, parse_utc  # noqa: E402
from qax.data.providers.evtradelabs import EVTradeLabsArchive  # noqa: E402
from qax.data.resample import resample  # noqa: E402
from qax.data.store import MarketStore  # noqa: E402

ap = argparse.ArgumentParser()
ap.add_argument("archive")
ap.add_argument("--db", default="var/market.db")
ap.add_argument("--end", default="2026-12-02")
a = ap.parse_args()
end = parse_utc(a.end)
prov = {b.ts: b for b in EVTradeLabsArchive(a.archive).bars("XAUUSD", "H1", end_ms=end)}
s = MarketStore(a.db)
der = {h.ts: h for h in resample(s.bars("XAUUSD", "M15", None, end), "H1", asof=end)}
common = sorted(set(prov) & set(der))
fields = ("bo", "bh", "bl", "bc", "ao", "ah", "al", "ac")
mism = {f: 0 for f in fields}
maxd = {f: 0.0 for f in fields}
examples = []
for t in common:
    p, d = prov[t], der[t]
    bad = []
    for f in fields:
        diff = abs(getattr(p, f) - getattr(d, f))
        maxd[f] = max(maxd[f], diff)
        if diff > 1e-6:
            mism[f] += 1
            bad.append(f)
    if bad and len(examples) < 10:
        examples.append({"ts": iso(t), "fields": bad, "n_m15": d.n})
partial = [t for t in common if der[t].n < 4]
out = {"provider_h1": len(prov), "derived_h1": len(der), "common": len(common),
       "only_provider": len(set(prov) - set(der)), "only_derived": len(set(der) - set(prov)),
       "bars_with_any_mismatch": sum(1 for t in common if any(abs(getattr(prov[t], f) - getattr(der[t], f)) > 1e-6 for f in fields)),
       "mismatch_per_field": mism, "max_abs_diff": {k: round(v, 4) for k, v in maxd.items()},
       "derived_from_partial_buckets": len(partial),
       "only_provider_examples": [iso(t) for t in sorted(set(prov) - set(der))[:5]],
       "only_derived_examples": [iso(t) for t in sorted(set(der) - set(prov))[:5]],
       "mismatch_examples": examples}
print(json.dumps(out, indent=1))
