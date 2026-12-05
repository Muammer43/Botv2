import gzip
import json
import logging
import zipfile

import pytest

from qax.core.errors import DataError, ProviderError
from qax.core.timeutil import parse_utc
from qax.data.providers.evtradelabs import EVTradeLabsArchive
from qax.data.providers.twelvedata import Response, TwelveDataClient


def _row(ts, p=2000.0):
    return {"ts": ts, "o": p, "h": p + 1, "l": p - 1, "c": p + 0.5, "ao": p + .3, "ah": p + 1.3, "al": p - .7, "ac": p + .8, "v": 1}


def make_zip(path, extra=None, manifest_extra=None):
    t = parse_utc("2026-12-03 00:00") // 1000
    rows = [_row(t + i * 900) for i in range(8)]
    files = {"XAUUSD/M15/2026.json.gz": gzip.compress(json.dumps(rows).encode())}
    man = {"license": "Free use with attribution to EV Trading Labs", "failed": [],
           "files": [{"key": k} for k in files]}
    man.update(manifest_extra or {})
    with zipfile.ZipFile(path, "w") as z:
        z.writestr("manifest.json", json.dumps(man))
        for k, v in files.items():
            z.writestr(k, v)
        for k, v in (extra or {}).items():
            z.writestr(k, v)
    return rows


def test_ev_archive_reads_bid_ask(tmp_path):
    rows = make_zip(tmp_path / "a.zip")
    arc = EVTradeLabsArchive(tmp_path / "a.zip")
    bars = list(arc.bars())
    assert len(bars) == 8 and bars[0].basis == "bid_ask" and bars[0].bo == rows[0]["o"] and bars[0].ac == rows[0]["ac"]
    assert bars[0].ts == rows[0]["ts"] * 1000
    assert "EV Trading Labs" in arc.license
    assert len(list(arc.bars(end_ms=bars[3].ts))) == 3


def test_ev_archive_rejects_traversal(tmp_path):
    make_zip(tmp_path / "a.zip", extra={"../evil.txt": b"x"})
    with pytest.raises(DataError, match="unsafe"):
        EVTradeLabsArchive(tmp_path / "a.zip")


def test_ev_archive_rejects_failed_manifest(tmp_path):
    make_zip(tmp_path / "a.zip", manifest_extra={"failed": ["XAUUSD/M15/2011.json.gz"]})
    with pytest.raises(DataError, match="failed"):
        EVTradeLabsArchive(tmp_path / "a.zip")


def test_ev_archive_folder_mode(tmp_path):
    make_zip(tmp_path / "a.zip")
    zipfile.ZipFile(tmp_path / "a.zip").extractall(tmp_path / "x")
    assert len(list(EVTradeLabsArchive(tmp_path / "x").bars())) == 8


# ---- Twelve Data -------------------------------------------------------------------------------
class FakeTransport:
    def __init__(self, responses):
        self.responses = list(responses)
        self.urls = []

    def __call__(self, url, timeout):
        self.urls.append(url)
        r = self.responses.pop(0)
        if isinstance(r, Exception):
            raise r
        return r


def ok(values):
    return Response(200, json.dumps({"status": "ok", "values": values}).encode())


def vals(start, n, price=2000.0):
    t = parse_utc(start)
    out = []
    for i in range(n):
        from datetime import datetime, timezone
        d = datetime.fromtimestamp((t + i * 900_000) / 1000, tz=timezone.utc).strftime("%Y-%m-%d %H:%M:%S")
        out.append({"datetime": d, "open": str(price), "high": str(price + 1), "low": str(price - 1), "close": str(price + .2)})
    return list(reversed(out))  # API returns newest first


def client(tr, **kw):
    return TwelveDataClient(api_key="SECRETKEY123456", transport=tr, sleep=lambda s: None, **kw)


def test_td_drops_forming_bar_and_parses():
    tr = FakeTransport([ok(vals("2026-12-03 10:00", 4))])
    now = parse_utc("2026-12-03 10:50")  # 10:45 bar still forming
    bars = list(client(tr).fetch_bars("M15", parse_utc("2026-12-03 10:00"), parse_utc("2026-12-03 11:00"), now=now))
    assert [b.ts for b in bars] == [parse_utc("2026-12-03 10:00") + i * 900_000 for i in range(3)]
    assert bars[0].basis == "mid" and bars[0].mc == 2000.2


def test_td_paging_backwards():
    tr = FakeTransport([ok(vals("2026-12-03 10:00", 3)), ok(vals("2026-12-03 09:15", 3)), ok([])])
    bars = list(client(tr, page_size=3).fetch_bars("M15", parse_utc("2026-12-03 09:15"), parse_utc("2026-12-03 10:45"),
                                                     now=parse_utc("2026-12-04")))
    assert len(bars) == 6 and len(tr.urls) == 2
    assert "end_date=2026-12-03+09%3A59%3A59" in tr.urls[1]


def test_td_retry_on_429_and_network_error():
    err = Response(200, json.dumps({"status": "error", "code": 429, "message": "limit"}).encode())
    tr = FakeTransport([OSError("net"), Response(503, b""), err, ok(vals("2026-12-03 10:00", 1))])
    bars = list(client(tr, max_retries=4).fetch_bars("M15", parse_utc("2026-12-03 10:00"), parse_utc("2026-12-03 10:15"),
                                                      now=parse_utc("2026-12-04")))
    assert len(bars) == 1 and len(tr.urls) == 4


def test_td_gives_up_and_raises():
    tr = FakeTransport([Response(500, b"")] * 3)
    with pytest.raises(ProviderError, match="giving up"):
        client(tr, max_retries=2).get("time_series", {})


def test_td_api_error_raises_without_key():
    tr = FakeTransport([Response(401, json.dumps({"status": "error", "code": 401, "message": "bad key"}).encode())])
    with pytest.raises(ProviderError) as e:
        client(tr).get("time_series", {})
    assert "SECRETKEY" not in str(e.value)


def test_td_fetch_log_never_contains_key(caplog):
    logged = []
    tr = FakeTransport([ok(vals("2026-12-03 10:00", 1))])
    c = client(tr, fetch_logger=lambda *a: logged.append(a))
    list(c.fetch_bars("M15", parse_utc("2026-12-03 10:00"), parse_utc("2026-12-03 10:15"), now=parse_utc("2026-12-04")))
    assert "apikey=SECRETKEY123456" in tr.urls[0]          # sent to the API
    assert logged and "SECRETKEY" not in json.dumps(logged, default=str)


def test_rate_limiter_waits():
    from qax.data.providers.twelvedata import RateLimiter
    t = [0.0]
    slept = []

    def sleep(s):
        slept.append(s)
        t[0] += s
    rl = RateLimiter(2, clock=lambda: t[0], sleep=sleep)
    for _ in range(3):
        rl.wait()
    assert slept and slept[0] >= 59.9


def test_csv_provider(tmp_path):
    from qax.data.providers.csv_provider import read_csv
    p = tmp_path / "x.csv"
    p.write_text("time,open,high,low,close\n2026-12-03 10:00,1,2,0.5,1.5\n1796292900,1,2,0.5,1.5\n")
    bars = list(read_csv(p, symbol="XAUUSD", tf="M15"))
    assert bars[0].ts == parse_utc("2026-12-03 10:00") and bars[1].ts == 1796292900000 and bars[0].basis == "mid"
    p.write_text("when,price\n")
    with pytest.raises(DataError):
        list(read_csv(p, symbol="XAUUSD", tf="M15"))
