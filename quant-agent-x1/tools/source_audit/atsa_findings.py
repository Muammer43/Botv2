"""V0.1 source audit: executable evidence for claims made about ai-trading-strategy-agents (ATSA).

This script does NOT become part of the bot. It imports the *third-party* ATSA package from a path
given on the command line and checks specific behaviours, so SOURCE_AUDIT.md does not rely on
reading code alone.

Usage:
    PYTHONPATH=<atsa>/src python -I atsa_findings.py

Requires: numpy, polars, pydantic (numba optional) in the interpreter that runs it.
Each finding prints PASS/FAIL against the *claim*, i.e. "CONFIRMED" means the problem exists.
"""

from __future__ import annotations

import json
import sys

import numpy as np


def finding(name: str, confirmed: bool, detail: str) -> dict:
    status = "CONFIRMED" if confirmed else "NOT_CONFIRMED"
    print(f"[{status}] {name}: {detail}")
    return {"finding": name, "status": status, "detail": detail}


def main() -> int:
    from atsa.backtest.engine import simulate
    from atsa.backtest.evaluate import Evaluation
    from atsa.backtest.gate import raw_score
    from atsa.data.base import Bars, clean_frame
    from atsa.dsl import indicators as ind
    from atsa.dsl.expr import ExprError, Evaluator, parse
    from atsa.dsl.strategy import Strategy
    import polars as pl

    out = []

    # F1: strategy ranking (raw_score) depends on out-of-sample Sharpe -> OOS leaks into selection/evolution
    s = Strategy(entry_long="close > sma(close, 20)")
    base = dict(full={"calmar": 1.0}, in_sample={"sharpe": 1.0}, wf_sharpes=[1, 1, 1])
    a = Evaluation(strategy=s, symbol="X", out_of_sample={"sharpe": 0.2}, **base)
    b = Evaluation(strategy=s, symbol="X", out_of_sample={"sharpe": 2.0}, **base)
    out.append(finding(
        "F1_oos_used_in_ranking", raw_score(b) > raw_score(a),
        f"identical IS/full metrics, OOS 0.2 -> score {raw_score(a):.3f}, OOS 2.0 -> score {raw_score(b):.3f}"))

    # F2: clean_frame silently "repairs" invalid OHLC (high < low) instead of flagging it
    df = pl.DataFrame({"ts": [1, 2], "open": [10.0, 10.0], "high": [9.0, 11.0], "low": [12.0, 9.0],
                       "close": [10.0, 10.5], "volume": [0.0, 0.0]})
    cf = clean_frame(df)
    repaired = float(cf["high"][0]) >= float(cf["low"][0])
    out.append(finding(
        "F2_invalid_ohlc_silently_repaired", repaired,
        f"input high=9 low=12 -> output high={cf['high'][0]} low={cf['low'][0]}, no error/flag raised"))

    # F3: indicators are causal (prefix invariance): changing future bars must not change past values
    rng = np.random.default_rng(7)
    n = 600
    close = 100 + np.cumsum(rng.normal(0, 1, n))
    high = close + rng.uniform(0, 1, n)
    low = close - rng.uniform(0, 1, n)
    close2 = close.copy()
    close2[400:] += 50.0  # perturb the "future"
    high2 = high.copy(); high2[400:] += 50.0
    low2 = low.copy(); low2[400:] += 50.0
    checks = {
        "sma": (ind.sma(close, 20), ind.sma(close2, 20)),
        "ema": (ind.ema(close, 20), ind.ema(close2, 20)),
        "rsi": (ind.wilder_rsi(close, 14), ind.wilder_rsi(close2, 14)),
        "atr": (ind.atr(high, low, close, 14), ind.atr(high2, low2, close2, 14)),
        "adx": (ind.adx(high, low, close, 14), ind.adx(high2, low2, close2, 14)),
        "zscore": (ind.zscore(close, 50), ind.zscore(close2, 50)),
        "fv_gap": (ind.fv_gap(close, 60), ind.fv_gap(close2, 60)),
        "pct_rank": (ind.rolling_pct_rank(close, 50), ind.rolling_pct_rank(close2, 50)),
    }
    leaky = [k for k, (x, y) in checks.items() if not np.allclose(x[:400], y[:400], equal_nan=True)]
    out.append(finding("F3_indicators_lookahead", bool(leaky),
                       f"prefix-invariance violated by: {leaky or 'none'} (checked {list(checks)})"))

    # F4: DSL rejects unsafe / future-referencing syntax
    attacks = ["__import__('os').system('id')", "close.__class__", "lag(close, -1)", "close[1]",
               "(lambda: 1)()", "open('x')", "lag(close, 0)"]
    accepted = []
    for e in attacks:
        try:
            parse(e)
            accepted.append(e)
        except ExprError:
            pass
    out.append(finding("F4_dsl_accepts_unsafe_or_future", bool(accepted), f"accepted: {accepted or 'none'}"))

    # F5: engine - stop has priority when stop and target are hit in the same bar
    o = np.array([100.0, 100.0, 100.0, 100.0]); h = np.array([100.0, 100.0, 120.0, 100.0])
    lo = np.array([100.0, 100.0, 80.0, 100.0]); c = np.array([100.0, 100.0, 100.0, 100.0])
    el = np.array([False, True, False, False])  # signal at close of bar 1 -> fill at open of bar 2
    f = np.zeros(4, dtype=np.bool_)
    eq, pos, tr, nt, _ = simulate(o, h, lo, c, el, f, f, f, False, False, 0.05, 0.05, 0, 0.0)
    out.append(finding("F5_same_bar_stop_priority_ok", abs(tr[0] + 0.05) < 1e-9,
                       f"trade return {tr[0]:+.4f} (expected -0.05 = stop first)"))

    # F6: engine - gap through stop (after entry) fills at the worse open, not at the stop price
    o = np.array([100.0, 100.0, 100.0, 90.0, 90.0]); h = np.array([100.0, 100.0, 101.0, 91.0, 90.0])
    lo = np.array([100.0, 100.0, 99.0, 85.0, 90.0]); c = np.array([100.0, 100.0, 100.0, 90.0, 90.0])
    el5 = np.array([False, True, False, False, False]); f5 = np.zeros(5, dtype=np.bool_)
    eq, pos, tr, nt, _ = simulate(o, h, lo, c, el5, f5, f5, f5, False, False, 0.05, 0.0, 0, 0.0)
    out.append(finding("F6_gap_fill_at_open_ok", abs(tr[0] + 0.10) < 1e-9,
                       f"trade return {tr[0]:+.4f} (expected -0.10: entry 100, stop 95, next open gaps to 90)"))

    # F7: costs are a single bps fraction of notional; no spread in price units, no sizing, no swap
    import inspect
    from atsa.backtest import engine as eng
    src = inspect.getsource(eng.run_backtest)
    single_cost = "cost = (fee_bps + slippage_bps) / 1e4" in src
    out.append(finding("F7_cost_model_is_single_bps_fraction", single_cost,
                       "run_backtest folds fee+slippage into one fraction; full-notional 1x equity, no lot size/swap"))

    # F8: walk-forward folds are slices of the full return stream (incl. OOS), no re-fitting per fold
    from atsa.backtest import evaluate as evm
    src = inspect.getsource(evm.evaluate_strategy)
    out.append(finding("F8_walk_forward_is_static_split", "np.array_split(rets, folds)" in src,
                       "wf_sharpes = Sharpe of equal slices of the whole (IS+OOS) return series"))

    print(json.dumps(out, indent=1))
    return 0


if __name__ == "__main__":
    sys.exit(main())
