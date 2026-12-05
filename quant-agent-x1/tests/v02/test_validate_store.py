import dataclasses

from helpers import ba, mid, series
from qax.data.bar import FLAG_OUT_OF_SESSION, FLAG_OUTLIER, FLAG_WIDE_SPREAD, FLAG_ZERO_RANGE
from qax.data.store import MarketStore
from qax.data.validate import validate


def test_valid_bar_passes():
    assert validate(ba("2026-12-03 10:00"), True) == ([], [])


def test_rejections():
    b = ba("2026-12-03 10:00")
    assert validate(dataclasses.replace(b, ts=b.ts + 1), True)[0][0].startswith("misaligned_ts")
    assert validate(dataclasses.replace(b, bh=b.bo - 5), True)[0][0].startswith("ohlc_inconsistent")
    assert validate(dataclasses.replace(b, ac=b.bc - 0.01, ah=b.bh), True)[0]
    assert validate(dataclasses.replace(b, bc=float("nan")), True)[0][0].startswith("bad_price")
    assert validate(dataclasses.replace(b, mc=1.0), True)[0][0].startswith("unexpected_field")
    assert validate(mid("2026-12-05 12:00"), True)[0] == ["closed_market_indicative_quote"]


def test_flags():
    _, f = validate(ba("2026-12-05 12:00"), False)
    assert (FLAG_OUT_OF_SESSION, "bar outside the modelled session") in f
    _, f = validate(ba("2026-12-03 10:00", rng=0.0), True)
    assert any(bit == FLAG_ZERO_RANGE for bit, _ in f)
    _, f = validate(ba("2026-12-03 10:00", spread=10.0), True)
    assert any(bit == FLAG_WIDE_SPREAD for bit, _ in f)


def test_ingest_idempotent_and_conflicts(tmp_path):
    s = MarketStore(tmp_path / "m.db")
    bars = series("2026-12-03 00:00", 50)
    st = s.ingest(bars, "evtradelabs", {}, reject_closed_market=False)
    assert (st["inserted"], st["identical"], st["conflicts"]) == (50, 0, 0)
    st = s.ingest(series("2026-12-03 00:00", 50), "evtradelabs", {}, reject_closed_market=False)
    assert (st["inserted"], st["identical"]) == (0, 50)
    changed = series("2026-12-03 00:00", 3, mid=2001.0)
    st = s.ingest(changed, "other", {}, reject_closed_market=False)
    assert st["conflicts"] == 3 and st["inserted"] == 0
    assert s.last_bar("XAUUSD", "M15").bo == bars[-1].bo          # stored bar kept
    n = s.con.execute("SELECT COUNT(*) FROM bar_issues WHERE severity='conflict'").fetchone()[0]
    assert n == 3
    dup = [ba("2026-12-04 00:00"), ba("2026-12-04 00:00")]
    st = s.ingest(dup, "x", {}, reject_closed_market=False)
    assert st["inserted"] == 1 and st["conflicts"] == 1


def test_flag_issues_not_duplicated_on_reimport(tmp_path):
    s = MarketStore(tmp_path / "m.db")
    for _ in range(2):
        s.ingest([ba("2026-12-05 12:00")], "evtradelabs", {}, reject_closed_market=False)
    assert s.con.execute("SELECT COUNT(*) FROM bar_issues WHERE severity='flag'").fetchone()[0] == 1


def test_rejected_bars_not_stored_and_logged(tmp_path):
    s = MarketStore(tmp_path / "m.db")
    st = s.ingest([mid("2026-12-05 12:00"), mid("2026-12-03 12:00")], "twelvedata", {}, reject_closed_market=True)
    assert st["rejected"] == 1 and st["inserted"] == 1 and s.count("XAUUSD", "M15") == 1


def test_outlier_flagged_not_rejected(tmp_path):
    s = MarketStore(tmp_path / "m.db")
    import random
    rnd = random.Random(1)
    bars = []
    p = 2000.0
    from qax.core.timeutil import parse_utc
    t0 = parse_utc("2026-01-05 00:00")
    i = 0
    while len(bars) < 600:
        t = t0 + i * 900_000
        i += 1
        from qax.data.calendar import session_state
        if session_state(t) == "closed":
            continue
        p *= 1 + rnd.gauss(0, 0.0005)
        if len(bars) == 500:
            p *= 1.08  # 8 % jump in 15 minutes
        bars.append(ba(t, mid=p))
    st = s.ingest(bars, "evtradelabs", {}, reject_closed_market=False, outlier_z=20)
    assert st["inserted"] == 600
    flagged = [b.ts for b in s.bars("XAUUSD", "M15") if b.flags & FLAG_OUTLIER]
    assert bars[500].ts in flagged


def test_failed_ingest_rolls_back(tmp_path):
    s = MarketStore(tmp_path / "m.db")

    def gen():
        yield from series("2026-12-03 00:00", 10)
        raise RuntimeError("boom")
    import pytest
    with pytest.raises(RuntimeError):
        s.ingest(gen(), "x", {}, reject_closed_market=False, batch=1000)
    assert s.count("XAUUSD", "M15") == 0
    assert s.con.execute("SELECT status FROM ingest_runs").fetchone()[0] == "failed"
