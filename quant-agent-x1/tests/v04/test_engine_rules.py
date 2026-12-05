import ast
import pathlib

import pytest

from bthelpers import ZERO, Script, engine, random_walk, series
from qax.backtest import metrics
from qax.backtest.costs import CostModel
from qax.backtest.engine import RiskLimits
from qax.backtest.features import standard
from qax.backtest.strategy import BuyAndHold, Context, Enter, LookAheadError, PivotBreakout, RandomEntry

FLAT = (100.0, 100.5, 99.5, 100.0)
COSTS = CostModel()


def test_size_below_minimum_is_skipped_and_leverage_cap():
    e = engine(series([FLAT] * 4), Script({0: Enter(1, 80.0)})).run()   # 50 / 80 < 1 oz
    assert not e.trades and e.skipped[0]["reason"] == "below_min_units"
    e = engine(series([FLAT] * 4), Script({0: Enter(1, 0.01)})).run()  # risk sizing would give 5000 oz
    assert e.trades[0]["units"] == 199                                   # 2x leverage: floor(20000 / 100.1)


def test_no_martingale_size_follows_equity_only():
    rows = [FLAT, FLAT, (100, 100.2, 95, 95.5), (95.5, 96, 95, 95.5), (95.5, 96, 95, 95.5), FLAT, FLAT]
    e = engine(series(rows), Script({0: Enter(1, 2.0), 4: Enter(1, 2.0)})).run()
    first, second = e.trades
    assert first["net_pnl"] < 0 and second["units"] <= first["units"]


def test_daily_loss_limit_blocks_new_entries():
    gap = [FLAT, FLAT, (94, 94.2, 93.8, 94), (94, 94.2, 93.8, 94), FLAT, FLAT]
    e = engine(series(gap), Script({0: Enter(1, 1.0), 3: Enter(1, 1.0)})).run()
    # 50 oz stopped through a ~5 $ gap: ~3 % loss in one day (< 15 % hard stop) -> next entry vetoed
    loss = -e.trades[0]["net_pnl"] / 10000
    assert e.trades[0]["reason"] == "stop_gap" and 0.02 < loss < 0.15
    assert e.skipped[-1]["reason"] == "daily_loss_limit" and len(e.trades) == 1


def test_hard_drawdown_halts_for_good():
    tight = (100.0, 100.1, 99.9, 100.0)   # range narrower than the 0.5 stop
    crash = [tight, tight, (80, 80.1, 79.9, 80), (80, 80.1, 79.9, 80)] + [tight] * 4
    e = engine(series(crash), Script({0: Enter(1, 0.5), 3: Enter(1, 0.5), 5: Enter(1, 0.5)})).run()
    # 100 oz gapped 20 $ through the stop: -20 % -> halt; later intents never execute
    assert e.st.halted and e.events[0]["event"] == "hard_drawdown_halt"
    assert len(e.trades) == 1 and e.trades[0]["reason"] == "stop_gap"


def test_broker_stop_out_liquidates_even_the_benchmark():
    rows = [FLAT] * 40
    costs = CostModel(0, 0, 0, swap_long_rate=360.0, swap_short_rate=0.0)   # one night costs 99 x 100 $ -> equity ~80 $ < 50 % of 495 $ margin
    e = engine(series(rows, start="2026-12-01 20:00"), BuyAndHold(), costs=costs).run()
    assert e.trades[0]["reason"] == "broker_stop_out" and e.events[-1]["event"] == "broker_stop_out"
    assert min(e.equity_close) > 0


def test_benchmark_is_exempt_from_risk_guard():
    rows = [FLAT, FLAT] + [(100 - 3 * k, 100 - 3 * k + .2, 100 - 3 * k - 3, 100 - 3 * k - 3) for k in range(10)] + [FLAT] * 3
    e = engine(series(rows), BuyAndHold()).run()
    assert not e.st.halted and e.trades[0]["reason"] == "end_of_data" and e.trades[0]["units"] == 99


def test_context_cannot_read_future():
    ps = series([FLAT] * 5)
    ctx = Context(ps, standard(ps), 2, None)
    assert ctx.close(0) == pytest.approx(100.0)
    with pytest.raises(LookAheadError):
        ctx.close(-1)
    with pytest.raises(IndexError):
        ctx.close(3)


def test_features_prefix_invariant_and_streaming():
    ps = random_walk(1500, seed=3)
    full = standard(ps)
    for n in (100, 777, 1499):
        pre = standard(ps.head(n))
        for k in full:
            assert pre[k] == full[k][:n], k
    from qax.indicators.core import ATR
    a = ATR(14)
    stream = [a.update(ps.mid("h", i), ps.mid("l", i), ps.mid_c(i - 1) if i else ps.mid_c(i)) for i in range(len(ps))]
    assert stream == full["atr14"]


def _run(ps, strat, costs=COSTS):
    return engine(ps, strat, costs=costs).run()


def test_deterministic_and_regression_hash():
    ps = random_walk(4000, seed=7)
    a = _run(ps, RandomEntry(seed=3, p=0.05))
    b = _run(ps, RandomEntry(seed=3, p=0.05))
    assert metrics.result_hash(a) == metrics.result_hash(b)
    assert len(a.trades) > 50
    # frozen regression value: changes only when engine semantics change (then update deliberately)
    assert metrics.result_hash(a) == REGRESSION_HASH


REGRESSION_HASH = "6595e8a0a5375ec9b1b66df0cef589b6a5fae7f074624a04324dd5ff4e066cb9"  # frozen 2026-12-05, v0.4.0


def test_restart_consistency():
    ps = random_walk(3000, seed=11)
    feats = standard(ps)
    one = engine(ps, PivotBreakout(), costs=COSTS, feats=feats).run()
    for cut in (500, 1234, 2999):
        a = engine(ps, PivotBreakout(), costs=COSTS, feats=feats)
        a.run(0, cut, finish=False)
        blob = a.snapshot()
        b = engine(ps, PivotBreakout(), costs=COSTS, feats=feats)
        b.restore(blob)
        b.run(cut, None)
        assert b.trades == one.trades and b.equity_close == one.equity_close
        assert metrics.result_hash(b) == metrics.result_hash(one)


def test_batch_equals_incremental_and_future_change_does_not_alter_past():
    ps = random_walk(3000, seed=5)
    full = _run(ps, PivotBreakout())
    for cut in (800, 2100):
        pre = _run(ps.head(cut), PivotBreakout())
        closed = [t for t in full.trades if t["exit_ts"] <= ps.ts[cut - 1]]
        assert pre.trades[:len(closed)] == closed
        assert pre.equity_close[:cut - 1] == full.equity_close[:cut - 1]
        # change the future bars only
        alt = ps.head(len(ps))
        for f in ("bo", "bh", "bl", "bc", "ao", "ah", "al", "ac"):
            arr = getattr(alt, f)
            for j in range(cut, len(alt)):
                arr[j] = arr[j] * 1.03
        changed = _run(alt, PivotBreakout())
        assert [t for t in changed.trades if t["exit_ts"] <= ps.ts[cut - 1]] == closed


def test_reference_strategies_run_and_metrics():
    ps = random_walk(4000, seed=9)
    for s in (BuyAndHold(), RandomEntry(seed=1), PivotBreakout()):
        e = _run(ps, s)
        m = metrics.compute(e)
        assert m["bars"] == 4000 and "max_drawdown_pct" in m and m["hash"]
        if m["trades"]:
            c = m["costs"]
            assert c["net_pnl"] == pytest.approx(c["gross_pnl"] - c["commission"] - c["slippage"] - c["swap"])
            assert m["final_equity"] == pytest.approx(10000 + c["net_pnl"])
    stressed = metrics.compute(_run(ps, RandomEntry(seed=1), COSTS.stressed(2.0)))
    base = metrics.compute(_run(ps, RandomEntry(seed=1)))
    assert stressed["final_equity"] < base["final_equity"]


FORBIDDEN = {"os", "subprocess", "socket", "urllib", "http", "requests", "httpx", "shutil", "importlib", "ctypes", "pickle"}


def test_strategy_and_engine_have_no_io_or_dynamic_code():
    root = pathlib.Path(__file__).resolve().parents[2] / "qax" / "backtest"
    for f in root.glob("*.py"):
        tree = ast.parse(f.read_text())
        for node in ast.walk(tree):
            if isinstance(node, (ast.Import, ast.ImportFrom)):
                names = [a.name for a in node.names] if isinstance(node, ast.Import) else [node.module or ""]
                for n in names:
                    assert n.split(".")[0] not in FORBIDDEN, f"{f.name} imports {n}"
            if isinstance(node, ast.Call) and isinstance(node.func, ast.Name):
                assert node.func.id not in ("eval", "exec", "compile", "__import__", "open"), f"{f.name}: {node.func.id}"
    allowed = {"__future__", "hashlib", "dataclasses", "typing", "math"}
    tree = ast.parse((root / "strategy.py").read_text())
    for node in ast.walk(tree):
        if isinstance(node, ast.Import):
            assert all(a.name in allowed for a in node.names)
        if isinstance(node, ast.ImportFrom):
            assert node.module in allowed
