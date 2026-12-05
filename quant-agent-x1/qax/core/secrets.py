"""Minimal .env loader. Values are never logged; real environment variables take precedence."""

from __future__ import annotations

import os
import stat
from pathlib import Path

_loaded: dict[str, str] = {}


def load_env_file(path: str | Path) -> dict[str, str]:
    p = Path(path)
    if not p.exists():
        return {}
    out: dict[str, str] = {}
    for raw in p.read_text(encoding="utf-8").splitlines():
        line = raw.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        k, v = line.split("=", 1)
        k, v = k.strip(), v.strip().strip('"').strip("'")
        if k:
            out[k] = v
    _loaded.update(out)
    return out


def env_file_permissions_ok(path: str | Path) -> bool:
    """True when the file is not readable by group/others (POSIX). Always True if absent."""
    p = Path(path)
    if not p.exists() or os.name != "posix":
        return True
    return not (p.stat().st_mode & (stat.S_IRWXG | stat.S_IRWXO))


def get_secret(name: str) -> str | None:
    v = os.environ.get(name)
    if v:
        return v
    v = _loaded.get(name)
    return v or None


def secret_values() -> list[str]:
    """All loaded secret values (for log redaction)."""
    vals = [v for k, v in _loaded.items() if v and any(t in k for t in ("KEY", "TOKEN", "SECRET", "PASSWORD"))]
    vals += [v for k, v in os.environ.items() if v and len(v) >= 8 and any(t in k for t in ("API_KEY", "TOKEN", "SECRET", "PASSWORD"))]
    return sorted(set(vals), key=len, reverse=True)
