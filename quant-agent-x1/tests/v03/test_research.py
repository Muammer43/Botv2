import json
import math
import sqlite3

import pytest

from rhelpers import frame_from, synth_bars
from qax.core.errors import LockedDataError
from qax.core.timeutil import parse_utc
from qax.data import split
from qax.data.store import MarketStore
from qax.research import analyses
from qax.research.frame import build_frame


def test_trade_costs_are_real_bid_ask():
    bars = synth_bars(n=50, spread=0.4, vol=0.0)  # flat price
    H = analyses.Horizon(frame_from(bars))
    g, net_l = H.trade(0, 5, 1)
    g2, net_s = H.trade(0, 5, -1)
    assert g == pytest.approx(0) and g2 == pytest.approx(0)
    cost = 1e4 * math.log(2000.2 / 1999.8)
    assert net_l == pytest.approx(-cost, rel=1e-9) and net_s == pytest.approx(-cost, rel=1e-9)


def test_horizon_never_spans_a_break():
    fr = frame_from(synth_bars(n=100))
    fr.brk[50] = 1
    H = analyses.Horizon(fr)
    assert H.valid(45, 4) and not H.valid(45, 5) and H.valid(50, 5)


def _prefix_invariant(fn):
    bars = synth_bars(n=2500, phi=0.1)
    full = fn(frame_from(bars))
    assert len(full) > 50
    for cut in range(400, 2500, 113):
        pre = fn(frame_from(bars[:cut]))
        assert pre == [e for e in full if e[0] < cut], f"look-ahead at cut {cut}"


def test_breakout_events_no_lookahead():
    fr = frame_from(synth_bars(n=4000, phi=0.1))
    events, piv, _ = analyses.breakout_events(fr)
    assert len(events) > 50
    by_conf = {(p.confirmed_index, p.price) for p in piv}
    for t, d, level, conf in events:
        assert conf <= t - 1, "level used before its pivot was confirmed"
        assert (conf, level) in by_conf
        # it must be the MOST RECENT confirmed level of that kind known at t-1
        kind = "high" if d > 0 else "low"
        latest = max((p for p in piv if p.kind == kind and p.confirmed_index <= t - 1), key=lambda p: p.confirmed_index)
        assert latest.price == level
        assert (fr.c[t] > level >= fr.c[t - 1]) if d > 0 else (fr.c[t] < level <= fr.c[t - 1])
    # brute force: every bar, latest level of each kind confirmed at or before t-1
    expected = []
    for t in range(1, len(fr)):
        if fr.brk[t] or t < 15:
            continue
        for kind, d in (("high", 1), ("low", -1)):
            known = [p for p in piv if p.kind == kind and p.confirmed_index <= t - 1]
            if not known:
                continue
            lv = max(known, key=lambda p: p.confirmed_index)
            if (d > 0 and fr.c[t] > lv.price >= fr.c[t - 1]) or (d < 0 and fr.c[t] < lv.price <= fr.c[t - 1]):
                expected.append((t, d, lv.price, lv.confirmed_index))
    assert sorted(events) == sorted(expected)
    # prefix invariance at many cut points
    for cut in range(300, 4000, 97):
        pre, _, _ = analyses.breakout_events(frame_from(synth_bars(n=4000, phi=0.1)[:cut]))
        assert pre == [e for e in events if e[0] < cut]


def test_regime_labels_no_lookahead(monkeypatch):
    captured = {}
    orig = analyses._conditional

    def spy(H, events, k, d_of, fid, *a, **kw):
        captured.setdefault(fid, [(i, d_of(i)) for i in events])
        return orig(H, events, k, d_of, fid, *a, **kw)
    monkeypatch.setattr(analyses, "_conditional", spy)

    def labels(fr):
        captured.clear()
        H = analyses.Horizon(fr)
        analyses.regimes(H, "M15")
        analyses.past_return_buckets(H, "M15", analyses.ewma_var(fr, span=200))
        analyses.breakouts(H, "M15")
        return sorted((i, fid, d) for fid, ev in captured.items() if fid.endswith(".k1") for i, d in ev)
    _prefix_invariant(labels)


def test_session_of_handles_us_uk_dst_mismatch():
    s = lambda x: analyses.session_of(parse_utc(x))
    assert s("2026-03-10 07:30") == "asia"      # US already on EDT, UK still GMT: London opens 08:00 UTC
    assert s("2026-03-10 08:00") == "london"
    assert s("2026-07-08 07:00") == "london"    # 08:00 BST
    assert s("2026-07-08 12:00") == "ny_am"     # 08:00 EDT
    assert s("2026-12-02 13:00") == "ny_am"     # 08:00 EST
    assert s("2026-12-02 22:30") == "rollover"  # 17:30 EST


def test_er_thresholds_reproducible():
    a = analyses.rw_er_quantiles(20, 5000)
    assert a == analyses.rw_er_quantiles(20, 5000) and 0 < a[0] < a[1] < 1


@pytest.fixture
def dev_store(tmp_path):
    s = MarketStore(tmp_path / "market.db")
    s.ingest(synth_bars(start="2026-01-05 00:00", n=4000), "evtradelabs", {}, reject_closed_market=False)
    bounds = {"development": ("2026-01-05", "2026-02-09"), "validation": ("2026-02-09", "2026-02-16"),
              "final_test": ("2026-02-16", "2026-03-01")}
    return s, split.compute_lock(s.con, bounds=bounds)


def test_frame_refuses_non_development_and_respects_end(dev_store):
    s, lock = dev_store
    with pytest.raises(LockedDataError):
        build_frame(split.DataView(s, lock, "validation"), "M15")
    fr = build_frame(split.DataView(s, lock, "development"), "H1")
    assert fr.ts[-1] < parse_utc("2026-02-09") and len(fr) > 100


def test_run_research_records_every_test(dev_store, tmp_path):
    from qax.research.report import write
    from qax.research.run import run_research
    s, lock = dev_store
    res = run_research(split.DataView(s, lock, "development"), tmp_path / "research.db", log=lambda m: None)
    con = sqlite3.connect(tmp_path / "research.db")
    n = con.execute("SELECT COUNT(*) FROM findings WHERE run_id=?", (res["run_id"],)).fetchone()[0]
    assert n == res["n_tests"] > 50
    row = con.execute("SELECT phase, lock_id, n_tests, status FROM research_runs").fetchone()
    assert row == ("development", lock["lock_id"], n, "ok")
    assert all(0 <= f["q_bh"] <= 1 and f["q_bh"] >= f["p"] - 1e-12 for f in res["findings"])
    summ = write(res, tmp_path / "rep")
    import xml.etree.ElementTree as ET
    for svg in (tmp_path / "rep").glob("*.svg"):
        ET.parse(svg)
    assert summ["charts"] >= 5 and (tmp_path / "rep" / "MARKET_RESEARCH_DEV.md").exists()


def test_svg_axis_covers_data():
    from qax.research import svgchart
    t = svgchart._ticks(0, 0.273)
    assert t[-1] >= 0.273 and t[0] <= 0
