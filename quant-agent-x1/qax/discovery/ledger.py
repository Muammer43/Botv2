"""Persistent research memory in research.db: hypotheses, strategies (DNA), the append-only
trial ledger, trial results and the failed-idea archive.

The ledger is the multiple-testing record: every backtest of a new candidate on any data phase is
registered BEFORE it runs and can never be updated or deleted (SQL triggers). Independent ideas
are counted per template (parameter variants of one template are one idea).
"""

from __future__ import annotations

import json
import time
from pathlib import Path

from ..database.connection import connect
from ..database.migrate import migrate


def _ms() -> int:
    return int(time.time() * 1000)


def _j(o) -> str:
    return json.dumps(o, sort_keys=True, default=str, allow_nan=False)


def _clean(o):
    """JSON cannot hold inf/nan: map them to None (documented in the report)."""
    if isinstance(o, float) and (o != o or o in (float("inf"), float("-inf"))):
        return None
    if isinstance(o, dict):
        return {k: _clean(v) for k, v in o.items()}
    if isinstance(o, (list, tuple)):
        return [_clean(v) for v in o]
    return o


class Ledger:
    def __init__(self, path: str | Path):
        self.con = connect(Path(path))
        migrate(self.con, "research")

    def close(self):
        self.con.close()

    # ---- runs ------------------------------------------------------------------------------------
    def start_run(self, version, mode, seed, budget: dict, phase, lock_id) -> int:
        with self.con:
            cur = self.con.execute("INSERT INTO discovery_runs (started_at, version, mode, seed, budget, phase, lock_id) "
                                   "VALUES (?,?,?,?,?,?,?)", (_ms(), version, mode, seed, _j(budget), phase, lock_id))
        return cur.lastrowid

    def finish_run(self, run_id, status, summary: dict):
        with self.con:
            self.con.execute("UPDATE discovery_runs SET finished_at=?, status=?, summary=? WHERE id=?",
                             (_ms(), status, _j(_clean(summary)), run_id))

    # ---- hypotheses / strategies -----------------------------------------------------------------
    def ensure_hypothesis(self, t) -> None:
        with self.con:
            self.con.execute("INSERT OR IGNORE INTO hypotheses VALUES (?,?,?,?,?,?,?)",
                             (t.id, t.family, t.title, t.hypothesis, t.rationale, t.source, _ms()))

    def known_logic(self, logic_hash: str) -> str | None:
        r = self.con.execute("SELECT strategy_id FROM strategies WHERE logic_hash=?", (logic_hash,)).fetchone()
        return r[0] if r else None

    def add_strategy(self, dna, run_id) -> str:
        sid = dna.strategy_id()
        with self.con:
            self.con.execute("INSERT INTO strategies (strategy_id, logic_hash, content_hash, template, family, dna, "
                             "validation_status, created_at, first_run) VALUES (?,?,?,?,?,?,?,?,?)",
                             (sid, dna.logic_hash(), dna.content_hash(), dna.template, dna.family, dna.to_json(),
                              dna.validation_status, _ms(), run_id))
        return sid

    def set_status(self, strategy_id: str, status: str) -> None:
        with self.con:
            self.con.execute("UPDATE strategies SET validation_status=? WHERE strategy_id=?", (status, strategy_id))

    # ---- trials ------------------------------------------------------------------------------------
    def register_trial(self, run_id, strategy_id, template, family, phase, lock_id, note=None) -> int:
        with self.con:
            cur = self.con.execute("INSERT INTO trial_ledger (run_id, strategy_id, template, family, phase, lock_id, "
                                   "registered_at, note) VALUES (?,?,?,?,?,?,?,?)",
                                   (run_id, strategy_id, template, family, phase, lock_id, _ms(), note))
        return cur.lastrowid

    def record_result(self, trial_id, status, metrics: dict | None, screen: dict | None, passed: bool):
        with self.con:
            self.con.execute("INSERT INTO trial_results VALUES (?,?,?,?,?,?)",
                             (trial_id, _ms(), status, _j(_clean(metrics)) if metrics else None,
                              _j(_clean(screen)) if screen else None, int(passed)))

    def fail(self, run_id, template, stage, reason, detail=None, strategy_id=None):
        with self.con:
            self.con.execute("INSERT INTO failed_ideas (run_id, strategy_id, template, stage, reason, detail, created_at) "
                             "VALUES (?,?,?,?,?,?,?)", (run_id, strategy_id, template, stage, reason[:500],
                                                         None if detail is None else str(detail)[:2000], _ms()))

    def failed_before(self, template: str) -> list[dict]:
        rows = self.con.execute("SELECT stage, reason, COUNT(*) FROM failed_ideas WHERE template=? GROUP BY stage, reason",
                                (template,)).fetchall()
        return [{"stage": s, "reason": r, "n": n} for s, r, n in rows]

    # ---- counts (for multiple-testing corrections, V0.6 DSR) -----------------------------------------
    def counts(self) -> dict:
        q = lambda sql: self.con.execute(sql).fetchone()[0]  # noqa: E731
        return {"trials_total": q("SELECT COUNT(*) FROM trial_ledger"),
                "trials_development": q("SELECT COUNT(*) FROM trial_ledger WHERE phase='development'"),
                "independent_ideas": q("SELECT COUNT(DISTINCT template) FROM trial_ledger"),
                "strategies": q("SELECT COUNT(*) FROM strategies"),
                "failed_ideas": q("SELECT COUNT(*) FROM failed_ideas"),
                "discovery_runs": q("SELECT COUNT(*) FROM discovery_runs")}
