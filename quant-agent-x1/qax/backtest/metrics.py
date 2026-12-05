"""Backtest metrics and the deterministic result hash."""

from __future__ import annotations

import hashlib
import json
import math

from ..data.calendar import trading_day

HASH_FIELDS = ("entry_ts", "exit_ts", "direction", "units", "entry_price", "exit_price", "reason", "bars_held",
               "gross_pnl", "commission", "slippage", "swap", "net_pnl")


def result_hash(engine) -> str:
    """sha256 over the trade list and the bar-close equity curve. Floats are formatted with %.6f;
    the engine itself only uses + - * / so values are identical on every IEEE-754 platform."""
    h = hashlib.sha256()
    for t in engine.trades:
        h.update(json.dumps([t[k] if not isinstance(t[k], float) else "%.6f" % t[k] for k in HASH_FIELDS]).encode())
    for e in engine.equity_close:
        h.update(("%.6f;" % e).encode())
    return h.hexdigest()


def compute(engine, *, trading_days_per_year: float = 252.0) -> dict:
    ps, eq, T = engine.ps, engine.equity_close, engine.trades
    cap = engine.capital
    out: dict = {"bars": len(ps), "trades": len(T), "skipped_entries": len(engine.skipped),
                 "halted": engine.st.halted, "final_equity": eq[-1] if eq else cap}
    out["total_return_pct"] = 100 * (out["final_equity"] / cap - 1)
    if not eq:
        return out
    years = (ps.ts[-1] - ps.ts[0]) / (365.25 * 86_400_000) or 1e-9
    out["years"] = years
    out["cagr_pct"] = 100 * ((out["final_equity"] / cap) ** (1 / years) - 1) if out["final_equity"] > 0 else -100.0
    peak, mdd, dd_start, longest, cur_start = eq[0], 0.0, 0, 0, None
    for i, e in enumerate(eq):
        if e >= peak:
            peak = e
            if cur_start is not None:
                longest = max(longest, ps.ts[i] - ps.ts[cur_start])
                cur_start = None
        else:
            mdd = max(mdd, 1 - e / peak)
            if cur_start is None:
                cur_start = i
    if cur_start is not None:
        longest = max(longest, ps.ts[-1] - ps.ts[cur_start])
    out["max_drawdown_pct"] = 100 * mdd
    out["longest_drawdown_days"] = longest / 86_400_000
    # daily returns at trading-day ends
    daily, last_day, last_eq = [], None, cap
    for i in range(len(eq)):
        d = trading_day(ps.ts[i])
        if last_day is not None and d != last_day:
            daily.append(eq[i - 1] / last_eq - 1)
            last_eq = eq[i - 1]
        last_day = d
    daily.append(eq[-1] / last_eq - 1)
    if len(daily) > 2:
        m = sum(daily) / len(daily)
        sd = math.sqrt(sum((x - m) ** 2 for x in daily) / (len(daily) - 1))
        dn = math.sqrt(sum(min(x, 0) ** 2 for x in daily) / len(daily))
        out["sharpe"] = m / sd * math.sqrt(trading_days_per_year) if sd > 0 else 0.0
        out["sortino"] = m / dn * math.sqrt(trading_days_per_year) if dn > 0 else 0.0
    real = [t for t in T if not t.get("benchmark")]
    if T:
        wins = [t["net_pnl"] for t in T if t["net_pnl"] > 0]
        losses = [t["net_pnl"] for t in T if t["net_pnl"] <= 0]
        out["win_rate_pct"] = 100 * len(wins) / len(T)
        out["profit_factor"] = (sum(wins) / -sum(losses)) if losses and sum(losses) < 0 else None
        out["avg_win"] = sum(wins) / len(wins) if wins else None
        out["avg_loss"] = sum(losses) / len(losses) if losses else None
        rs = [t["r_multiple"] for t in real if t["r_multiple"] is not None]
        out["expectancy_r"] = sum(rs) / len(rs) if rs else None
        out["avg_bars_held"] = sum(t["bars_held"] for t in T) / len(T)
        out["exposure_pct"] = 100 * sum(t["bars_held"] for t in T) / len(ps)
        out["trades_per_year"] = len(T) / years
        out["avg_mfe_r"] = _avg([t["mfe_r"] for t in real])
        out["avg_mae_r"] = _avg([t["mae_r"] for t in real])
        out["exit_reasons"] = {r: sum(1 for t in T if t["reason"] == r) for r in sorted({t["reason"] for t in T})}
        out["costs"] = {k: sum(t[k] for t in T) for k in ("gross_pnl", "commission", "slippage", "swap", "spread_cost_est", "net_pnl")}
        out["long_short"] = {d: {"n": sum(1 for t in T if t["direction"] == s), "net": sum(t["net_pnl"] for t in T if t["direction"] == s)}
                             for d, s in (("long", 1), ("short", -1))}
    out["skip_reasons"] = {r: sum(1 for s in engine.skipped if s["reason"] == r) for r in sorted({s["reason"] for s in engine.skipped})}
    out["hash"] = result_hash(engine)
    return out


def _avg(v):
    v = [x for x in v if x is not None]
    return sum(v) / len(v) if v else None
