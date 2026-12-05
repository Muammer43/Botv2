from qax.core.timeutil import parse_utc
from qax.data.calendar import classify_gap, full_closures, holiday_days, session_state, trading_day, _easter
from datetime import date

S = lambda s: session_state(parse_utc(s))


def test_easter_known_dates():
    assert _easter(2024) == date(2024, 3, 31)
    assert _easter(2025) == date(2025, 4, 20)
    assert _easter(2026) == date(2026, 4, 5)


def test_weekend_closed_and_sunday_open_dst_and_winter():
    assert S("2026-12-05 12:00") == "closed"          # Saturday
    assert S("2026-12-06 22:45") == "closed"          # Sunday 17:45 EST
    assert S("2026-12-06 23:00") == "open"            # Sunday 18:00 EST
    assert S("2026-07-05 21:45") == "closed"          # Sunday 17:45 EDT
    assert S("2026-07-05 22:00") == "open"            # Sunday 18:00 EDT


def test_friday_close_and_daily_break_follow_dst():
    assert S("2026-12-04 21:45") == "open" and S("2026-12-04 22:00") == "closed"  # EST
    assert S("2026-07-10 20:45") == "open" and S("2026-07-10 21:00") == "closed"  # EDT
    assert S("2026-12-02 22:00") == "closed" and S("2026-12-02 23:00") == "open"  # break 17-18 EST
    assert S("2026-07-08 21:00") == "closed" and S("2026-07-08 22:00") == "open"  # break 17-18 EDT


def test_era1_no_daily_break_and_sunday_17():
    assert S("2011-06-08 21:15") == "open"             # 17:15 EDT, era 1: no break
    assert S("2011-06-05 21:00") == "open"             # Sunday 17:00 EDT open in era 1
    assert S("2012-06-06 21:15") == "closed"           # era 2 break


def test_full_closures_and_good_friday_thursday_evening():
    assert date(2026, 4, 3) in full_closures(2026)
    assert S("2026-04-03 14:00") == "closed"           # Good Friday
    assert S("2026-04-02 22:00") == "closed"           # Thursday 18:00 EDT session of Good Friday
    assert S("2026-04-02 20:45") != "closed"           # Thursday afternoon still trades
    assert S("2026-12-25 15:00") == "closed"


def test_holidays_are_not_closed_but_marked():
    assert date(2026, 11, 26) in holiday_days(2026)    # Thanksgiving
    assert S("2026-11-26 15:00") == "holiday"
    assert date(2023, 6, 19) in holiday_days(2023) and date(2021, 6, 18) not in holiday_days(2021)


def test_trading_day_of_sunday_evening_is_monday():
    assert trading_day(parse_utc("2026-12-06 23:00")) == date(2026, 12, 7)


def test_classify_gap():
    st = 900_000
    a = parse_utc("2026-12-04 21:45")
    b = parse_utc("2026-12-06 23:00")
    assert classify_gap(a, b, st) == ("expected", 0)
    assert classify_gap(a - st, a, st) == ("none", 0)
    x = parse_utc("2026-12-03 10:00")
    assert classify_gap(x, x + 3 * st, st) == ("unexpected", 2)
