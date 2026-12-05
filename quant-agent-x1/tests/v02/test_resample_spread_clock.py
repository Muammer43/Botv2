import random

from helpers import ba, mid, series
from qax.core.timeutil import parse_utc
from qax.data import spread_model
from qax.data.clock import is_final, last_final_bar_open
from qax.data.resample import resample


def rand_series(n=400, seed=3):
    rnd = random.Random(seed)
    out, p = [], 2000.0
    t = parse_utc("2026-03-02 00:00")
    for i in range(n):
        p += rnd.gauss(0, 1)
        if rnd.random() < 0.1:   # random holes
            continue
        out.append(ba(t + i * 900_000, mid=p, rng=abs(rnd.gauss(0, 2)) + 0.1))
    return out


def test_h1_aggregation_values():
    b = series("2026-12-03 10:00", 4)
    b[1].bh += 5; b[1].ah += 5
    h = list(resample(b, "H1"))
    assert len(h) == 1 and h[0].ts == parse_utc("2026-12-03 10:00") and h[0].n == 4
    assert h[0].bo == b[0].bo and h[0].bc == b[3].bc and h[0].bh == max(x.bh for x in b)
    assert h[0].available_at == parse_utc("2026-12-03 11:00")


def test_incomplete_last_bucket_not_emitted():
    b = series("2026-12-03 10:00", 6)          # 10:00..11:15
    assert [x.ts for x in resample(b, "H1")] == [parse_utc("2026-12-03 10:00")]
    assert len(list(resample(b, "H1", asof=parse_utc("2026-12-03 12:00")))) == 2


def test_h4_anchor_utc_midnight():
    b = series("2026-12-03 01:00", 16)
    h = list(resample(b, "H4", asof=parse_utc("2026-12-03 08:00")))
    assert [x.ts for x in h] == [parse_utc("2026-12-03 00:00"), parse_utc("2026-12-03 04:00")]
    assert h[0].n == 12


def test_prefix_invariance_no_lookahead():
    full = rand_series()
    ref = {x.ts: x for x in resample(full, "H1")}
    for cut in range(1, len(full), 7):
        for x in resample(full[:cut], "H1"):
            assert x == ref[x.ts]
            assert x.available_at <= full[cut - 1].ts + 900_000


def test_mixed_basis_bucket_falls_back_to_mid():
    b = [ba("2026-12-03 10:00"), mid("2026-12-03 10:15")]
    h = list(resample(b, "H1", asof=parse_utc("2026-12-03 11:00")))
    assert h[0].basis == "mid" and h[0].bo is None


def test_clock_finality():
    t = parse_utc("2026-12-03 10:00")
    assert not is_final(t, "M15", now=t + 15 * 60_000, grace_s=60)
    assert is_final(t, "M15", now=t + 16 * 60_000, grace_s=60)
    assert last_final_bar_open("M15", now=parse_utc("2026-12-03 10:15") + 59_000, grace_s=60) == parse_utc("2026-12-03 09:45")
    assert last_final_bar_open("M15", now=parse_utc("2026-12-03 10:16"), grace_s=60) == parse_utc("2026-12-03 10:00")


def test_spread_model_fit_apply_evaluate():
    rnd = random.Random(0)
    bars = []
    t = parse_utc("2026-01-05 00:00")
    for i in range(24 * 4 * 30):
        ts = t + i * 900_000
        h = (ts // 3_600_000) % 24
        bars.append(ba(ts, spread=(1.0 if h == 21 else 0.3) + rnd.random() * 0.1))
    m = spread_model.fit(bars)
    assert m["hours"][21]["q_normal"] > 0.9 and 0.3 <= m["hours"][10]["q_normal"] <= 0.4
    assert m["hours"][10]["q_conservative"] >= m["hours"][10]["q_normal"]
    x = spread_model.apply(m, mid("2026-12-03 10:00"))
    assert x.basis == "bid_ask" and abs((x.ac - x.bc) - m["hours"][10]["q_conservative"]) < 1e-9
    assert abs((x.ac + x.bc) / 2 - 2000.1) < 1e-9
    ev = spread_model.evaluate(m, bars)
    assert ev["exceed_conservative_pct"] <= 11 and ev["exceed_normal_pct"] <= 51


def test_spread_model_roundtrip_db(tmp_path):
    from qax.data.store import MarketStore
    s = MarketStore(tmp_path / "m.db")
    m = spread_model.fit(series("2026-01-05 00:00", 24 * 4 * 15))
    spread_model.save(s.con, m, "XAUUSD")
    back = spread_model.load_latest(s.con, "XAUUSD")
    assert back["model_id"] == m["model_id"] and back["hours"][3]["q_normal"] == m["hours"][3]["q_normal"]
