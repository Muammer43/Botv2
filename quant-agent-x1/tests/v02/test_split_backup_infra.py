import json
import logging

import pytest

from helpers import ba, series
from qax.core.errors import ConfigError, LockedDataError
from qax.core.timeutil import parse_utc
from qax.data import split
from qax.data.store import MarketStore

BOUNDS = {"development": ("2026-01-05", "2026-01-06"), "validation": ("2026-01-06", "2026-01-07"),
          "final_test": ("2026-01-07", "2026-01-08")}


@pytest.fixture
def store(tmp_path):
    s = MarketStore(tmp_path / "market.db")
    s.ingest(series("2026-01-05 00:00", 96 * 3 + 20), "evtradelabs", {}, reject_closed_market=False)
    return s


def test_split_lock_write_once_and_verify(store, tmp_path):
    lock = split.compute_lock(store.con, bounds=BOUNDS)
    assert lock["segments"]["development"]["rows"] == 96
    p = tmp_path / "lock.json"
    assert split.write_lock(p, lock) == "created"
    assert split.write_lock(p, split.compute_lock(store.con, bounds=BOUNDS)) == "unchanged"
    assert split.verify_lock(store.con, p)["ok"]
    other = dict(BOUNDS, development=("2026-01-05", "2026-01-05 12:00"))
    with pytest.raises(LockedDataError):
        split.write_lock(p, split.compute_lock(store.con, bounds=other))
    store.con.execute("UPDATE bars SET bc = bc + 0.01 WHERE ts = ?", (parse_utc("2026-01-07 05:00"),))
    v = split.verify_lock(store.con, p)
    assert not v["ok"] and v["changed_segments"] == ["final_test"]


def test_dataview_limits(store):
    lock = split.compute_lock(store.con, bounds=BOUNDS)
    dev = split.DataView(store, lock, "development")
    got = list(dev.bars())
    assert len(got) == 96 and got[-1].ts < parse_utc("2026-01-06")
    with pytest.raises(LockedDataError):
        list(dev.bars(end=parse_utc("2026-01-07")))
    val = split.DataView(store, lock, "validation")
    assert max(b.ts for b in val.bars()) < parse_utc("2026-01-07")
    with pytest.raises(LockedDataError):
        split.DataView(store, lock, "final_test")


def test_final_test_requires_reason_and_is_logged(store):
    lock = split.compute_lock(store.con, bounds=BOUNDS)
    with pytest.raises(LockedDataError):
        split.open_final_test(store, lock, "x")
    v = split.open_final_test(store, lock, "final evaluation of strategy S1 v3")
    assert len(list(v.bars())) == 96 * 3
    msg = store.con.execute("SELECT message FROM system_events").fetchone()[0]
    assert "FINAL TEST OPENED" in msg


def test_backup_and_restore_roundtrip(store, tmp_path):
    from qax.database.backup import backup, restore
    store.con.execute("PRAGMA wal_checkpoint(TRUNCATE)")
    d = backup([tmp_path / "market.db"], tmp_path / "bk")
    man = json.loads((d / "manifest.json").read_text())
    assert man["files"]["market.db"]["rows"]["bars"] == 96 * 3 + 20
    store.con.execute("DELETE FROM bars")
    store.con.commit()
    store.close()
    rep = restore(d, tmp_path)
    assert MarketStore(tmp_path / "market.db").count("XAUUSD", "M15") == 96 * 3 + 20
    (d / "market.db").write_bytes(b"corrupt")
    with pytest.raises(RuntimeError, match="checksum"):
        restore(d, tmp_path)


def test_migrations_idempotent_and_checksum_guard(tmp_path, monkeypatch):
    from qax.database import migrate as mg
    from qax.database.connection import connect
    (tmp_path / "x").mkdir()
    f = tmp_path / "x" / "0001_a.sql"
    f.write_text("CREATE TABLE a (x INTEGER);\nCREATE TABLE b (y INTEGER)")
    monkeypatch.setattr(mg, "MIGRATIONS", tmp_path)
    con = connect(tmp_path / "t.db")
    assert mg.migrate(con, "x") == [1]
    assert mg.migrate(con, "x") == []
    assert mg.current_version(con) == 1
    f.write_text("CREATE TABLE a (x INTEGER, z INTEGER)")
    with pytest.raises(mg.MigrationError, match="changed"):
        mg.migrate(con, "x")
    (tmp_path / "x" / "0003_c.sql").write_text("SELECT 1")
    f.write_text("CREATE TABLE a (x INTEGER);\nCREATE TABLE b (y INTEGER)")
    with pytest.raises(mg.MigrationError, match="gaps"):
        mg.migrate(con, "x")


def test_redaction(monkeypatch):
    from qax.core import secrets
    from qax.core.logging import redact
    monkeypatch.setenv("TWELVEDATA_API_KEY", "abcd1234efgh5678")
    assert "abcd1234" not in redact("GET /x?symbol=XAU&apikey=abcd1234efgh5678&a=1")
    assert "zzzzzzzz" not in redact("Authorization: Bearer zzzzzzzzzzzz")
    assert "secretvalue" not in redact('{"token": "secretvalue"}')
    assert "abcd1234efgh5678" not in redact("free text abcd1234efgh5678 here")


def test_redacting_filter_on_logger(monkeypatch, caplog):
    from qax.core.logging import RedactingFilter
    monkeypatch.setenv("TWELVEDATA_API_KEY", "qqqq1111wwww2222")
    lg = logging.getLogger("qax.test")
    lg.addFilter(RedactingFilter())
    with caplog.at_level(logging.INFO, logger="qax.test"):
        lg.info("url %s", "https://x/?apikey=qqqq1111wwww2222")
    assert "qqqq1111" not in caplog.text


def test_env_file_and_permissions(tmp_path, monkeypatch):
    from qax.core import secrets
    p = tmp_path / ".env"
    p.write_text("# c\nMY_TOKEN='v123456789'\nEMPTY=\n")
    p.chmod(0o644)
    assert secrets.load_env_file(p)["MY_TOKEN"] == "v123456789"
    assert not secrets.env_file_permissions_ok(p)
    p.chmod(0o600)
    assert secrets.env_file_permissions_ok(p)
    monkeypatch.setenv("MY_TOKEN", "fromenv")
    assert secrets.get_secret("MY_TOKEN") == "fromenv"


def test_config_defaults_and_validation(tmp_path):
    from qax.core.config import load_config
    cfg = load_config()
    assert cfg["account.initial_capital_usd"] == 10000.0 and cfg["risk.risk_per_trade"] == 0.005
    assert cfg["account.mode"] == "paper"
    bad = tmp_path / "bad.toml"
    bad.write_text("[account]\nmode = 'live'\n")
    with pytest.raises(ConfigError):
        load_config(bad)
    bad.write_text("[risk]\nrisk_per_trade = 0.05\n")
    with pytest.raises(ConfigError):
        load_config(bad)


def test_sync_integration(tmp_path):
    from qax.core.config import load_config
    from qax.data.sync import sync_live
    from test_providers import FakeTransport, client, ok, vals
    cfg = load_config()
    s = MarketStore(tmp_path / "m.db")
    now = parse_utc("2026-12-05 12:00")        # Saturday
    # 2026-12-04 Fri 21:00 .. Sat 00:45: the last 4 open bars, then closed-market indicative quotes
    tr = FakeTransport([ok(vals("2026-12-04 21:00", 16))])
    s.ingest([ba("2026-12-04 20:45", source="evtradelabs")], "evtradelabs", {}, reject_closed_market=False)
    r = sync_live(s, client(tr), cfg, now=now)
    assert r["inserted"] == 4 and r["rejected"] == 12
    assert r["market_open"] is False and r["stale"] is False
    tr2 = FakeTransport([ok([])])
    r2 = sync_live(s, client(tr2), cfg, now=now)
    assert r2["inserted"] == 0 and r2["fetched"] == 0
    r3 = sync_live(s, client(FakeTransport([ok([])])), cfg, now=parse_utc("2026-12-07 12:00"))  # Monday, no data
    assert r3["stale"] is True
