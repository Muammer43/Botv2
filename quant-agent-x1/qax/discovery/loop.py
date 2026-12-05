"""Budgeted discovery loop (offline mode) on DEVELOPMENT data only.

For each generated candidate: validate DSL -> reject duplicates (same logic hash) -> register the
trial in the append-only ledger BEFORE running -> backtest at 1x and stressed costs in the common
engine -> apply the in-sample development screen -> store result; every rejection goes to the
failed-idea archive with its reason. Validation / final-test data are never opened here: the
loop refuses any DataView whose phase is not 'development'.

The development screen is NOT validation. A candidate that passes it is only allowed to be tested
on validation data in V0.6 (walk-forward, DSR with the ledger's trial count, purge/embargo).
"""

from __future__ import annotations

import time
from collections import defaultdict
from datetime import datetime, timezone

from .. import __version__
from ..backtest import metrics as bt_metrics
from ..backtest.costs import CostModel
from ..backtest.engine import Engine, RiskLimits
from ..backtest.features import standard
from ..backtest.series import from_view
from ..core.errors import LockedDataError
from ..dsl.expr import DSLError, Frame
from ..dsl.strategy import DSLStrategy, signal_columns
from .families import DISABLED, FAMILIES
from .generator import generate
from .ledger import Ledger

KEEP = ("trades", "total_return_pct", "cagr_pct", "max_drawdown_pct", "sharpe", "sortino", "profit_factor",
        "expectancy_r", "win_rate_pct", "avg_bars_held", "exposure_pct", "trades_per_year", "halted",
        "exit_reasons", "costs", "long_short", "hash", "final_equity")


def screen(m1: dict, m2: dict | None, g: dict) -> dict:
    """In-sample development screen with the user's gate thresholds (subset available in V0.5)."""
    r = []
    if m1.get("trades", 0) < g["min_trades"]:
        r.append(f"işlem sayısı {m1.get('trades', 0)} < {g['min_trades']}")
    if m1.get("halted"):
        r.append("%15 sert düşüş kuralıyla durdu")
    pf, ex, dd, sh = m1.get("profit_factor"), m1.get("expectancy_r"), m1.get("max_drawdown_pct"), m1.get("sharpe")
    if pf is None or pf < g["profit_factor_min"]:
        r.append(f"PF {pf if pf is None else round(pf, 2)} < {g['profit_factor_min']}")
    if ex is None or ex < g["expectancy_r_min"]:
        r.append(f"beklenti {ex if ex is None else round(ex, 3)}R < {g['expectancy_r_min']}R")
    if dd is None or dd >= g["max_drawdown_pct_max"]:
        r.append(f"maks DD %{dd if dd is None else round(dd, 1)} >= %{g['max_drawdown_pct_max']}")
    if sh is None or sh <= g["sharpe_min"]:
        r.append(f"Sharpe {sh if sh is None else round(sh, 2)} <= {g['sharpe_min']}")
    if m2 is None or m2.get("total_return_pct", -1) <= 0:
        r.append(f"{g['cost_stress_mult']:g}x maliyette pozitif değil")
    return {"passed": not r, "reasons": r}


def _slim(m: dict) -> dict:
    return {k: m.get(k) for k in KEEP}


def _by_year(e) -> dict:
    out = defaultdict(float)
    for t in e.trades:
        out[datetime.fromtimestamp(t["exit_ts"] / 1000, tz=timezone.utc).year] += t["net_pnl"]
    return {str(k): round(v, 2) for k, v in sorted(out.items())}


def register_legacy(ledger: Ledger, lock_id: str) -> int:
    """Retroactively record the V0.4 reference pivot-breakout backtests (same idea as template H2)
    so the multiple-testing count includes them. Idempotent."""
    note = "retroactive: V0.4 backtest-ref pivot_breakout"
    if ledger.con.execute("SELECT COUNT(*) FROM trial_ledger WHERE note LIKE ?", (note + "%",)).fetchone()[0]:
        return 0
    for tag in ("H1 long+short", "H4 long+short", "H4 long"):
        ledger.register_trial(None, f"LEGACY-V04-PB-{tag.replace(' ', '_')}", "H2", "H", "development", lock_id,
                              f"{note} {tag}")
    return 3


def discover(view, cfg, research_db, *, seed: int = 0, mode: str = "offline", rates=None,
             max_trials: int | None = None, per_template: int | None = None, max_seconds: float | None = None,
             families: str | None = None, log=print) -> dict:
    if view.phase != "development":
        raise LockedDataError(f"discovery runs on development data only (got phase {view.phase!r})")
    if mode != "offline":
        raise NotImplementedError("AI/hybrid discovery modes arrive in V0.7; offline mode needs no LLM")
    dc, g = cfg["discovery"], cfg["gates"]
    max_trials = int(max_trials if max_trials is not None else dc["max_trials_per_run"])
    per_template = int(per_template if per_template is not None else dc["max_trials_per_template"])
    max_seconds = float(max_seconds if max_seconds is not None else dc["max_seconds_per_run"])
    budget = {"max_trials": max_trials, "per_template": per_template, "max_seconds": max_seconds, "families": families}
    lock_id = view.lock["lock_id"]
    led = Ledger(research_db)
    legacy = register_legacy(led, lock_id)
    run_id = led.start_run(__version__, mode, seed, budget, view.phase, lock_id)
    base = CostModel.from_config(cfg, rates=rates)
    stress = base.stressed(float(g["cost_stress_mult"]))
    risk = RiskLimits.from_config(cfg)
    inst = cfg["instrument.XAUUSD"]
    cap = float(cfg["account.initial_capital_usd"])
    t0 = time.monotonic()
    series: dict = {}
    trials, stats = [], defaultdict(int)
    stats["legacy_trials_recorded"] = legacy
    status = "ok"
    try:
        for t, p, dna in generate(seed, per_template, families, lock_id):
            if stats["new_trials"] >= max_trials or time.monotonic() - t0 > max_seconds:
                stats["not_run_budget"] += 1
                continue
            led.ensure_hypothesis(t)
            try:
                dna.validate()
            except DSLError as e:
                led.fail(run_id, t.id, "dsl", "DSL doğrulaması başarısız", str(e))
                stats["dsl_rejected"] += 1
                continue
            if led.known_logic(dna.logic_hash()):
                led.fail(run_id, t.id, "duplicate", "aynı mantık daha önce test edildi (yeni deneme sayılmadı)",
                         strategy_id=dna.strategy_id())
                stats["duplicates"] += 1
                continue
            sid = led.add_strategy(dna, run_id)
            trial_id = led.register_trial(run_id, sid, t.id, t.family, view.phase, lock_id)
            stats["new_trials"] += 1
            t1 = time.monotonic()
            try:
                if dna.timeframe not in series:
                    ps = from_view(view, dna.timeframe)
                    feats = standard(ps)
                    series[dna.timeframe] = (ps, feats, Frame(ps, feats))
                    log(f"{dna.timeframe}: {len(ps)} bar yüklendi")
                ps, feats, frame = series[dna.timeframe]
                sig = signal_columns(dna, frame)
                frame.memo.clear()  # bounded memory: no cross-candidate cache
                fx = dict(feats, **sig)
                n_signals = {k: sum(v) for k, v in sig.items()}
                runs = {}
                for label, cm in (("1x", base), ("stress", stress)):
                    e = Engine(ps, fx, DSLStrategy(dna), capital=cap, costs=cm, risk=risk,
                               unit_step=float(inst["unit_step_oz"]), min_units=float(inst["min_units_oz"]),
                               contract_size=float(inst["contract_size_oz"])).run()
                    m = bt_metrics.compute(e)
                    runs[label] = _slim(m)
                    if label == "1x":
                        runs[label]["net_by_year"] = _by_year(e)
                sc = screen(runs["1x"], runs["stress"], g)
            except Exception as e:  # recorded, never hidden
                led.record_result(trial_id, "error", None, None, False)
                led.fail(run_id, t.id, "backtest", f"backtest hatası: {type(e).__name__}", str(e), sid)
                stats["errors"] += 1
                log(f"HATA {sid} {t.id}: {e}")
                continue
            res = {"trial_id": trial_id, "strategy_id": sid, "template": t.id, "family": t.family, "tf": dna.timeframe,
                   "params": p, "signals": n_signals, "m1": runs["1x"], "m2": runs["stress"], "screen": sc,
                   "seconds": round(time.monotonic() - t1, 2), "dev_observed": t.dev_observed}
            led.record_result(trial_id, "ok", {"1x": runs["1x"], "stress": runs["stress"], "signals": n_signals}, sc, sc["passed"])
            if sc["passed"]:
                led.set_status(sid, "development_screen_passed")
                stats["screen_passed"] += 1
            else:
                led.set_status(sid, "rejected_development")
                led.fail(run_id, t.id, "screen", sc["reasons"][0], "; ".join(sc["reasons"]), sid)
            trials.append(res)
            m1 = runs["1x"]
            log(f"#{stats['new_trials']:3d} {t.id} {dna.timeframe} {sid} n={m1['trades']} "
                f"ret={m1['total_return_pct']:.1f}% exp={m1.get('expectancy_r')} pass={sc['passed']} ({res['seconds']}s)")
    except BaseException:
        status = "interrupted"
        raise
    finally:
        summary = {"stats": dict(stats), "seconds": round(time.monotonic() - t0, 1), "ledger": led.counts(),
                   "disabled_families": DISABLED, "families": FAMILIES}
        led.finish_run(run_id, status, summary)
        led.close()
    return {"run_id": run_id, "lock_id": lock_id, "phase": view.phase, "seed": seed, "mode": mode, "budget": budget,
            "costs": base.describe(), "stress_costs_mult": g["cost_stress_mult"], "gates": dict(g), "trials": trials,
            **summary}
