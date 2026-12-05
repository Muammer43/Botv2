"""Event-driven single-position backtest engine (the same engine will drive paper trading).

Bar i is processed as:
  1. swap for rollovers between the last check and the open of bar i (weekends, breaks)
  2. pending market orders (decided at the close of i-1) fill at the OPEN of bar i:
     long buys the ask, short sells the bid, +/- slippage; commission per side
  3. intrabar stop / target on the bid (long) or ask (short) range of bar i:
     - open already beyond the stop -> filled at the open (gap, worse than the stop)
     - stop and target both inside the bar -> STOP (no optimistic intrabar order)
     - a target (limit) fills only if price trades THROUGH it (touch is not enough)
  4. mark-to-market at the close, swap for rollovers inside the bar, risk state update
  5. the strategy decides at the close; the risk guard may veto; orders are queued for bar i+1
Broker stop-out: equity < stop_out_level x used margin at a close -> liquidated at that close
(applies to every strategy, the benchmark included). End of data: an open position is closed at the last close with full costs (reason end_of_data).

Risk guard (config [risk]): risk per trade, max open risk, daily / weekly loss limits (no new
entries for the rest of the trading day / week), hard drawdown (flatten and halt for good),
max effective leverage. The buy-and-hold BENCHMARK is exempt from the whole risk guard (it is a
yardstick, never traded). Position size = floor(risk budget / per-unit risk) to the unit step;
below the minimum unit -> no trade (recorded). Size never depends on previous trade results
except through equity (no martingale / grid / size-up after losses).
"""

from __future__ import annotations

import json
import math
from dataclasses import asdict, dataclass, field

from ..data.calendar import trading_day
from ..core.timeutil import tf_ms
from .costs import CostModel, rollover_days
from .strategy import Context, Enter, Exit, PositionInfo


@dataclass
class RiskLimits:
    risk_per_trade: float = 0.005
    max_open_risk: float = 0.015
    daily_loss_limit: float = 0.02
    weekly_loss_limit: float = 0.04
    hard_drawdown_stop: float = 0.15
    max_effective_leverage: float = 2.0

    @classmethod
    def from_config(cls, cfg) -> "RiskLimits":
        r = cfg["risk"]
        return cls(r["risk_per_trade"], r["max_open_risk"], r["daily_loss_limit"], r["weekly_loss_limit"],
                   r["hard_drawdown_stop"], r["max_effective_leverage"])


@dataclass
class Position:
    direction: int
    units: float
    entry_price: float       # raw bid/ask fill before slippage
    entry_fill: float        # including slippage
    entry_ts: int
    entry_i: int
    stop: float | None
    target: float | None
    max_bars: int | None
    risk_usd: float
    bars_held: int = 0
    commission: float = 0.0
    slippage: float = 0.0
    swap: float = 0.0
    nights: int = 0
    spread_cost: float = 0.0
    mfe: float = 0.0
    mae: float = 0.0
    last_swap_ms: int = 0
    benchmark: bool = False


@dataclass
class EngineState:
    cash: float
    equity: float
    peak: float
    position: Position | None = None
    pending: list = field(default_factory=list)        # [("enter", Enter) | ("exit", reason)]
    halted: bool = False
    day: str | None = None
    day_start_equity: float = 0.0
    week: str | None = None
    week_start_equity: float = 0.0
    next_i: int = 0


class Engine:
    def __init__(self, ps, features: dict, strategy, *, capital: float, costs: CostModel, risk: RiskLimits,
                 unit_step: float = 1.0, min_units: float = 1.0, contract_size: float = 100.0):
        self.ps, self.feat, self.strategy = ps, features, strategy
        self.costs, self.risk = costs, risk
        self.unit_step, self.min_units, self.contract_size = unit_step, min_units, contract_size
        self.step_ms = tf_ms(ps.tf)
        self.st = EngineState(cash=capital, equity=capital, peak=capital, day_start_equity=capital, week_start_equity=capital)
        self.capital = capital
        self.trades: list[dict] = []
        self.skipped: list[dict] = []
        self.events: list[dict] = []
        self.equity_close: list[float] = []

    # ---- persistence (restart consistency) ------------------------------------------------------
    def snapshot(self) -> str:
        s = asdict(self.st)
        s["pending"] = [[k, asdict(v) if hasattr(v, "__dataclass_fields__") else v] for k, v in self.st.pending]
        return json.dumps({"state": s, "trades": self.trades, "skipped": self.skipped, "events": self.events,
                           "equity_close": self.equity_close}, sort_keys=True)

    def restore(self, blob: str) -> None:
        d = json.loads(blob)
        s = d["state"]
        pos = s.pop("position")
        pend = s.pop("pending")
        self.st = EngineState(**s, position=Position(**pos) if pos else None,
                              pending=[(k, Enter(**v) if k == "enter" else v) for k, v in pend])
        self.trades, self.skipped, self.events, self.equity_close = d["trades"], d["skipped"], d["events"], d["equity_close"]

    # ---- helpers ----------------------------------------------------------------------------------
    def _atr(self, i: int):
        a = self.feat.get("atr14")
        return a[i] if a is not None and 0 <= i < len(a) else None

    def _quote(self, i: int, f: str) -> tuple[float, float]:
        return self.costs.quote(getattr(self.ps, "b" + f)[i], getattr(self.ps, "a" + f)[i])

    def _charge_swap(self, upto_ms: int, i: int) -> None:
        p = self.st.position
        if p is None:
            return
        days = rollover_days(p.last_swap_ms, upto_ms, self.costs.swap_triple_weekday)
        if days:
            n = sum(k for _, k in days)
            price = self.ps.mid_c(max(i - 1, 0))
            if self.costs.swap_model == "rate_plus_markup":
                amt = sum(k * self.costs.swap_per_night(p.direction, p.units, price, d) for d, k in days)
            else:  # constant rate: identical arithmetic to V0.4 (regression hash)
                amt = n * self.costs.swap_per_night(p.direction, p.units, price)
            p.swap += amt
            p.nights += n
            self.st.cash -= amt
        p.last_swap_ms = upto_ms

    def _mark(self, i: int) -> float:
        p = self.st.position
        if p is None:
            return self.st.cash
        bid, ask = self._quote(i, "c")
        px = bid if p.direction > 0 else ask
        return self.st.cash + p.units * p.direction * (px - p.entry_price)

    # ---- fills ------------------------------------------------------------------------------------
    def _open_position(self, i: int, intent: Enter) -> None:
        st = self.st
        bid, ask = self._quote(i, "o")
        raw = ask if intent.direction > 0 else bid
        slip = self.costs.slippage(self._atr(i - 1))
        fill = raw + slip * intent.direction
        if self.strategy.benchmark:
            units = math.floor(st.equity / fill / self.unit_step) * self.unit_step
            stop = target = None
            risk_usd = 0.0
        else:
            per_unit = intent.stop_distance + slip + 2 * self.costs.commission_per_oz_side
            budget = st.equity * self.risk.risk_per_trade
            units = math.floor(budget / per_unit / self.unit_step) * self.unit_step
            lev_cap = math.floor(self.risk.max_effective_leverage * st.equity / fill / self.unit_step) * self.unit_step
            units = min(units, lev_cap)
            stop = fill - intent.direction * intent.stop_distance
            target = None if intent.target_distance is None else fill + intent.direction * intent.target_distance
            risk_usd = units * per_unit
            if risk_usd > self.risk.max_open_risk * st.equity + 1e-9:
                units = 0
        if units < self.min_units:
            self.skipped.append({"i": i, "ts": self.ps.ts[i], "reason": "below_min_units", "units": units})
            return
        comm = units * self.costs.commission_per_oz_side
        mid_o = (bid + ask) / 2
        st.cash -= comm + units * slip
        st.position = Position(intent.direction, units, raw, fill, self.ps.ts[i], i, stop, target, intent.max_bars,
                               risk_usd, commission=comm, slippage=units * slip, spread_cost=units * abs(raw - mid_o),
                               last_swap_ms=self.ps.ts[i], benchmark=self.strategy.benchmark)

    def _close_position(self, i: int, raw: float, reason: str, ts: int, atr_i: int) -> None:
        st, p = self.st, self.st.position
        slip = self.costs.slippage(self._atr(atr_i))
        comm = p.units * self.costs.commission_per_oz_side
        gross = p.units * p.direction * (raw - p.entry_price)
        st.cash += gross - comm - p.units * slip
        p.commission += comm
        p.slippage += p.units * slip
        bid, ask = self._quote(i, "c") if reason == "end_of_data" else self._quote(i, "o")
        p.spread_cost += p.units * (ask - bid) / 2  # estimate: half the quoted spread of the exit bar
        net = gross - p.commission - p.slippage - p.swap
        self.trades.append({
            "entry_ts": p.entry_ts, "exit_ts": ts, "direction": p.direction, "units": p.units,
            "entry_price": p.entry_price, "exit_price": raw, "stop": p.stop, "target": p.target, "reason": reason,
            "bars_held": p.bars_held, "gross_pnl": gross, "commission": p.commission, "slippage": p.slippage,
            "swap": p.swap, "swap_nights": p.nights, "spread_cost_est": p.spread_cost, "net_pnl": net,
            "risk_usd": p.risk_usd, "r_multiple": (net / p.risk_usd) if p.risk_usd > 0 else None,
            "mfe_price": p.mfe, "mae_price": p.mae,
            "mfe_r": (p.mfe * p.units / p.risk_usd) if p.risk_usd > 0 else None,
            "mae_r": (p.mae * p.units / p.risk_usd) if p.risk_usd > 0 else None, "benchmark": p.benchmark})
        st.position = None

    # ---- main loop --------------------------------------------------------------------------------
    def step(self, i: int) -> None:
        st, ps = self.st, self.ps
        if i != st.next_i:
            raise RuntimeError(f"bars must be fed in order: expected {st.next_i}, got {i}")
        ts_open, ts_close = ps.ts[i], ps.ts[i] + self.step_ms
        # trading day / week boundaries (equity at the previous close)
        td = trading_day(ts_open)
        day, week = td.isoformat(), "%d-W%02d" % td.isocalendar()[:2]
        if day != st.day:
            st.day, st.day_start_equity = day, st.equity
        if week != st.week:
            st.week, st.week_start_equity = week, st.equity
        # 1. swap up to the open
        self._charge_swap(ts_open, i)
        # 2. pending orders at the open
        pend, st.pending = st.pending, []
        for kind, arg in pend:
            if kind == "exit" and st.position is not None:
                bid, ask = self._quote(i, "o")
                raw = bid if st.position.direction > 0 else ask
                self._close_position(i, raw, arg, ts_open, i - 1)
            elif kind == "enter" and st.position is None and not st.halted:
                self._open_position(i, arg)
        # 3. intrabar stop / target
        p = st.position
        if p is not None:
            if p.direction > 0:
                o, h, l = (self._quote(i, f)[0] for f in ("o", "h", "l"))
                fav, adv = h - p.entry_price, p.entry_price - l
            else:
                o, h, l = (self._quote(i, f)[1] for f in ("o", "h", "l"))
                fav, adv = p.entry_price - l, h - p.entry_price
            p.mfe, p.mae = max(p.mfe, fav), max(p.mae, adv)
            d = p.direction
            hit_stop = p.stop is not None and ((d > 0 and l <= p.stop) or (d < 0 and h >= p.stop))
            hit_tgt = p.target is not None and ((d > 0 and h > p.target) or (d < 0 and l < p.target))
            if hit_stop:
                gap = (d > 0 and o <= p.stop) or (d < 0 and o >= p.stop)
                self._charge_swap(ts_close, i)
                self._close_position(i, o if gap else p.stop, "stop_gap" if gap else "stop", ts_open, i - 1)
            elif hit_tgt:
                self._charge_swap(ts_close, i)
                self._close_position(i, p.target, "target", ts_open, i - 1)
        # 4. mark to market, swap inside the bar, risk state
        if st.position is not None:
            st.position.bars_held += 1
            self._charge_swap(ts_close, i)
        st.equity = self._mark(i)
        p = st.position
        if p is not None:
            margin = p.units * ps.mid_c(i) / self.costs.broker_leverage
            if st.equity < margin * self.costs.stop_out_level:
                bid, ask = self._quote(i, "c")
                self._close_position(i, bid if p.direction > 0 else ask, "broker_stop_out", ts_close, i)
                self.events.append({"i": i, "ts": ts_close, "event": "broker_stop_out", "equity": st.equity})
                st.equity = st.cash
        st.peak = max(st.peak, st.equity)
        self.equity_close.append(st.equity)
        if not st.halted and not self.strategy.benchmark and st.equity <= st.peak * (1 - self.risk.hard_drawdown_stop):
            st.halted = True
            self.events.append({"i": i, "ts": ts_close, "event": "hard_drawdown_halt", "equity": st.equity, "peak": st.peak})
            if st.position is not None:
                st.pending.append(("exit", "halt"))
        st.next_i = i + 1
        if st.halted:
            return
        # 5. strategy decision at the close
        if st.position is not None and st.position.max_bars is not None and st.position.bars_held >= st.position.max_bars:
            st.pending.append(("exit", "time"))
            return
        pos = None if st.position is None else PositionInfo(st.position.direction, st.position.units,
                                                             st.position.entry_price, st.position.bars_held)
        intent = self.strategy.decide(Context(ps, self.feat, i, pos))
        if isinstance(intent, Exit) and st.position is not None:
            st.pending.append(("exit", intent.reason))
        elif isinstance(intent, Enter) and st.position is None:
            veto = self._veto(intent)
            if veto:
                self.skipped.append({"i": i, "ts": ps.ts[i], "reason": veto})
            else:
                st.pending.append(("enter", intent))

    def _veto(self, intent: Enter) -> str | None:
        st = self.st
        if intent.direction not in (1, -1):
            return "bad_direction"
        if not self.strategy.benchmark and not (intent.stop_distance > 0 and math.isfinite(intent.stop_distance)):
            return "no_valid_stop"
        if st.equity <= st.day_start_equity * (1 - self.risk.daily_loss_limit):
            return "daily_loss_limit"
        if st.equity <= st.week_start_equity * (1 - self.risk.weekly_loss_limit):
            return "weekly_loss_limit"
        return None

    def finish(self) -> None:
        st = self.st
        if st.position is not None and len(self.ps):
            i = len(self.ps) - 1
            bid, ask = self._quote(i, "c")
            self._close_position(i, bid if st.position.direction > 0 else ask, "end_of_data", self.ps.ts[i] + self.step_ms, i)
            st.equity = st.cash
            if self.equity_close:
                self.equity_close[-1] = st.equity

    def run(self, start: int = 0, end: int | None = None, finish: bool = True) -> "Engine":
        end = len(self.ps) if end is None else end
        for i in range(start, end):
            self.step(i)
        if finish:
            self.finish()
        return self
