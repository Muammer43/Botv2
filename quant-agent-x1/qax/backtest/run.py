"""Reference backtests on DEVELOPMENT data (V0.4). These are engine baselines, not candidates:
buy-and-hold benchmark, a random-entry null distribution and a simple pivot-breakout rule,
each at 1x and 2x costs."""

from __future__ import annotations

import json
import time
from dataclasses import replace
from pathlib import Path

from ..core.errors import LockedDataError
from ..research import svgchart
from . import metrics
from .costs import CostModel
from .engine import Engine, RiskLimits
from .features import standard
from .series import from_view
from .strategy import BuyAndHold, PivotBreakout, RandomEntry


def _engine(ps, feats, strat, cfg, costs):
    inst = cfg["instrument.XAUUSD"]
    return Engine(ps, feats, strat, capital=float(cfg["account.initial_capital_usd"]), costs=costs,
                  risk=RiskLimits.from_config(cfg), unit_step=float(inst["unit_step_oz"]),
                  min_units=float(inst["min_units_oz"]), contract_size=float(inst["contract_size_oz"]))


def run_reference(view, cfg, out: Path, random_seeds: int = 20, log=print) -> dict:
    if view.phase != "development":
        raise LockedDataError("V0.4 reference backtests run on development data only")
    out.mkdir(parents=True, exist_ok=True)
    base = CostModel.from_config(cfg)
    res = {"phase": view.phase, "lock_id": view.lock["lock_id"], "capital": cfg["account.initial_capital_usd"],
           "costs": base.__dict__, "risk": RiskLimits.from_config(cfg).__dict__, "runs": [], "timing": {}}
    series = {}
    for tf in ("H1", "H4"):
        t0 = time.monotonic()
        ps = from_view(view, tf)
        series[tf] = (ps, standard(ps))
        res["timing"][f"load_{tf}"] = round(time.monotonic() - t0, 1)
        log(f"{tf}: {len(ps)} bars")
    plan = [("H4", BuyAndHold()), ("H4", "spot"), ("H1", PivotBreakout()), ("H4", PivotBreakout()),
            ("H4", PivotBreakout(longs=True, shorts=False))] + [("H1", RandomEntry(seed=s)) for s in range(random_seeds)]
    curves = {}
    for tf, strat in plan:
        ps, feats = series[tf]
        spot = strat == "spot"
        if spot:  # benchmark without financing: shows the spot move separately from the swap assumption
            strat = BuyAndHold()
        for k in ((1.0,) if spot else (1.0, 2.0)):
            t0 = time.monotonic()
            cm = base.stressed(k)
            if spot:
                cm = replace(cm, swap_long_rate=0.0, swap_short_rate=0.0)
            e = _engine(ps, feats, strat, cfg, cm).run()
            m = metrics.compute(e)
            m.update({"tf": tf, "strategy": strat.name + ("_spot_no_swap" if spot else ""), "params": strat.params(), "cost_mult": k,
                      "seconds": round(time.monotonic() - t0, 2)})
            res["runs"].append(m)
            if k == 1.0 and not isinstance(strat, RandomEntry) and not spot:
                curves[f"{strat.name}_{tf}" + ("_long" if getattr(strat, "shorts", True) is False else "")] = (ps, e.equity_close)
        log(f"{tf} {strat.name} {strat.params()} done")
    for name, (ps, eq) in curves.items():
        step = max(1, len(eq) // 600)
        xs = [2010 + (ps.ts[i] - 1262304000000) / (365.25 * 86_400_000) for i in range(0, len(eq), step)]
        (out / f"equity_{name}.svg").write_text(svgchart.line_chart(
            f"Özsermaye — {name} (1x maliyet, geliştirme verisi)", [round(x, 3) for x in xs], [eq[i] for i in range(0, len(eq), step)],
            "USD", xlabel="yıl", note="10.000 $ başlangıç. Düz çizgi = %15 sert düşüş kuralıyla durdurma. Referans/kıyas; aday strateji değildir."))
    (out / "backtest_reference_dev.json").write_text(json.dumps(res, indent=1, sort_keys=True, default=str))
    return res


def _f(v, d=2):
    return "–" if v is None else (f"{v:,.{d}f}" if isinstance(v, (int, float)) else str(v))


def write_markdown(res: dict, path: Path) -> None:
    runs = res["runs"]
    L = ["# Referans backtestler — geliştirme verisi (2010-01-01 → 2020-02-13)", "",
         f"Split kilidi `{res['lock_id']}` · sermaye {res['capital']:,.0f} $ · maliyet varsayımları: {res['costs']} · risk: {res['risk']}", "",
         "**Bunlar motor doğrulama ve kıyas çalıştırmalarıdır, strateji adayı değildir.** Kırılım kuralı V0.3'te aynı "
         "veride gözlenen bir hipotezden türediği için buradaki sonucu bağımsız kanıt **değildir**.", "",
         "| Strateji | TF | Maliyet | İşlem | Son özsermaye $ | Getiri % | CAGR % | Maks DD % | Sharpe | PF | Beklenti R | İsabet % | Komisyon $ | Slippage $ | Swap $ | Spread (tahmini) $ | Hash |",
         "|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|"]
    for m in runs:
        if m["strategy"] == "random_entry":
            continue
        c = m.get("costs", {})
        L.append(f"| {m['strategy']} {m['params'] if m['strategy'] == 'pivot_breakout' else ''} | {m['tf']} | {m['cost_mult']:.0f}x | {m['trades']} | "
                 f"{_f(m['final_equity'])} | {_f(m['total_return_pct'])} | {_f(m.get('cagr_pct'))} | {_f(m.get('max_drawdown_pct'))} | "
                 f"{_f(m.get('sharpe'))} | {_f(m.get('profit_factor'))} | {_f(m.get('expectancy_r'), 3)} | {_f(m.get('win_rate_pct'), 1)} | "
                 f"{_f(c.get('commission'))} | {_f(c.get('slippage'))} | {_f(c.get('swap'))} | {_f(c.get('spread_cost_est'))} | `{m['hash'][:12]}` |")
    for k in (1.0, 2.0):
        rs = [m for m in runs if m["strategy"] == "random_entry" and m["cost_mult"] == k]
        if not rs:
            continue
        rets = sorted(m["total_return_pct"] for m in rs)
        exps = sorted(m["expectancy_r"] for m in rs if m.get("expectancy_r") is not None)
        L += ["", f"**Rastgele giriş (H1, {len(rs)} tohum, {k:.0f}x maliyet):** getiri % min {rets[0]:.1f} / medyan "
              f"{rets[len(rets) // 2]:.1f} / maks {rets[-1]:.1f}; beklenti R min {exps[0]:.3f} / medyan {exps[len(exps) // 2]:.3f} / "
              f"maks {exps[-1]:.3f}; ortalama işlem sayısı {sum(m['trades'] for m in rs) / len(rs):.0f}; "
              f"pozitif getirili tohum {sum(1 for r in rets if r > 0)}/{len(rs)}."]
    L += ["", "Çıkış nedenleri, MAE/MFE, uzun/kısa dağılımı ve atlanan girişler: `backtest_reference_dev.json`."]
    path.write_text("\n".join(L) + "\n")
