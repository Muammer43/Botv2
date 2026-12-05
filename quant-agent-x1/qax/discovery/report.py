"""Discovery report (Turkish markdown + JSON + SVG)."""

from __future__ import annotations

import json
import statistics
from collections import defaultdict
from pathlib import Path

from ..research import svgchart
from .families import DISABLED, FAMILIES, TEMPLATES


def _f(v, d=2):
    return "–" if v is None else (f"{v:,.{d}f}" if isinstance(v, (int, float)) and not isinstance(v, bool) else str(v))


def write(res: dict, out: Path) -> dict:
    out.mkdir(parents=True, exist_ok=True)
    trials = res["trials"]
    (out / "discovery_dev.json").write_text(json.dumps(res, indent=1, sort_keys=True, default=str))
    tmpl = {t.id: t for t in TEMPLATES}
    by_t = defaultdict(list)
    for r in trials:
        by_t[r["template"]].append(r)
    passed = [r for r in trials if r["screen"]["passed"]]
    ok = [r for r in trials if r["m1"].get("expectancy_r") is not None]
    pos1 = sum(1 for r in trials if r["m1"]["total_return_pct"] > 0)
    pos2 = sum(1 for r in trials if r["m2"]["total_return_pct"] > 0)
    L = ["# V0.5 Strateji keşfi — geliştirme verisi (2010-01-01 → 2020-02-13)", "",
         f"Çalıştırma #{res['run_id']} · split kilidi `{res['lock_id']}` · mod **{res['mode']}** (LLM yok) · tohum {res['seed']} · "
         f"bütçe {res['budget']} · süre {res['seconds']} sn", "",
         "**Bu sonuçlar örneklem içidir (in-sample).** Aynı veride çok sayıda deneme yapıldı; en iyi görünen aday "
         "seçim yanlılığı taşır. Geliştirme taramasını geçmek doğrulama değildir; doğrulama verisi bu aşamada açılmadı.", "",
         "## Sayılar", "",
         f"- Yeni deneme (kalıcı deneme kaydına yazıldı): **{res['stats'].get('new_trials', 0)}**; tekrar (aynı mantık hash'i, sayılmadı): "
         f"{res['stats'].get('duplicates', 0)}; DSL reddi: {res['stats'].get('dsl_rejected', 0)}; hata: {res['stats'].get('errors', 0)}; "
         f"bütçe dışında kalan: {res['stats'].get('not_run_budget', 0)}",
         f"- Deneme kaydı toplamı (tüm çalıştırmalar, geriye dönük V0.4 kayıtları dahil): {res['ledger']}",
         f"- 1x maliyette pozitif getirili: {pos1}/{len(trials)}; {res['stress_costs_mult']:g}x maliyette pozitif: {pos2}/{len(trials)}",
         f"- **Geliştirme taramasını geçen: {len(passed)}/{len(trials)}** (eşikler: {res['gates']})", ""]
    if ok:
        ex = sorted(r["m1"]["expectancy_r"] for r in ok)
        L.append(f"- Beklenti R (1x) dağılımı: min {ex[0]:.3f} · medyan {statistics.median(ex):.3f} · maks {ex[-1]:.3f} "
                 f"(V0.4 rastgele giriş medyanı ≈ −0,06R)")
    L += ["", "## Araştırma aileleri", "", "| Aile | Ad | Durum | Şablon | Deneme | 1x pozitif | Taramayı geçen | En iyi beklenti R (1x) |",
          "|---|---|---|---|---|---|---|---|"]
    for f, name in FAMILIES.items():
        rs = [r for r in trials if r["family"] == f]
        ts = sorted({t.id for t in TEMPLATES if t.family == f})
        best = max((r["m1"]["expectancy_r"] for r in rs if r["m1"].get("expectancy_r") is not None), default=None)
        L.append(f"| {f} | {name} | {'devre dışı' if f in DISABLED else 'etkin'} | {', '.join(ts) or '–'} | {len(rs)} | "
                 f"{sum(1 for r in rs if r['m1']['total_return_pct'] > 0)} | {sum(1 for r in rs if r['screen']['passed'])} | {_f(best, 3)} |")
    L += [""] + [f"- **{f} devre dışı:** {why}" for f, why in DISABLED.items()]
    L += ["", "## Şablon bazında (her şablon = bir fikir; parametre varyantları bağımsız keşif sayılmaz)", "",
          "| Şablon | Başlık | TF | Deneme | İşlem (medyan) | Beklenti R medyan / en iyi | PF en iyi | 2x pozitif | Geçen | Gelişt. verisinden türetildi |",
          "|---|---|---|---|---|---|---|---|---|---|"]
    for tid in sorted(by_t):
        rs = by_t[tid]
        exs = [r["m1"]["expectancy_r"] for r in rs if r["m1"].get("expectancy_r") is not None]
        pfs = [r["m1"]["profit_factor"] for r in rs if r["m1"].get("profit_factor") is not None]
        L.append(f"| {tid} | {tmpl[tid].title} | {','.join(sorted({r['tf'] for r in rs}))} | {len(rs)} | "
                 f"{statistics.median([r['m1']['trades'] for r in rs]):.0f} | "
                 f"{_f(statistics.median(exs) if exs else None, 3)} / {_f(max(exs) if exs else None, 3)} | {_f(max(pfs) if pfs else None)} | "
                 f"{sum(1 for r in rs if r['m2']['total_return_pct'] > 0)}/{len(rs)} | {sum(1 for r in rs if r['screen']['passed'])} | "
                 f"{'evet' if tmpl[tid].dev_observed else 'hayır'} |")
    top = sorted(ok, key=lambda r: r["m1"]["expectancy_r"], reverse=True)[:15]
    L += ["", "## En yüksek beklentili 15 deneme (seçim yanlılığı uyarısı: bunlar 'en iyi görünen'lerdir)", "",
          "| Strateji | Şablon | TF | Parametreler | İşlem | Getiri % | Maks DD % | Sharpe | PF | Beklenti R | 2x getiri % | Tarama |",
          "|---|---|---|---|---|---|---|---|---|---|---|---|"]
    for r in top:
        m1, m2 = r["m1"], r["m2"]
        p = {k: v for k, v in r["params"].items() if k != "tf"}
        L.append(f"| `{r['strategy_id']}` | {r['template']} | {r['tf']} | {p} | {m1['trades']} | {_f(m1['total_return_pct'])} | "
                 f"{_f(m1.get('max_drawdown_pct'))} | {_f(m1.get('sharpe'))} | {_f(m1.get('profit_factor'))} | "
                 f"{_f(m1.get('expectancy_r'), 3)} | {_f(m2['total_return_pct'])} | "
                 f"{'GEÇTİ' if r['screen']['passed'] else '; '.join(r['screen']['reasons'][:2])} |")
    labels = (("işlem sayısı", f"işlem sayısı < {res['gates']['min_trades']}"), ("%15", "%15 sert düşüş kuralıyla durdu"),
              ("PF", f"PF < {res['gates']['profit_factor_min']}"), ("beklenti", f"beklenti < {res['gates']['expectancy_r_min']}R"),
              ("maks DD", f"maks DD ≥ %{res['gates']['max_drawdown_pct_max']}"), ("Sharpe", f"Sharpe ≤ {res['gates']['sharpe_min']}"),
              ("", f"{res['stress_costs_mult']:g}x maliyette pozitif değil"))
    reasons = defaultdict(int)
    for r in trials:
        for x in r["screen"]["reasons"]:
            reasons[next(lab for pre, lab in labels if x.startswith(pre))] += 1
    L += ["", "## Ret nedenleri (bir deneme birden çok nedenle reddedilebilir)", ""]
    L += [f"- {k}: {v}" for k, v in sorted(reasons.items(), key=lambda kv: -kv[1])]
    L += ["", "Tüm denemeler, DNA'lar ve metrikler: `discovery_dev.json` ve `var/research.db` "
          "(`strategies`, `trial_ledger`, `trial_results`, `failed_ideas`)."]
    (out / "DISCOVERY_DEV.md").write_text("\n".join(L) + "\n")
    # chart: per-template median and best expectancy (1x)
    labs = sorted(by_t)
    med = [statistics.median([r["m1"]["expectancy_r"] for r in by_t[t] if r["m1"].get("expectancy_r") is not None] or [0]) for t in labs]
    (out / "discovery_expectancy_by_template.svg").write_text(svgchart.bar_chart(
        "Şablon başına medyan beklenti (R, 1x maliyet, geliştirme verisi)", labs, [round(v, 4) for v in med], "R/işlem",
        note=f"Kapı eşiği +0,15R. Örneklem içi; {len(trials)} deneme. Rastgele giriş medyanı ≈ −0,06R."))
    return {"passed_screen": len(passed), "trials_this_run": len(trials), "report": str(out / "DISCOVERY_DEV.md")}
