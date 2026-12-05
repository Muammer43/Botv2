import pytest

from bthelpers import ZERO, Script, engine, series
from qax.backtest.costs import CostModel, rollovers_between
from qax.backtest.strategy import Enter, Exit
from qax.core.timeutil import parse_utc

FLAT = (100.0, 100.5, 99.5, 100.0)


def test_entry_next_open_at_ask_and_stop_exit():
    rows = [FLAT, (100, 100.5, 99.5, 100.2), (100.2, 100.4, 97.0, 98.0), FLAT]
    e = engine(series(rows, spread=0.2), Script({0: Enter(1, 2.0)})).run()
    t = e.trades[0]
    assert t["entry_ts"] == e.ps.ts[1] and t["entry_price"] == pytest.approx(100.1)  # ask at open of bar 1
    assert t["reason"] == "stop" and t["exit_price"] == pytest.approx(98.1)
    assert t["units"] == 25  # floor(50 / 2.0)
    assert t["gross_pnl"] == pytest.approx(25 * (98.1 - 100.1))


def test_gap_through_stop_fills_at_open():
    rows = [FLAT, FLAT, (96.0, 96.5, 95.5, 96.0), FLAT]
    t = engine(series(rows), Script({0: Enter(1, 2.0)})).run().trades[0]
    assert t["reason"] == "stop_gap" and t["exit_price"] == pytest.approx(95.9)  # bid open, worse than the stop


def test_stop_and_target_in_same_bar_is_stop():
    rows = [FLAT, FLAT, (100, 104.0, 97.0, 100), FLAT]
    t = engine(series(rows), Script({0: Enter(1, 2.0, 2.0)})).run().trades[0]
    assert t["reason"] == "stop"


def test_target_needs_trade_through_not_touch():
    # spread 0.5 (binary-exact): long entry ask 100.25 -> target 102.25; bid high = mid high - 0.25
    touch = [FLAT, FLAT, (100, 102.5, 99.75, 100), FLAT]          # bid high = 102.25 exactly
    t = engine(series(touch, spread=0.5), Script({0: Enter(1, 5.0, 2.0)})).run().trades[0]
    assert t["reason"] == "end_of_data"
    through = [FLAT, FLAT, (100, 102.75, 99.75, 100), FLAT]
    t = engine(series(through, spread=0.5), Script({0: Enter(1, 5.0, 2.0)})).run().trades[0]
    assert t["reason"] == "target" and t["exit_price"] == 102.25


def _mirror(rows, c=200.0):
    return [(c - o, c - lo, c - hi, c - cl) for o, hi, lo, cl in rows]


def test_long_short_pnl_symmetry_with_costs():
    rows = [FLAT, (100, 101, 99.6, 100.8), (100.8, 102.5, 100.5, 102), (102, 102.2, 100.9, 101), FLAT, FLAT]
    costs = CostModel(0.035, 0.02, 0.0, 0.0, 0.0)
    a = engine(series(rows), Script({0: Enter(1, 3.0, None, 3)}), costs=costs).run().trades[0]
    b = engine(series(_mirror(rows)), Script({0: Enter(-1, 3.0, None, 3)}), costs=costs).run().trades[0]
    for k in ("units", "gross_pnl", "commission", "slippage", "net_pnl", "bars_held", "reason"):
        assert a[k] == pytest.approx(b[k]), k
    assert a["mfe_price"] == pytest.approx(b["mfe_price"]) and a["mae_price"] == pytest.approx(b["mae_price"])


def test_commission_slippage_accounting_and_equity():
    rows = [FLAT] * 6
    costs = CostModel(0.035, 0.05, 0.0, 0.0, 0.0)
    e = engine(series(rows), Script({0: Enter(1, 1.0, None, 2)}), costs=costs).run()
    t = e.trades[0]
    u = t["units"]
    assert u == 44  # floor(50 / (1.0 stop + 0.05 slippage + 2 x 0.035 commission))
    assert t["commission"] == pytest.approx(2 * u * 0.035) and t["slippage"] == pytest.approx(2 * u * 0.05)
    assert t["gross_pnl"] == pytest.approx(-u * 0.2)  # bought ask, sold bid
    assert e.equity_close[-1] == pytest.approx(10000 + t["net_pnl"])
    assert t["reason"] == "time" and t["bars_held"] == 2


def test_exit_signal_and_end_of_data():
    rows = [FLAT] * 5
    e = engine(series(rows), Script({0: Enter(1, 1.0), 2: Exit("signal")})).run()
    assert e.trades[0]["reason"] == "signal" and e.trades[0]["exit_ts"] == e.ps.ts[3]
    e = engine(series(rows), Script({1: Enter(-1, 1.0)})).run()
    assert e.trades[0]["reason"] == "end_of_data" and e.st.position is None


def test_missing_bar_order_fills_at_next_available_open():
    rows = [FLAT, (103, 103.5, 102.5, 103), FLAT]
    e = engine(series(rows, gaps=(1,)), Script({0: Enter(1, 5.0)})).run()
    assert e.trades[0]["entry_price"] == pytest.approx(103.1)


def test_rollover_counting_and_wednesday_triple():
    a = parse_utc("2026-12-01 12:00")   # Tue
    assert rollovers_between(a, parse_utc("2026-12-01 23:00")) == 1          # Tue 17:00 EST = 22:00 UTC
    assert rollovers_between(a, parse_utc("2026-12-02 23:00")) == 4          # + Wed triple
    assert rollovers_between(a, parse_utc("2026-12-08 12:00")) == 7          # one full week = 7 nights
    assert rollovers_between(a, a) == 0


def test_swap_charged_on_holding():
    rows = [FLAT] * 200
    costs = CostModel(0, 0, 0, 0.055, 0.015)
    e = engine(series(rows, start="2026-12-01 18:00"), Script({0: Enter(1, 10.0)}), costs=costs).run()
    t = e.trades[0]
    assert t["swap_nights"] >= 1
    assert t["swap"] == pytest.approx(t["swap_nights"] * t["units"] * 100.0 * 0.055 / 360, rel=1e-6)
