"""Consistent online backups with the SQLite backup API, verified, plus verified restore."""

from __future__ import annotations

import hashlib
import json
import shutil
import sqlite3
import time
from pathlib import Path

from .connection import connect


def _sha256(p: Path) -> str:
    h = hashlib.sha256()
    with open(p, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def _counts(con: sqlite3.Connection) -> dict[str, int]:
    tables = [r[0] for r in con.execute("SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%'")]
    return {t: con.execute(f'SELECT COUNT(*) FROM "{t}"').fetchone()[0] for t in sorted(tables)}


def backup(db_paths: list[Path], dest_root: Path) -> Path:
    stamp = time.strftime("%Y%m%dT%H%M%SZ", time.gmtime())
    dest = Path(dest_root) / stamp
    dest.mkdir(parents=True, exist_ok=False)
    manifest = {"created_utc": stamp, "files": {}}
    for src in db_paths:
        src = Path(src)
        if not src.exists():
            continue
        target = dest / src.name
        s = connect(src)
        d = sqlite3.connect(target)
        try:
            s.backup(d)
        finally:
            d.close()
        d = sqlite3.connect(target)
        try:
            ok = d.execute("PRAGMA integrity_check").fetchone()[0]
            if ok != "ok":
                raise RuntimeError(f"backup of {src.name} failed integrity_check: {ok}")
            counts_dst = _counts(d)
        finally:
            d.close()
        counts_src = _counts(s)
        s.close()
        if counts_src != counts_dst:
            raise RuntimeError(f"row counts differ after backup of {src.name}")
        manifest["files"][src.name] = {"sha256": _sha256(target), "rows": counts_dst}
    (dest / "manifest.json").write_text(json.dumps(manifest, indent=1))
    return dest


def restore(backup_dir: Path, target_dir: Path) -> dict:
    """Verify every file against the manifest, then copy into target_dir (existing DBs are moved aside)."""
    backup_dir, target_dir = Path(backup_dir), Path(target_dir)
    manifest = json.loads((backup_dir / "manifest.json").read_text())
    for name, meta in manifest["files"].items():
        if _sha256(backup_dir / name) != meta["sha256"]:
            raise RuntimeError(f"{name}: checksum mismatch, refusing to restore")
    target_dir.mkdir(parents=True, exist_ok=True)
    report = {}
    for name, meta in manifest["files"].items():
        tgt = target_dir / name
        if tgt.exists():
            aside = tgt.with_suffix(tgt.suffix + f".pre-restore-{int(time.time())}")
            tgt.rename(aside)
            for ext in ("-wal", "-shm"):
                w = Path(str(tgt) + ext)
                if w.exists():
                    w.rename(Path(str(aside) + ext))
        shutil.copy2(backup_dir / name, tgt)
        con = sqlite3.connect(tgt)
        try:
            if con.execute("PRAGMA integrity_check").fetchone()[0] != "ok" or _counts(con) != meta["rows"]:
                raise RuntimeError(f"{name}: restored copy failed verification")
        finally:
            con.close()
        report[name] = meta["rows"]
    return report
