"""Data quality report: coverage per year, gap classification against the market calendar,
flags, ingest issues and spread statistics. Output: dict -> JSON and Markdown."""

from __future__ import annotations

import json
from collections import Counter, defaultdict
from datetime import datetime

from ..core.timeutil import UTC, iso, tf_ms
from .bar import FLAG_NAMES
from .calendar import classify_gap
from .spread_model import quantile


def build(store, symbol: str = "XAUUSD", tf: str = "M15", top_gaps: int = 15) -> dict:
    step = tf_ms(tf)
    years: dict[int, Counter] = defaultdict(Counter)
    spreads: dict[int, list[float]] = defaultdict(list)
    flags = Counter()
    sources = Counter()
    gaps = Counter()
    unexpected_bars = 0
    big: list[tuple[int, int, int]] = []
    prev = None
    first = last = None
    for b in store.bars(symbol, tf):
        y = datetime.fromtimestamp(b.ts / 1000, tz=UTC).year
        years[y]["bars"] += 1
        years[y][b.source] += 1
        sources[b.source] += 1
        for bit, name in FLAG_NAMES.items():
            if b.flags & bit:
                flags[name] += 1
                years[y][f"flag_{name}"] += 1
        if b.basis == "bid_ask":
            spreads[y].append(b.ac - b.bc)
        if prev is not None:
            kind, n_un = classify_gap(prev, b.ts, step)
            if kind != "none":
                gaps[kind] += 1
                if n_un:
                    unexpected_bars += n_un
                    years[y]["unexpected_missing_bars"] += n_un
                    big.append((n_un, prev, b.ts))
        prev = b.ts
        first = b.ts if first is None else first
        last = b.ts
    big.sort(reverse=True)
    per_year = {}
    for y in sorted(years):
        c = years[y]
        row = dict(c)
        sp = sorted(spreads[y])
        if sp:
            row["spread_median"] = round(quantile(sp, 0.5), 3)
            row["spread_p90"] = round(quantile(sp, 0.9), 3)
            row["spread_p99"] = round(quantile(sp, 0.99), 3)
        per_year[y] = row
    issues = {f"{sev}:{kind}": n for sev, kind, n in store.con.execute(
        "SELECT severity, kind, COUNT(*) FROM bar_issues WHERE symbol=? AND tf=? GROUP BY 1,2", (symbol, tf))}
    return {"symbol": symbol, "tf": tf, "first": iso(first), "last": iso(last), "bars": sum(sources.values()),
            "sources": dict(sources), "flags": dict(flags), "gaps": dict(gaps),
            "unexpected_missing_bars": unexpected_bars,
            "largest_unexpected_gaps": [{"missing_open_bars": n, "after": iso(a), "before": iso(b)} for n, a, b in big[:top_gaps]],
            "issues": issues, "per_year": per_year}


def to_markdown(rep: dict) -> str:
    L = [f"# Veri kalite raporu — {rep['symbol']} {rep['tf']}", "",
         f"- Aralık: {rep['first']} → {rep['last']} (UTC, bar açılışı)", f"- Toplam bar: {rep['bars']:,}",
         f"- Kaynaklar: {rep['sources']}", f"- Bayraklar: {rep['flags']}",
         f"- Boşluklar: {rep['gaps']} — beklenmeyen eksik bar toplamı: {rep['unexpected_missing_bars']:,}",
         f"- Ingest kayıtları: {rep['issues']}", "",
         "Beklenen boşluk = hafta sonu / günlük ara / tam kapanış / ABD tatili. Beklenmeyen = normal seans içinde eksik bar (sağlayıcı boşluğu; uydurulmaz).", "",
         "## Yıllık özet", "", "| Yıl | Bar | Beklenmeyen eksik | Spread medyan | p90 | p99 | Bayrak (outlier/zero/oos/wide) |",
         "|---|---|---|---|---|---|---|"]
    for y, r in rep["per_year"].items():
        L.append(f"| {y} | {r.get('bars', 0):,} | {r.get('unexpected_missing_bars', 0)} | {r.get('spread_median', '-')} | "
                 f"{r.get('spread_p90', '-')} | {r.get('spread_p99', '-')} | {r.get('flag_outlier', 0)}/{r.get('flag_zero_range', 0)}/"
                 f"{r.get('flag_out_of_session', 0)}/{r.get('flag_wide_spread', 0)} |")
    L += ["", "## En büyük beklenmeyen boşluklar", "", "| Eksik açık-seans barı | Sonra | Önce |", "|---|---|---|"]
    for g in rep["largest_unexpected_gaps"]:
        L.append(f"| {g['missing_open_bars']} | {g['after']} | {g['before']} |")
    return "\n".join(L) + "\n"


def write(rep: dict, json_path, md_path) -> None:
    with open(json_path, "w") as f:
        json.dump(rep, f, indent=1, sort_keys=True)
    with open(md_path, "w") as f:
        f.write(to_markdown(rep))
