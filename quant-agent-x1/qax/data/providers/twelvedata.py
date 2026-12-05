"""Twelve Data REST client (live/forward source, mid prices) - standard library only.

* The API key comes from the environment (TWELVEDATA_API_KEY / .env) and is sent only as a request
  parameter; it is never logged or stored (fetch logs drop it, log redaction masks it). If no key is
  configured the request is sent without one (useful behind a credential-injecting proxy).
* Client-side rate limiter (requests per minute), retry with exponential backoff on network errors,
  HTTP 429/5xx and API "status: error" code 429.
* Bars whose close time is in the future (still forming) are dropped here; bars in a closed market
  (weekend indicative quotes) are rejected later by validation (reject_closed_market=True).
* The transport is injectable so tests never touch the network.
"""

from __future__ import annotations

import json
import time
import urllib.error
import urllib.parse
import urllib.request
from collections import deque
from dataclasses import dataclass
from datetime import datetime
from typing import Callable, Iterator

from ...core.errors import ProviderError
from ...core.secrets import get_secret
from ...core.timeutil import UTC, iso, now_ms, tf_ms
from ..bar import Bar

SOURCE = "twelvedata"
BASE = "https://api.twelvedata.com"
INTERVAL = {"M5": "5min", "M15": "15min", "H1": "1h", "H4": "4h"}
USER_AGENT = "quant-agent-x1/0.2"


@dataclass
class Response:
    status: int
    body: bytes


Transport = Callable[[str, float], Response]


def urllib_transport(url: str, timeout: float) -> Response:
    req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    try:
        with urllib.request.urlopen(req, timeout=timeout) as r:
            return Response(r.status, r.read())
    except urllib.error.HTTPError as e:
        return Response(e.code, e.read() or b"")


class RateLimiter:
    def __init__(self, per_minute: int, clock: Callable[[], float] = time.monotonic,
                 sleep: Callable[[float], None] = time.sleep):
        self.per_minute = per_minute
        self.clock, self.sleep = clock, sleep
        self.calls: deque[float] = deque()

    def wait(self) -> None:
        while True:
            now = self.clock()
            while self.calls and now - self.calls[0] >= 60:
                self.calls.popleft()
            if len(self.calls) < self.per_minute:
                self.calls.append(now)
                return
            self.sleep(60 - (now - self.calls[0]) + 0.05)


def _parse_dt(s: str) -> int:
    fmt = "%Y-%m-%d %H:%M:%S" if len(s) > 10 else "%Y-%m-%d"
    return int(datetime.strptime(s, fmt).replace(tzinfo=UTC).timestamp() * 1000)


def _fmt(ms: int) -> str:
    return datetime.fromtimestamp(ms / 1000, tz=UTC).strftime("%Y-%m-%d %H:%M:%S")


class TwelveDataClient:
    def __init__(self, *, symbol: str = "XAU/USD", api_key: str | None = None, transport: Transport | None = None,
                 requests_per_minute: int = 8, max_retries: int = 4, timeout: float = 30.0, page_size: int = 5000,
                 sleep: Callable[[float], None] = time.sleep, clock: Callable[[], float] = time.monotonic,
                 fetch_logger: Callable[..., None] | None = None):
        self.symbol = symbol
        self._key = api_key if api_key is not None else get_secret("TWELVEDATA_API_KEY")
        self.transport = transport or urllib_transport
        self.limiter = RateLimiter(requests_per_minute, clock, sleep)
        self.max_retries, self.timeout, self.page_size = max_retries, timeout, page_size
        self.sleep = sleep
        self.fetch_logger = fetch_logger
        self.requests = 0

    @classmethod
    def from_config(cls, cfg, **kw) -> "TwelveDataClient":
        return cls(symbol=cfg["twelvedata.symbol"], requests_per_minute=int(cfg["twelvedata.requests_per_minute"]),
                   max_retries=int(cfg["twelvedata.max_retries"]), timeout=float(cfg["twelvedata.timeout_seconds"]),
                   page_size=int(cfg["twelvedata.page_size"]), **kw)

    def _log(self, endpoint, params, status, rows, error, t0):
        if self.fetch_logger:
            self.fetch_logger(SOURCE, endpoint, params, status, rows, error, int((time.monotonic() - t0) * 1000))

    def get(self, endpoint: str, params: dict) -> dict:
        query = dict(params)
        if self._key:
            query["apikey"] = self._key
        url = f"{BASE}/{endpoint}?{urllib.parse.urlencode(query)}"
        last_err = "unknown"
        for attempt in range(self.max_retries + 1):
            if attempt:
                self.sleep(min(2 ** attempt, 60))
            self.limiter.wait()
            self.requests += 1
            t0 = time.monotonic()
            try:
                resp = self.transport(url, self.timeout)
            except (urllib.error.URLError, TimeoutError, OSError) as e:
                last_err = f"network: {type(e).__name__}"
                self._log(endpoint, params, None, None, last_err, t0)
                continue
            if resp.status == 429 or resp.status >= 500:
                last_err = f"http {resp.status}"
                self._log(endpoint, params, resp.status, None, last_err, t0)
                continue
            try:
                data = json.loads(resp.body.decode("utf-8"))
            except (UnicodeDecodeError, json.JSONDecodeError):
                last_err = f"http {resp.status}: invalid JSON"
                self._log(endpoint, params, resp.status, None, last_err, t0)
                if resp.status >= 400:
                    break
                continue
            if not isinstance(data, dict):
                raise ProviderError("unexpected response shape")
            if data.get("status") == "error":
                code = data.get("code")
                msg = str(data.get("message", ""))[:200]
                last_err = f"api error {code}: {msg}"
                self._log(endpoint, params, resp.status, None, last_err, t0)
                if code == 429:
                    continue
                if code == 400 and "no data" in msg.lower():
                    return {"status": "ok", "values": []}
                raise ProviderError(last_err)
            if resp.status >= 400:
                last_err = f"http {resp.status}"
                self._log(endpoint, params, resp.status, None, last_err, t0)
                raise ProviderError(last_err)
            self._log(endpoint, params, resp.status, len(data.get("values", []) or []), None, t0)
            return data
        raise ProviderError(f"giving up after {self.max_retries + 1} attempts: {last_err}")

    def fetch_bars(self, tf: str, start_ms: int, end_ms: int, *, now: int | None = None,
                   symbol: str = "XAUUSD") -> Iterator[Bar]:
        """Final (closed) bars with start_ms <= open < end_ms, ascending. Pages backwards."""
        if tf not in INTERVAL:
            raise ProviderError(f"unsupported timeframe {tf}")
        now = now_ms() if now is None else now
        step = tf_ms(tf)
        collected: dict[int, Bar] = {}
        cursor_end = end_ms - 1
        while True:
            params = {"symbol": self.symbol, "interval": INTERVAL[tf], "timezone": "UTC", "order": "desc",
                      "outputsize": self.page_size, "start_date": _fmt(start_ms), "end_date": _fmt(cursor_end)}
            data = self.get("time_series", params)
            values = data.get("values") or []
            oldest = None
            new = 0
            for v in values:
                ts = _parse_dt(v["datetime"])
                oldest = ts if oldest is None else min(oldest, ts)
                if ts < start_ms or ts >= end_ms or ts in collected:
                    continue
                if ts + step > now:  # still forming
                    continue
                collected[ts] = Bar(symbol=symbol, tf=tf, ts=ts, basis="mid", source=SOURCE,
                                    mo=_num(v.get("open")), mh=_num(v.get("high")), ml=_num(v.get("low")),
                                    mc=_num(v.get("close")))
                new += 1
            if len(values) < self.page_size or oldest is None or oldest <= start_ms or new == 0:
                break
            cursor_end = oldest - 1
        for ts in sorted(collected):
            yield collected[ts]


def _num(x):
    try:
        return float(x)
    except (TypeError, ValueError):
        return None
