import json
import sqlite3
import sys
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "v04"))
from bthelpers import engine, random_walk  # noqa: E402

from qax.backtest import metrics  # noqa: E402
from qax.backtest.costs import CostModel  # noqa: E402
from qax.backtest.features import standard  # noqa: E402
from qax.backtest.strategy import PivotBreakout  # noqa: E402
from qax.core.config import load_config  # noqa: E402
from qax.core.errors import LockedDataError  # noqa: E402
from qax.discovery import generator, loop  # noqa: E402
from qax.discovery.families import DISABLED, TEMPLATES  # noqa: E402
from qax.discovery.ledger import Ledger  # noqa: E402
from qax.dsl.dna import StrategyDNA  # noqa: E402
from qax.dsl.expr import DSLError, Frame  # noqa: E402
from qax.dsl.strategy import DSLStrategy, signal_columns  # noqa: E402

BASE = dict(name="t", family="A", template="A1", hypothesis="h", rationale="r", timeframe="H1",
            long_entry="close > lag(highest(high, 20), 1)", stop_atr=2.0, max_bars=5)


# ---------------- DNA ----------------
def test_dna_hashes_identify_logic_not_text():
    a = StrategyDNA(**BASE)
    b = StrategyDNA(**dict(BASE, name="other", hypothesis="different words", rationale="x"))
    c = StrategyDNA(**dict(BASE, long_entry="close>lag(highest(high,20),1)"))   # whitespace only
    d = StrategyDNA(**dict(BASE, max_bars=6))
    assert a.logic_hash() == b.logic_hash() == c.logic_hash() != d.logic_hash()
    assert a.content_hash() != b.content_hash()
    assert a.strategy_id().startswith("S-") and len(a.strategy_id()) == 14


def test_dna_roundtrip_tamper_and_unknown_fields():
    a = StrategyDNA(**BASE)
    assert StrategyDNA.from_json(a.to_json()).logic_hash() == a.logic_hash()
    doc = json.loads(a.to_json())
    doc["long_entry"] = "close > open"
    with pytest.raises(DSLError, match="logic_hash"):
        StrategyDNA.from_dict(doc)
    for extra in ({"risk_per_trade": 0.05}, {"position_size": 100}, {"code": "import os"}):
        with pytest.raises(DSLError, match="unknown"):
            StrategyDNA.from_dict(dict(json.loads(a.to_json()), **extra))


@pytest.mark.parametrize("bad", [dict(timeframe="D1"), dict(market="EURUSD"), dict(family="Z"), dict(stop_atr=0),
                                 dict(stop_atr=50), dict(target_atr=0.1), dict(max_bars=0), dict(long_entry=None),
                                 dict(hypothesis=""), dict(long_entry="close + 1"), dict(validation_status="live"),
                                 dict(parameters={"x": [1, 2]}), dict(long_entry="__import__('os')")])
def test_dna_validation_rejects(bad):
    with pytest.raises(DSLError):
        StrategyDNA(**dict(BASE, **bad)).validate()


# ---------------- DSL strategy in the engine ----------------
def test_dsl_h2_equals_handcoded_pivot_breakout():
    """The DSL path must trade exactly like the hand-written V0.4 reference rule (same engine)."""
    ps = random_walk(6000, seed=21, tf="H4")
    feats = standard(ps)
    t = next(t for t in TEMPLATES if t.id == "H2")
    dna = generator.build(t, {"tf": "H4", "stop": 2.0, "target": None, "hold": 5})
    sig = signal_columns(dna, Frame(ps, feats))
    costs = CostModel()
    a = engine(ps, DSLStrategy(dna), costs=costs, feats=dict(feats, **sig)).run()
    b = engine(ps, PivotBreakout(longs=True, shorts=False), costs=costs, feats=feats).run()
    assert len(a.trades) > 20
    assert metrics.result_hash(a) == metrics.result_hash(b)


def test_dsl_strategy_snapshot_restart_consistency():
    ps = random_walk(3000, seed=2, tf="H1")
    feats = standard(ps)
    dna = StrategyDNA(**dict(BASE, short_entry="close < lag(lowest(low, 20), 1)", long_exit="close < sma(close, 10)"))
    fx = dict(feats, **signal_columns(dna, Frame(ps, feats)))
    one = engine(ps, DSLStrategy(dna), costs=CostModel(), feats=fx).run()
    a = engine(ps, DSLStrategy(dna), costs=CostModel(), feats=fx)
    a.run(0, 1500, finish=False)
    b = engine(ps, DSLStrategy(dna), costs=CostModel(), feats=fx)
    b.restore(a.snapshot())
    b.run(1500)
    assert metrics.result_hash(b) == metrics.result_hash(one) and len(one.trades) > 10


def test_signals_prefix_invariant_through_engine():
    ps = random_walk(2500, seed=8, tf="H1")
    t = next(t for t in TEMPLATES if t.id == "F1")
    dna = generator.build(t, {"tf": "H1", "n": 20, "z": 2.0, "e": 0.3, "stop": 2.0, "target": None, "hold": 30})
    from qax.backtest.series import PriceSeries
    full = signal_columns(dna, Frame(ps))
    cut = PriceSeries("H1")
    for i in range(1700):
        cut.append(ps.ts[i], ps.bo[i], ps.bh[i], ps.bl[i], ps.bc[i], ps.ao[i], ps.ah[i], ps.al[i], ps.ac[i], ps.brk[i])
    part = signal_columns(dna, Frame(cut))
    assert all(part[k] == full[k][:1700] for k in full)


# ---------------- generator / families ----------------
def test_generator_deterministic_numbers_only_and_all_valid():
    a = [(t.id, json.dumps(p, sort_keys=True), d.logic_hash()) for t, p, d in generator.generate(seed=1)]
    b = [(t.id, json.dumps(p, sort_keys=True), d.logic_hash()) for t, p, d in generator.generate(seed=1)]
    c = [(t.id, json.dumps(p, sort_keys=True)) for t, p, d in generator.generate(seed=2)]
    assert a == b and [x[:2] for x in a] != c and len({x[2] for x in a}) == len(a)
    assert {x[0][0] for x in a}.isdisjoint(DISABLED)
    with pytest.raises(ValueError):
        generator._fmt("1); import os")
    for t in TEMPLATES:
        assert t.hypothesis and t.rationale and t.behaviour and (t.long_entry or t.short_entry)


def test_disabled_families_have_reasons():
    assert set(DISABLED) == {"I", "K", "L"} and all(len(v) > 40 for v in DISABLED.values())


# ---------------- ledger ----------------
def test_ledger_is_append_only(tmp_path):
    led = Ledger(tmp_path / "r.db")
    tid = led.register_trial(None, "S-x", "A1", "A", "development", "lock")
    led.record_result(tid, "ok", {"a": float("inf")}, {"passed": False}, False)
    led.fail(None, "A1", "screen", "x")
    for sql in ("UPDATE trial_ledger SET template='B1'", "DELETE FROM trial_ledger",
                "UPDATE trial_results SET passed_screen=1", "DELETE FROM trial_results", "DELETE FROM failed_ideas"):
        with pytest.raises(sqlite3.DatabaseError, match="append-only"):
            led.con.execute(sql)
    assert json.loads(led.con.execute("SELECT metrics FROM trial_results").fetchone()[0]) == {"a": None}


# ---------------- loop ----------------
class FakeView:
    def __init__(self, phase="development"):
        self.phase = phase
        self.lock = {"lock_id": "testlock"}


@pytest.fixture
def cfg():
    c = load_config()
    c.data["costs"]["swap_model"] = "fixed"
    return c


@pytest.fixture
def fake_series(monkeypatch):
    data = {"H1": random_walk(3000, seed=31, tf="H1"), "H4": random_walk(1500, seed=32, tf="H4")}
    calls = []
    monkeypatch.setattr(loop, "from_view", lambda view, tf: (calls.append(tf), data[tf])[1])
    return calls


@pytest.mark.parametrize("phase", ["validation", "final_test", "forward"])
def test_discovery_refuses_non_development_data(tmp_path, cfg, fake_series, phase):
    with pytest.raises(LockedDataError):
        loop.discover(FakeView(phase), cfg, tmp_path / "r.db", max_trials=2)
    assert fake_series == []          # nothing was loaded
    assert not (tmp_path / "r.db").exists()


def test_real_dataview_blocks_validation_reads(tmp_path):
    from qax.data import split
    from qax.data.store import MarketStore
    s = MarketStore(tmp_path / "m.db")
    lock = {"lock_id": "x", "symbol": "XAUUSD", "tf": "M15",
            "segments": {"development": {"start": "2010-01-01T00:00:00Z", "end": "2020-02-13T00:00:00Z"},
                         "validation": {"end": "2023-07-10T00:00:00Z"}, "final_test": {"end": "2026-12-02T00:00:00Z"}}}
    v = split.DataView(s, lock, "development")
    with pytest.raises(LockedDataError):
        list(v.bars(end=split.parse_utc("2021-01-01T00:00:00Z")))
    with pytest.raises(LockedDataError):
        split.DataView(s, lock, "final_test")


def test_ai_modes_not_available_offline_is_default(tmp_path, cfg, fake_series):
    with pytest.raises(NotImplementedError):
        loop.discover(FakeView(), cfg, tmp_path / "r.db", mode="ai")
    assert cfg["discovery"]["mode"] == "offline"


def test_discovery_budget_ledger_persistence_and_duplicates(tmp_path, cfg, fake_series, monkeypatch):
    import socket
    monkeypatch.setattr(socket, "socket", lambda *a, **k: (_ for _ in ()).throw(AssertionError("network used")))
    db = tmp_path / "r.db"
    r1 = loop.discover(FakeView(), cfg, db, seed=0, max_trials=5, log=lambda m: None)
    assert r1["stats"]["new_trials"] == 5 and len(r1["trials"]) == 5 and r1["stats"]["legacy_trials_recorded"] == 3
    for t in r1["trials"]:
        assert set(t["screen"]) == {"passed", "reasons"} and "hash" in t["m1"]
    r2 = loop.discover(FakeView(), cfg, db, seed=0, max_trials=5, log=lambda m: None)
    # same seed -> the first 5 candidates are duplicates (not new trials); the budget moves on to new ones
    assert r2["stats"]["duplicates"] == 5 and r2["stats"]["new_trials"] == 5
    assert r2["stats"].get("legacy_trials_recorded") == 0
    led = Ledger(db)
    c = led.counts()
    assert c["trials_total"] == 13 and c["discovery_runs"] == 2 and c["strategies"] == 10
    n_failed = led.con.execute("SELECT COUNT(*) FROM failed_ideas WHERE stage='duplicate'").fetchone()[0]
    assert n_failed == 5
    # every trial has exactly one result row, registered before it
    rows = led.con.execute("SELECT l.id, l.registered_at, r.finished_at FROM trial_ledger l JOIN trial_results r "
                           "ON r.trial_id = l.id").fetchall()
    assert len(rows) == 10 and all(a <= b for _, a, b in rows)


def test_trial_is_registered_even_if_backtest_crashes(tmp_path, cfg, fake_series, monkeypatch):
    monkeypatch.setattr(loop, "signal_columns", lambda dna, frame: (_ for _ in ()).throw(RuntimeError("boom")))
    r = loop.discover(FakeView(), cfg, tmp_path / "r.db", max_trials=2, log=lambda m: None)
    led = Ledger(tmp_path / "r.db")
    assert r["stats"]["errors"] == 2 and led.counts()["trials_development"] == 5
    assert led.con.execute("SELECT COUNT(*) FROM trial_results WHERE status='error'").fetchone()[0] == 2


def test_screen_thresholds():
    g = load_config()["gates"]
    good = {"trades": 80, "halted": False, "profit_factor": 1.5, "expectancy_r": 0.2, "max_drawdown_pct": 8, "sharpe": 1.2}
    assert loop.screen(good, {"total_return_pct": 3}, g)["passed"]
    for k, v in (("trades", 49), ("halted", True), ("profit_factor", 1.29), ("expectancy_r", 0.149),
                 ("max_drawdown_pct", 15.0), ("sharpe", 1.0), ("profit_factor", None)):
        assert not loop.screen(dict(good, **{k: v}), {"total_return_pct": 3}, g)["passed"], k
    assert not loop.screen(good, {"total_return_pct": -0.1}, g)["passed"]


def test_contradictory_long_and_short_signals_do_not_trade():
    ps = random_walk(800, seed=3, tf="H1")
    feats = standard(ps)
    dna = StrategyDNA(**dict(BASE, long_entry="close > 0", short_entry="close > 0", max_bars=3))
    fx = dict(feats, **signal_columns(dna, Frame(ps, feats)))
    assert not engine(ps, DSLStrategy(dna), costs=CostModel(), feats=fx).run().trades
    one = StrategyDNA(**dict(BASE, long_entry="close > 0", short_entry=None, max_bars=3))
    fx1 = dict(feats, **signal_columns(one, Frame(ps, feats)))
    assert engine(ps, DSLStrategy(one), costs=CostModel(), feats=fx1).run().trades


def test_no_trade_regime_and_exit_rules():
    ps = random_walk(1500, seed=4, tf="H1")
    feats = standard(ps)
    base = dict(BASE, long_entry="close > open", max_bars=50)
    run = lambda d: engine(ps, DSLStrategy(d), costs=CostModel(), feats=dict(feats, **signal_columns(d, Frame(ps, feats)))).run()  # noqa: E731
    assert not run(StrategyDNA(**dict(base, no_trade="close > 0"))).trades
    assert not run(StrategyDNA(**dict(base, regime="close < 0"))).trades
    ex = run(StrategyDNA(**dict(base, long_exit="close < open")))
    assert ex.trades and any(t["reason"] == "rule" for t in ex.trades)
    assert max(t["bars_held"] for t in ex.trades) < 50
