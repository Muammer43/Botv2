"""V0.1: platform capabilities the architecture depends on (SQLite WAL, time zones, web stack)."""

from __future__ import annotations

import sqlite3
import threading
from datetime import datetime, timezone

import pytest


def test_sqlite_wal_concurrent_reader_writer(tmp_path):
    db = tmp_path / "t.db"
    w = sqlite3.connect(db, timeout=10)
    assert w.execute("PRAGMA journal_mode=WAL").fetchone()[0].lower() == "wal"
    w.execute("PRAGMA synchronous=NORMAL")
    w.execute("CREATE TABLE bars(ts INTEGER PRIMARY KEY, c REAL NOT NULL)")
    w.commit()
    errors = []

    def reader():
        r = sqlite3.connect(db, timeout=10)
        try:
            for _ in range(200):
                r.execute("SELECT COUNT(*) FROM bars").fetchone()
        except Exception as e:  # pragma: no cover - reported via list
            errors.append(e)
        finally:
            r.close()

    t = threading.Thread(target=reader)
    t.start()
    for i in range(2000):
        w.execute("INSERT INTO bars VALUES(?,?)", (i, 1.0 + i))
        if i % 100 == 0:
            w.commit()
    w.commit()
    t.join()
    assert not errors
    assert w.execute("SELECT COUNT(*) FROM bars").fetchone()[0] == 2000
    assert w.execute("PRAGMA integrity_check").fetchone()[0] == "ok"
    w.close()


def test_timezones_and_dst():
    """Session logic needs real IANA zones; Android/Termux may lack them unless tzdata is installed."""
    from zoneinfo import ZoneInfo

    ist, ldn, ny = ZoneInfo("Europe/Istanbul"), ZoneInfo("Europe/London"), ZoneInfo("America/New_York")
    # London 08:00 local = 07:00 UTC in summer (BST), 08:00 UTC in winter
    assert datetime(2024, 7, 1, 8, tzinfo=ldn).astimezone(timezone.utc).hour == 7
    assert datetime(2024, 1, 15, 8, tzinfo=ldn).astimezone(timezone.utc).hour == 8
    # New York DST started 2024-03-10: 18:00 ET = 22:00 UTC after, 23:00 UTC before
    assert datetime(2024, 3, 11, 18, tzinfo=ny).astimezone(timezone.utc).hour == 22
    assert datetime(2024, 3, 8, 18, tzinfo=ny).astimezone(timezone.utc).hour == 23
    # Istanbul is fixed UTC+3 since 2016
    assert datetime(2024, 1, 1, 12, tzinfo=timezone.utc).astimezone(ist).hour == 15


def test_starlette_health_endpoint():
    starlette = pytest.importorskip("starlette")
    pytest.importorskip("httpx")
    from starlette.applications import Starlette
    from starlette.responses import JSONResponse
    from starlette.routing import Route
    from starlette.testclient import TestClient

    async def health(request):
        return JSONResponse({"status": "ok"})

    app = Starlette(routes=[Route("/api/health", health)])
    with TestClient(app) as c:
        r = c.get("/api/health")
        assert r.status_code == 200 and r.json() == {"status": "ok"}
    assert starlette.__version__
