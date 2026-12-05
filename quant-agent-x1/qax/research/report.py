"""Write the research run as JSON, Markdown (Turkish) and SVG charts."""

from __future__ import annotations

import json
import math
from pathlib import Path

from . import svgchart
from .analyses import SESSIONS


def _r(v, d=2):
    return "–" if v is None else (f"{v:.{d}f}" if isinstance(v, float) else str(v))


def _ci(c):
    return "–" if not c or c[0] is None else f"[{c[0]:.2f}, {c[1]:.2f}]"


def _row(f):
    return (f"| `{f['id']}` | {f['description']} | {f['n']:,} | {_r(f.get('gross_mean_bps'))} | {_r(f.get('excess_mean_bps'))} "
            f"{_ci(f.get('excess_ci95'))} | {_r(f.get('effect_size'), 3)} | {_r(f['t'], 1)} | {f['p']:.2g} | {f['q_bh']:.2g} | "
            f"{_r(f.get('net_mean_bps'))} |")


HEAD = ("| Test | Açıklama | n | Brüt ort. bps | Fazla getiri bps [%95 GA] | Etki (ort/sd) | t | p | q (BH) | Net ort. bps |\n"
        "|---|---|---|---|---|---|---|---|---|---|")


def write(res: dict, out: Path) -> dict:
    out.mkdir(parents=True, exist_ok=True)
    F = res["findings"]
    (out / "research_dev.json").write_text(json.dumps(res, indent=1, default=str, sort_keys=True))
    charts = make_charts(res, out)
    L = [f"# Piyasa araştırması — XAU/USD, yalnızca geliştirme verisi", "",
         f"Çalıştırma #{res['run_id']} · sürüm {res['version']} · split kilidi `{res['lock_id']}` · faz **{res['phase']}** · "
         f"toplam **{res['n_tests']} test** (hepsi tek Benjamini-Hochberg düzeltmesine girer) · {res['seconds']} sn", ""]
    for tf, d in res["describe"].items():
        L.append(f"- **{tf}**: {d['bars']:,} bar, {d['first']} → {d['last']}; beklenmeyen veri kesintisi {d['breaks']}; "
                 f"seans dışı atılan M15 bar {d['dropped_out_of_session']}; eksik bileşenli kova {d['partial_buckets']}")
    sig = [f for f in F if f["q_bh"] < 0.05]
    netpos = [f for f in F if f.get("net_mean_bps") is not None and f.get("net_ci95") and f["net_ci95"][0] is not None and f["net_ci95"][0] > 0]
    L += ["", "## Çoklu test sonrası anlamlı (q < 0,05)", "", HEAD] + [_row(f) for f in sorted(sig, key=lambda f: f["q_bh"])]
    L += ["", f"## Spread sonrası net ortalaması %95 GA'da sıfırın üstünde olanlar ({len(netpos)})", "",
          "Not: net GA çoklu teste göre düzeltilmemiştir; bunlar strateji değil, V0.5 için hipotez adaylarıdır.", "", HEAD]
    L += [_row(f) for f in sorted(netpos, key=lambda f: -f["net_mean_bps"])]
    for tf, d in res["describe"].items():
        L += ["", f"## {tf} — tanımlayıcı istatistikler", "", "| Ufuk (bar) | n | Ort. long bps | SD bps | Çarpıklık | Fazla basıklık |", "|---|---|---|---|---|---|"]
        for k, u in d["unconditional"].items():
            L.append(f"| {k} | {u['n']:,} | {_r(u['mean'], 3)} | {_r(u['sd'], 1)} | {_r(u['skew'])} | {_r(u['excess_kurtosis'], 1)} |")
        dep = d["dependence"]
        L += ["", f"Getiri ACF(1..3) = {', '.join(f'{x:.4f}' for x in dep['acf'][:3])} (dayanıklı t: {', '.join(f'{x:.1f}' for x in dep['acf_t'][:3])}); "
              f"Ljung-Box(20) p = {dep['ljung_box_r_20']['p']:.2g}. |getiri| ACF(1, 10, 50, 100) = "
              f"{', '.join(f'{dep['acf_abs'][i]:.3f}' for i in (0, 9, 49, 99))}; Ljung-Box(20) p = {dep['ljung_box_absr_20']['p']:.2g}.",
              "VR: " + ", ".join(f"VR({q}) = {v['vr']:.3f} (z* {v['z']:.1f})" for q, v in dep["vr"].items()) + "."]
        rg = d["regimes"]
        L += ["", f"Rejim (ER n={rg['er_thresholds_rw']['n']}; rastgele yürüyüş eşikleri: range ≤ {rg['er_thresholds_rw']['range_below']:.3f}, "
              f"trend ≥ {rg['er_thresholds_rw']['trend_above']:.3f}): pay % {rg['share_pct']}; {rg['er_thresholds_rw']['n']} bar sonra aynı rejimde kalma % "
              f"{rg['persistence_after_n_bars_pct']}. Volatilite rejimi → sonraki bar ort. |getiri| bps: "
              + ", ".join(f"{k}: {_r(v['mean_abs_next_bar_bps'])} (n={v['n']:,})" for k, v in rg["vol_regime_next_bar"].items()) + "."]
        b = d["breakouts"]
        L += ["", f"Onaylı pivot: {b['pivots']:,}; yukarı kırılım olayı {b['events_up']:,}, aşağı {b['events_down']:,}."]
        if "sessions" in d:
            L += ["", "| Seans | Bar | Ort. |getiri| bps/bar | Varyans payı % | Medyan spread bps | Seans-long brüt bps | p | Net bps |", "|---|---|---|---|---|---|---|---|"]
            for s, v in d["sessions"]["sessions"].items():
                sl = v["session_long"]
                L.append(f"| {s} | {v['bars']:,} | {_r(v['mean_abs_bar_bps'])} | {_r(v['variance_share_pct'], 1)} | {_r(v['median_spread_bps'])} | "
                         f"{_r(sl['gross_mean_bps'])} | {sl['p']:.2g} | {_r(sl['net_mean_bps'])} |")
    L += ["", "## Grafikler (gerçek geliştirme verisinden)", ""] + [f"- [{t}]({p})" for t, p in charts]
    L += ["", "## Tüm testler", "", "Tam tablo: `FINDINGS_ALL.md` ve `research_dev.json`."]
    (out / "MARKET_RESEARCH_DEV.md").write_text("\n".join(L) + "\n")
    A = ["# Tüm testler (geliştirme verisi)", "", HEAD] + [_row(f) for f in sorted(F, key=lambda f: (f["family"], f["tf"], f["id"]))]
    (out / "FINDINGS_ALL.md").write_text("\n".join(A) + "\n")
    return {"significant_q05": len(sig), "net_ci_above_zero": len(netpos), "charts": len(charts)}


def make_charts(res: dict, out: Path) -> list[tuple[str, str]]:
    D, F = res["describe"], {f["id"]: f for f in res["findings"]}
    made = []

    def save(name, title, svg):
        (out / name).write_text(svg)
        made.append((title, name))

    for tf in ("M15", "H1"):
        if tf not in D:
            continue
        dep = D[tf]["dependence"]
        band = 1.96 / math.sqrt(dep["n"])
        save(f"acf_returns_{tf}.svg", f"{tf} getiri otokorelasyonu",
             svgchart.bar_chart(f"{tf} getiri otokorelasyonu (gecikme 1–20)", list(range(1, 21)), dep["acf"], "ACF",
                                band=band, note=f"Gri bant: ±1,96/√n (iid boş hipotez), n={dep['n']:,}. 2010-01-01 → 2020-02-13."))
    dep = D["M15"]["dependence"]
    save("acf_abs_returns_M15.svg", "M15 |getiri| otokorelasyonu (volatilite kümelenmesi)",
         svgchart.line_chart("M15 |getiri| otokorelasyonu — volatilite kümelenmesi", list(range(1, 101)), dep["acf_abs"], "ACF",
                             xlabel="gecikme (M15 bar; 96 = 1 gün)", note="Gecikme 96 civarındaki tepe: gün içi volatilite döngüsü."))
    hrs = D["M15"]["sessions"]["hours_ny"]
    hs = list(range(24))
    save("hourly_abs_return_M15.svg", "Saat başına ortalama |getiri| (NY saati)",
         svgchart.bar_chart("M15 ortalama |getiri|, New York saatine göre", hs,
                            [hrs[h]["mean_abs_bps"] or 0 for h in hs], "bps / bar",
                            note="17:00 NY = günlük ara (2011-12 sonrası). DST'ye göre NY yerel saati."))
    save("hourly_spread_M15.svg", "Saat başına medyan spread (NY saati)",
         svgchart.bar_chart("M15 medyan kapanış spread'i, New York saatine göre", hs,
                            [hrs[h]["median_spread_usd"] or 0 for h in hs], "USD",
                            note="Gerçek EV bid/ask, geliştirme dönemi 2010–2020 (fiyat ~1.050–1.900 $)."))
    labs, gross, net = [], [], []
    for s in SESSIONS:
        f = F.get(f"M15.session.{s}.long")
        if not f:
            continue
        labs.append(s)
        gross.append((f["gross_mean_bps"], f["excess_ci95"][0], f["excess_ci95"][1]))
        net.append((f["net_mean_bps"], f["net_ci95"][0], f["net_ci95"][1]))
    if labs:
        save("session_long_M15.svg", "Seans boyunca long tutma: brüt ve spread sonrası net",
             svgchart.ci_chart("Seans boyunca long: brüt ve spread sonrası net (bps, %95 GA)", labs, {"brüt": gross, "net": net},
                               "bps / seans", note="Seans başı açılışta gir, seans sonu kapanışta çık. Komisyon/slippage/swap dahil değil."))
    for tf in ("H1", "H4"):
        ks = [1, 3, 5, 10, 20]
        ser = {}
        if not any(f"{tf}.breakout.{n}.k{k}" in F for n in ("up", "down") for k in ks):
            continue
        for name, lab in (("up", "yukarı kırılım"), ("down", "aşağı kırılım")):
            ser[lab] = [(F[i]["excess_mean_bps"], *F[i]["excess_ci95"]) if (i := f"{tf}.breakout.{name}.k{k}") in F else (None, None, None) for k in ks]
        save(f"breakout_{tf}.svg", f"{tf} pivot kırılımı sonrası fazla getiri",
             svgchart.ci_chart(f"{tf} onaylı pivot kırılımı → kırılım yönünde fazla getiri (bps, %95 GA)", [f"{k} bar" for k in ks], ser,
                               "bps", note="Fazla getiri = brüt − koşulsuz ortalama. Spread hariç. NW HAC güven aralığı."))
    return made
