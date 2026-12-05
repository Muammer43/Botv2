"""MarketStore: the only writer of market.db.

Ingestion is idempotent: re-importing identical bars changes nothing; a bar that already exists
with different prices is a *conflict* - the stored bar is kept and the conflict is recorded.
"""

from __future__ import annotations

import json
import math
import sqlite3
import statistics
import time
from collections import deque
from pathlib import Path
from typing import Iterable, Iterator

from ..database.connection import connect
from ..database.migrate import migrate
from .bar import FLAG_NAMES, FLAG_OUTLIER, Bar
from .validate import validate

COLS = ("symbol", "tf", "ts") + Bar.PRICE_FIELDS + ("basis", "source", "flags", "ingest_run")


def _ms() -> int:
    return int(time.time() * 1000)


class OutlierDetector:
    """Flags log-returns whose robust z-score (vs a trailing window) exceeds a threshold."""

    def __init__(self, threshold: float, window: int = 2000, refresh: int = 250):
        self.threshold = threshold
        self.window: deque[float] = deque(maxlen=window)
        self.refresh = refresh
        self._n = 0
        self._med = 0.0
        self._mad = 0.0
        self.prev_close: float | None = None

    def check(self, close: float) -> tuple[bool, float]:
        z = 0.0
        flagged = False
        if self.prev_close and self.prev_close > 0:
            r = math.log(close / self.prev_close)
            if len(self.window) >= 200:
                if self._n % self.refresh == 0 or not self._mad:
                    vals = list(self.window)
                    self._med = statistics.median(vals)
                    self._mad = statistics.median(abs(v - self._med) for v in vals) or 1e-12
                z = abs(r - self._med) / (1.4826 * self._mad)
                flagged = z > self.threshold
            self.window.append(r)
            self._n += 1
        self.prev_close = close
        return flagged, z


class MarketStore:
    def __init__(self, path: str | Path):
        self.path = Path(path)
        self.con = connect(self.path)
        migrate(self.con, "market")

    def close(self) -> None:
        self.con.close()

    # ---- ingest runs -----------------------------------------------------------------------
    def start_run(self, source: str, params: dict) -> int:
        cur = self.con.execute("INSERT INTO ingest_runs(source, started_at, params) VALUES (?,?,?)",
                               (source, _ms(), json.dumps(params, sort_keys=True)))
        self.con.commit()
        return int(cur.lastrowid)

    def finish_run(self, run: int, stats: dict, status: str = "ok", note: str | None = None) -> None:
        self.con.execute(
            "UPDATE ingest_runs SET finished_at=?, status=?, rows_seen=?, inserted=?, identical_duplicates=?, "
            "conflicts=?, rejected=?, flagged=?, note=? WHERE id=?",
            (_ms(), status, stats["seen"], stats["inserted"], stats["identical"], stats["conflicts"],
             stats["rejected"], stats["flagged"], note, run))
        self.con.commit()

    def _issue(self, run: int, bar: Bar, severity: str, kind: str, detail: str) -> None:
        self.con.execute("INSERT INTO bar_issues(ingest_run, symbol, tf, ts, source, severity, kind, detail) "
                         "VALUES (?,?,?,?,?,?,?,?)", (run, bar.symbol, bar.tf, bar.ts, bar.source, severity, kind, detail))

    # ---- ingestion ---------------------------------------------------------------------------
    def ingest(self, bars: Iterable[Bar], source: str, params: dict, *, reject_closed_market: bool,
               outlier_z: float = 20.0, batch: int = 5000) -> dict:
        run = self.start_run(source, params)
        stats = dict(seen=0, inserted=0, identical=0, conflicts=0, rejected=0, flagged=0, run=run)
        detectors: dict[tuple[str, str], OutlierDetector] = {}
        pending: list[Bar] = []
        try:
            for bar in bars:
                stats["seen"] += 1
                rej, flags = validate(bar, reject_closed_market)
                if rej:
                    stats["rejected"] += 1
                    self._issue(run, bar, "rejected", rej[0].split(":")[0], "; ".join(rej)[:500])
                    continue
                key = (bar.symbol, bar.tf)
                det = detectors.get(key)
                if det is None:
                    det = detectors[key] = OutlierDetector(outlier_z)
                    prev = self.last_bar(bar.symbol, bar.tf, before=bar.ts)
                    if prev is not None:
                        det.prev_close = prev.close_mid()
                is_out, z = det.check(bar.close_mid())
                if is_out:
                    flags.append((FLAG_OUTLIER, f"robust z={z:.1f}"))
                for bit, _ in flags:
                    bar.flags |= bit
                bar._flag_details = flags  # logged only if the bar is actually inserted
                pending.append(bar)
                if len(pending) >= batch:
                    self._write(pending, run, stats)
                    pending = []
            if pending:
                self._write(pending, run, stats)
            self.con.commit()
            self.finish_run(run, stats)
        except BaseException as e:
            self.con.rollback()
            self.finish_run(run, stats, status="failed", note=f"{type(e).__name__}: {e}"[:500])
            raise
        return stats

    def _write(self, bars: list[Bar], run: int, stats: dict) -> None:
        by_key: dict[tuple, list[Bar]] = {}
        for b in bars:
            by_key.setdefault((b.symbol, b.tf), []).append(b)
        for (sym, tf), group in by_key.items():
            lo, hi = min(b.ts for b in group), max(b.ts for b in group)
            existing = {r["ts"]: r for r in self.con.execute(
                "SELECT * FROM bars WHERE symbol=? AND tf=? AND ts BETWEEN ? AND ?", (sym, tf, lo, hi))}
            rows = []
            for b in group:
                ex = existing.get(b.ts)
                if ex is None:
                    rows.append((b.symbol, b.tf, b.ts) + b.prices() + (b.basis, b.source, b.flags, run))
                    details = getattr(b, "_flag_details", [])
                    for bit, detail in details:
                        self._issue(run, b, "flag", FLAG_NAMES[bit], detail)
                    if details:
                        stats["flagged"] += 1
                    existing[b.ts] = True  # duplicate inside the same batch -> treated below
                    continue
                if ex is True:
                    stats["conflicts"] += 1
                    self._issue(run, b, "conflict", "duplicate_in_input", "same timestamp twice in one import")
                    continue
                same = ex["basis"] == b.basis and all(
                    (ex[f] is None and getattr(b, f) is None) or
                    (ex[f] is not None and getattr(b, f) is not None and abs(ex[f] - getattr(b, f)) < 1e-9)
                    for f in Bar.PRICE_FIELDS)
                if same:
                    stats["identical"] += 1
                else:
                    stats["conflicts"] += 1
                    self._issue(run, b, "conflict", "differs_from_stored",
                                f"stored source={ex['source']} basis={ex['basis']}; kept stored bar")
            self.con.executemany(f"INSERT INTO bars({','.join(COLS)}) VALUES ({','.join('?' * len(COLS))})", rows)
            stats["inserted"] += len(rows)

    # ---- queries ------------------------------------------------------------------------------
    @staticmethod
    def _row_to_bar(r: sqlite3.Row) -> Bar:
        return Bar(symbol=r["symbol"], tf=r["tf"], ts=r["ts"], basis=r["basis"], source=r["source"],
                   flags=r["flags"], **{f: r[f] for f in Bar.PRICE_FIELDS})

    def last_bar(self, symbol: str, tf: str, before: int | None = None, source: str | None = None) -> Bar | None:
        q = "SELECT * FROM bars WHERE symbol=? AND tf=?"
        args: list = [symbol, tf]
        if before is not None:
            q += " AND ts < ?"
            args.append(before)
        if source is not None:
            q += " AND source = ?"
            args.append(source)
        r = self.con.execute(q + " ORDER BY ts DESC LIMIT 1", args).fetchone()
        return self._row_to_bar(r) if r else None

    def bars(self, symbol: str, tf: str, start: int | None = None, end: int | None = None) -> Iterator[Bar]:
        """Bars with start <= ts < end, ascending."""
        q, args = "SELECT * FROM bars WHERE symbol=? AND tf=?", [symbol, tf]
        if start is not None:
            q += " AND ts >= ?"
            args.append(start)
        if end is not None:
            q += " AND ts < ?"
            args.append(end)
        for r in self.con.execute(q + " ORDER BY ts", args):
            yield self._row_to_bar(r)

    def count(self, symbol: str, tf: str, source: str | None = None) -> int:
        if source:
            return self.con.execute("SELECT COUNT(*) FROM bars WHERE symbol=? AND tf=? AND source=?", (symbol, tf, source)).fetchone()[0]
        return self.con.execute("SELECT COUNT(*) FROM bars WHERE symbol=? AND tf=?", (symbol, tf)).fetchone()[0]

    def log_fetch(self, provider: str, endpoint: str, params: dict, http_status: int | None, rows: int | None,
                  error: str | None, duration_ms: int) -> None:
        safe = {k: v for k, v in params.items() if k.lower() not in ("apikey", "api_key", "token")}
        self.con.execute("INSERT INTO provider_fetch_log(provider, endpoint, params, http_status, rows, error, at, duration_ms) "
                         "VALUES (?,?,?,?,?,?,?,?)", (provider, endpoint, json.dumps(safe, sort_keys=True), http_status, rows,
                                                      error, _ms(), duration_ms))
        self.con.commit()

    def event(self, component: str, level: str, message: str) -> None:
        self.con.execute("INSERT INTO system_events(at, component, level, message) VALUES (?,?,?,?)",
                         (_ms(), component, level, message))
        self.con.commit()
