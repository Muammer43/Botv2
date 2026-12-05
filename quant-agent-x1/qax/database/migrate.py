"""Forward-only SQL migrations with checksums.

Migrations live in qax/database/migrations/<db_name>/NNNN_description.sql. Each is applied once in
a transaction and recorded in `schema_version` with its sha256; an applied migration whose file
later changes is reported as an error (history must not be rewritten).
"""

from __future__ import annotations

import hashlib
import sqlite3
import time
from pathlib import Path

MIGRATIONS = Path(__file__).resolve().parent / "migrations"


class MigrationError(RuntimeError):
    pass


def _files(db_name: str) -> list[tuple[int, Path]]:
    d = MIGRATIONS / db_name
    out = []
    for f in sorted(d.glob("*.sql")):
        num = int(f.name.split("_", 1)[0])
        out.append((num, f))
    nums = [n for n, _ in out]
    if nums != list(range(1, len(nums) + 1)):
        raise MigrationError(f"migration numbers for {db_name} must be 1..N without gaps: {nums}")
    return out


def migrate(con: sqlite3.Connection, db_name: str) -> list[int]:
    con.execute("CREATE TABLE IF NOT EXISTS schema_version (version INTEGER PRIMARY KEY, name TEXT NOT NULL, "
                "sha256 TEXT NOT NULL, applied_at INTEGER NOT NULL)")
    applied = {r[0]: r[1] for r in con.execute("SELECT version, sha256 FROM schema_version")}
    done = []
    for num, f in _files(db_name):
        sql = f.read_text(encoding="utf-8")
        digest = hashlib.sha256(sql.encode()).hexdigest()
        if num in applied:
            if applied[num] != digest:
                raise MigrationError(f"{f.name} changed after it was applied")
            continue
        try:
            con.execute("BEGIN")
            for stmt in [s for s in sql.split(";\n") if s.strip()]:
                con.execute(stmt)
            con.execute("INSERT INTO schema_version VALUES (?,?,?,?)", (num, f.name, digest, int(time.time() * 1000)))
            con.execute("COMMIT")
        except Exception:
            con.execute("ROLLBACK")
            raise
        done.append(num)
    return done


def current_version(con: sqlite3.Connection) -> int:
    try:
        return con.execute("SELECT COALESCE(MAX(version),0) FROM schema_version").fetchone()[0]
    except sqlite3.OperationalError:
        return 0
