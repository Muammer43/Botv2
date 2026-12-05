import sys
from datetime import date
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "v04"))
from bthelpers import Script, engine, series  # noqa: E402

from qax.backtest.costs import CostModel, rollover_days  # noqa: E402
from qax.backtest.rates import RateTable, RateUnavailable  # noqa: E402
from qax.backtest.strategy import Enter  # noqa: E402
from qax.core.errors import ProviderError  # noqa: E402
from qax.core.timeutil import parse_utc  # noqa: E402
from qax.data.providers import fred  # noqa: E402
from qax.database.connection import connect  # noqa: E402
from qax.database.migrate import migrate  # noqa: E402

CSV = b"observation_date,DFF\n2026-01-01,4.00\n2026-01-02,.\n2026-01-05,4.10\n2026-01-06,3.50\n"


def test_parse_csv_valid_and_missing_values_are_skipped_not_filled():
    rows = fred.parse_csv(CSV, "DFF")
    assert rows == [("2026-01-01", 4.0), ("2026-01-05", 4.1), ("2026-01-06", 3.5)]


@pytest.mark.parametrize("raw", [
    b"date,XYZ\n2026-01-01,1\n",                       # wrong header
    b"observation_date,DFF\n2026-01-01;1\n",           # malformed row
    b"observation_date,DFF\n2026-13-01,1\n",           # impossible date
    b"observation_date,DFF\n2026-01-02,1\n2026-01-01,1\n",  # not increasing
    b"observation_date,DFF\n2026-01-01,99\n",          # implausible value
    b"observation_date,DFF\n2026-01-01,.\n",           # empty
    b"observation_date,DFF\n2026-01-01,nan\n",         # NaN
    b"observation_date,DFF\n2026-01-01,1e3x\n",        # not a number
    "observation_date,DFF\n2026-01-01,1é\n".encode(),  # non-ascii
    b"observation_date,DFF\n" + b"2026-01-01,1\n" * 500_000,  # oversized
], ids=["header", "row", "date", "order", "value", "empty", "nan", "notnum", "nonascii", "oversized"])
def test_parse_csv_rejects_bad_input(raw):
    with pytest.raises(ProviderError):
        fred.parse_csv(raw, "DFF")


def test_fetch_uses_fixed_url_and_wraps_network_errors():
    seen = []
    rows = fred.fetch("DFF", transport=lambda url, t: (seen.append(url), CSV)[1])
    assert seen == ["https://fred.stlouisfed.org/graph/fredgraph.csv?id=DFF"] and len(rows) == 3
    with pytest.raises(ProviderError):
        fred.fetch("DFF&x=1", transport=lambda u, t: CSV)          # series id injection
    def boom(u, t):
        raise OSError("network down")
    with pytest.raises(ProviderError, match="download failed"):
        fred.fetch("DFF", transport=boom)


def test_store_rates_idempotent_and_records_revisions(tmp_path):
    con = connect(tmp_path / "m.db")
    migrate(con, "market")
    a = fred.store_rates(con, "DFF", fred.parse_csv(CSV, "DFF"), 1)
    b = fred.store_rates(con, "DFF", fred.parse_csv(CSV, "DFF"), 2)
    c = fred.store_rates(con, "DFF", [("2026-01-06", 3.25)], 3)
    assert (a["inserted"], b["inserted"], b["identical"], c["revised"]) == (3, 0, 3, 1)
    t = RateTable.from_db(con)
    assert t.rate(date(2026, 1, 7)) == pytest.approx(0.0325)


def test_rate_table_is_as_of_strictly_before_and_never_invents():
    t = RateTable("DFF", [("2026-01-01", 4.0), ("2026-01-05", 4.1)], max_stale_days=10)
    assert t.rate(date(2026, 1, 5)) == pytest.approx(0.04)     # same-day value not yet known
    assert t.rate(date(2026, 1, 6)) == pytest.approx(0.041)
    with pytest.raises(RateUnavailable):
        t.rate(date(2026, 1, 1))                               # nothing before
    with pytest.raises(RateUnavailable):
        t.rate(date(2026, 2, 1))                               # stale > 10 days


def test_swap_rates_by_side_floor_credit_and_stress():
    t = RateTable("DFF", [("2026-01-01", 4.0)])
    d = date(2026, 1, 2)
    cm = CostModel(swap_model="rate_plus_markup", swap_long_markup=0.025, swap_short_markup=0.015, rates=t)
    assert cm.annual_swap_rate(1, d) == pytest.approx(0.065)
    assert cm.annual_swap_rate(-1, d) == 0.0                   # 1.5 % - 4 % < 0 -> floored, no credit
    cr = CostModel(swap_model="rate_plus_markup", swap_allow_credit=True, rates=t)
    assert cr.annual_swap_rate(-1, d) == pytest.approx(-0.025)
    assert cr.stressed(2).annual_swap_rate(-1, d) == pytest.approx(-0.025)  # stress never enlarges a credit
    assert cm.stressed(2).annual_swap_rate(1, d) == pytest.approx(0.13)
    low = RateTable("DFF", [("2026-01-01", 0.1)])
    assert CostModel(swap_model="rate_plus_markup", rates=low).annual_swap_rate(-1, d) == pytest.approx(0.014)
    assert cm.without_financing().annual_swap_rate(1, d) == 0.0
    with pytest.raises(ValueError):
        CostModel(swap_model="rate_plus_markup")               # needs a rate table
    with pytest.raises(ValueError):
        CostModel(swap_model="magic")


def test_engine_charges_each_night_at_its_own_rate():
    # rate changes mid-holding: nights before 2026-01-07 at 4 %, from then (as-of previous day) at 2 %
    t = RateTable("DFF", [("2026-01-01", 4.0), ("2026-01-06", 2.0)])
    cm = CostModel(0, 0, 0, swap_model="rate_plus_markup", swap_long_markup=0.0, rates=t)
    flat = (100.0, 100.5, 99.5, 100.0)
    ps = series([flat] * 40, start="2026-01-05 12:00", tf="H4", spread=0.0)
    e = engine(ps, Script({0: Enter(1, 1.0, None, 30)}), costs=cm).run()
    tr = e.trades[0]
    days = rollover_days(tr["entry_ts"], tr["exit_ts"], 2)
    expect = sum(k * tr["units"] * 100.0 * (0.04 if d <= date(2026, 1, 6) else 0.02) / 360 for d, k in days)
    assert len(days) >= 4 and tr["swap"] == pytest.approx(expect)
    fixed = engine(ps, Script({0: Enter(1, 1.0, None, 30)}), costs=CostModel(0, 0, 0, swap_long_rate=0.04)).run()
    assert fixed.trades[0]["swap"] > tr["swap"]


def test_rollover_days_counts_match_v04_semantics():
    a, b = parse_utc("2026-01-05 00:00"), parse_utc("2026-01-12 00:00")
    days = rollover_days(a, b, 2)
    assert [d.weekday() for d, _ in days] == [0, 1, 2, 3, 4] and sum(k for _, k in days) == 7


def test_multi_night_charge_across_data_gap_uses_each_nights_rate():
    from qax.backtest.series import PriceSeries
    t = RateTable("DFF", [("2026-01-01", 4.0), ("2026-01-05", 2.0)])
    cm = CostModel(0, 0, 0, swap_model="rate_plus_markup", swap_long_markup=0.0, rates=t)
    ps = PriceSeries("H4")
    for s in ("2026-01-05 10:00", "2026-01-05 14:00", "2026-01-08 14:00", "2026-01-08 18:00", "2026-01-09 10:00"):
        ps.append(parse_utc(s), 100, 100.5, 99.5, 100, 100, 100.5, 99.5, 100, 0)
    e = engine(ps, Script({0: Enter(1, 1.0, None, 2)}), costs=cm).run()
    tr = e.trades[0]
    u = tr["units"] * 100.0 / 360
    # Mon night (as-of Jan 1: 4 %), Tue night (as-of Jan 5: 2 %), Wed triple (2 %) in ONE charge at the Thu open
    assert tr["swap"] == pytest.approx(u * (0.04 + 0.02 + 3 * 0.02))
