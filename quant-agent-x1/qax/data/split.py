"""Chronological data split with a locked, isolated final test segment.

Agreed boundaries (UTC, bar-open time, start inclusive / end exclusive):
    development  2010-01-01 -> 2020-02-13
    validation   2020-02-13 -> 2023-07-10
    final_test   2023-07-10 -> 2026-12-02   (locked: single audited entry point)
    forward      2026-12-02 ->               (Twelve Data live era, paper trading only)

`config/data_split.lock.json` freezes the boundaries plus a fingerprint of the stored history
(row count + sha256 over ts/close per segment). The lock is write-once: re-locking with different
boundaries or different data is refused unless the old lock is removed by the user deliberately.
`DataView(phase)` only returns bars before that phase's end; asking for later data raises
LockedDataError. Final-test access must go through `open_final_test(reason)` and is logged.
"""

from __future__ import annotations

import hashlib
import json
import time
from pathlib import Path

from ..core.errors import LockedDataError
from ..core.timeutil import iso, parse_utc

PHASES = ("development", "validation", "final_test", "forward")
DEFAULT_BOUNDS = {
    "development": ("2010-01-01", "2020-02-13"),
    "validation": ("2020-02-13", "2023-07-10"),
    "final_test": ("2023-07-10", "2026-12-02"),
}


def segment_fingerprint(con, symbol: str, tf: str, start: int, end: int) -> dict:
    h = hashlib.sha256()
    n = 0
    first = last = None
    for ts, bc, ac, mc in con.execute(
            "SELECT ts, bc, ac, mc FROM bars WHERE symbol=? AND tf=? AND ts>=? AND ts<? ORDER BY ts",
            (symbol, tf, start, end)):
        h.update(f"{ts}:{bc}:{ac}:{mc};".encode())
        n += 1
        first = ts if first is None else first
        last = ts
    return {"rows": n, "first": iso(first), "last": iso(last), "sha256": h.hexdigest()}


def compute_lock(con, symbol: str = "XAUUSD", tf: str = "M15", bounds: dict | None = None) -> dict:
    bounds = bounds or DEFAULT_BOUNDS
    segs = {}
    total = 0
    for name in ("development", "validation", "final_test"):
        s, e = (parse_utc(x) for x in bounds[name])
        fp = segment_fingerprint(con, symbol, tf, s, e)
        segs[name] = {"start": bounds[name][0], "end": bounds[name][1], **fp}
        total += fp["rows"]
    for name in segs:
        segs[name]["share_pct"] = round(100 * segs[name]["rows"] / total, 2) if total else 0
    segs["forward"] = {"start": bounds["final_test"][1], "end": None}
    lock = {"version": 1, "symbol": symbol, "tf": tf, "segments": segs,
            "note": "Boundaries are bar-open times in UTC; start inclusive, end exclusive."}
    lock["lock_id"] = hashlib.sha256(json.dumps(lock, sort_keys=True).encode()).hexdigest()[:16]
    return lock


def write_lock(path: Path, lock: dict) -> str:
    """Write-once. Returns 'created' or 'unchanged'; raises if a different lock exists."""
    if path.exists():
        old = json.loads(path.read_text())
        if old.get("lock_id") == lock["lock_id"]:
            return "unchanged"
        raise LockedDataError(f"{path} already holds a different split lock ({old.get('lock_id')}); "
                              "remove it deliberately if the split must change")
    stored = dict(lock, created_at=iso(int(time.time() * 1000)))
    path.write_text(json.dumps(stored, indent=2, sort_keys=True) + "\n")
    return "created"


def verify_lock(con, path: Path) -> dict:
    lock = json.loads(path.read_text())
    bounds = {k: (v["start"], v["end"]) for k, v in lock["segments"].items() if k != "forward"}
    fresh = compute_lock(con, lock["symbol"], lock["tf"], bounds)
    diffs = [k for k in bounds if fresh["segments"][k]["sha256"] != lock["segments"][k]["sha256"]]
    return {"ok": not diffs and fresh["lock_id"] == lock["lock_id"], "changed_segments": diffs,
            "lock_id": lock["lock_id"]}


class DataView:
    """Read access to bars limited to what a research phase may see."""

    def __init__(self, store, lock: dict, phase: str, *, audit=None):
        if phase not in PHASES:
            raise ValueError(f"unknown phase {phase}")
        if phase == "final_test" and not getattr(self, "_final_ok", False):
            raise LockedDataError("final_test data is locked: use open_final_test(store, lock, reason)")
        self.store, self.lock, self.phase = store, lock, phase
        seg = lock["segments"]
        self.end = None if phase == "forward" else parse_utc(seg[phase]["end"])
        self.start = parse_utc(seg["development"]["start"])
        self.audit = audit

    def bars(self, start: int | None = None, end: int | None = None, tf: str | None = None):
        tf = tf or self.lock["tf"]
        if self.end is not None and (end is None or end > self.end):
            if end is not None:
                raise LockedDataError(f"phase {self.phase} may not read data at/after {iso(self.end)}")
            end = self.end
        return self.store.bars(self.lock["symbol"], tf, start if start is not None else self.start, end)


def open_final_test(store, lock: dict, reason: str) -> DataView:
    if not reason or len(reason.strip()) < 10:
        raise LockedDataError("a written reason (>= 10 chars) is required to open the final test")
    store.event("split", "warning", f"FINAL TEST OPENED lock={lock['lock_id']} reason={reason.strip()[:300]}")
    view = DataView.__new__(DataView)
    view._final_ok = True
    DataView.__init__(view, store, lock, "final_test")
    return view
