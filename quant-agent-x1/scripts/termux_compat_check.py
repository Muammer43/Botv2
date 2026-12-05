#!/usr/bin/env python3
"""QUANT AGENT X1 - V0.1 platform / Termux compatibility probe.

Standard library only. Installs nothing, runs no package scripts. It only *imports* optional
packages that are already installed and reports what works on this device.

    python3 scripts/termux_compat_check.py                 # print report
    python3 scripts/termux_compat_check.py --json out.json # also save JSON

Run it on the Android phone inside Termux and send back the JSON: V0.1 could only run it on an
x86_64 Linux build container, so every Android result in TERMUX_COMPATIBILITY.md is "unverified"
until this file has been run on the real device.
"""

from __future__ import annotations

import argparse
import importlib
import json
import os
import platform
import shutil
import sqlite3
import sys
import tempfile
import time
from datetime import datetime, timezone

OPTIONAL = [
    # (import name, role, required-for-core?)
    ("numpy", "vector math / fast indicators", False),
    ("talib", "TA-Lib C indicators (optional accelerator)", False),
    ("pandas", "research tables (optional)", False),
    ("scipy", "statistics (optional)", False),
    ("numba", "JIT accelerator (optional)", False),
    ("polars", "dataframes (NOT planned for Termux)", False),
    ("pyarrow", "parquet IO (optional)", False),
    ("pydantic", "validation / FastAPI dependency", False),
    ("pydantic_core", "Rust extension used by pydantic v2", False),
    ("fastapi", "web backend candidate A", False),
    ("starlette", "web backend candidate B (pure Python)", False),
    ("uvicorn", "ASGI server", False),
    ("httpx", "HTTP client / test client", False),
    ("psutil", "RAM/CPU monitoring", False),
    ("yaml", "YAML config (optional)", False),
    ("tzdata", "IANA time zone data package", False),
    ("pytest", "test runner", False),
]


def probe_import(name: str) -> dict:
    t0 = time.perf_counter()
    try:
        mod = importlib.import_module(name)
        ver = getattr(mod, "__version__", None) or getattr(mod, "VERSION", None)
        return {"ok": True, "version": str(ver) if ver else "?", "import_ms": round((time.perf_counter() - t0) * 1e3, 1)}
    except Exception as e:  # noqa: BLE001 - we want every failure mode reported
        return {"ok": False, "error": f"{type(e).__name__}: {str(e)[:160]}"}


def probe_sqlite() -> dict:
    d = tempfile.mkdtemp(prefix="qax_probe_")
    path = os.path.join(d, "probe.db")
    out: dict = {"sqlite_version": sqlite3.sqlite_version}
    try:
        con = sqlite3.connect(path)
        out["wal"] = con.execute("PRAGMA journal_mode=WAL").fetchone()[0]
        con.execute("CREATE TABLE t(ts INTEGER PRIMARY KEY, v REAL)")
        t0 = time.perf_counter()
        con.executemany("INSERT INTO t VALUES(?,?)", ((i, i * 0.5) for i in range(100_000)))
        con.commit()
        out["insert_100k_ms"] = round((time.perf_counter() - t0) * 1e3, 1)
        t0 = time.perf_counter()
        con.execute("SELECT SUM(v) FROM t WHERE ts > 50000").fetchone()
        out["range_query_ms"] = round((time.perf_counter() - t0) * 1e3, 2)
        out["integrity"] = con.execute("PRAGMA integrity_check").fetchone()[0]
        out["json1"] = con.execute("SELECT json_extract('{\"a\":1}', '$.a')").fetchone()[0] == 1
        con.close()
    except Exception as e:  # noqa: BLE001
        out["error"] = f"{type(e).__name__}: {e}"
    finally:
        shutil.rmtree(d, ignore_errors=True)
    return out


def probe_zones() -> dict:
    out = {}
    try:
        from zoneinfo import ZoneInfo

        for z in ("Europe/Istanbul", "Europe/London", "America/New_York"):
            try:
                off = datetime(2024, 7, 1, 12, tzinfo=ZoneInfo(z)).utcoffset()
                out[z] = str(off)
            except Exception as e:  # noqa: BLE001
                out[z] = f"FAIL {type(e).__name__}: {e}"
    except Exception as e:  # noqa: BLE001
        out["zoneinfo"] = f"FAIL {e}"
    return out


def probe_resources() -> dict:
    out: dict = {"cpu_count": os.cpu_count()}
    try:
        with open("/proc/meminfo") as f:
            for line in f:
                k, v = line.split(":", 1)
                if k in ("MemTotal", "MemAvailable"):
                    out[k] = v.strip()
    except OSError as e:
        out["meminfo"] = f"unreadable: {e}"
    try:
        du = shutil.disk_usage(os.path.expanduser("~"))
        out["home_free_gb"] = round(du.free / 1e9, 2)
    except OSError as e:
        out["disk"] = f"unreadable: {e}"
    return out


def bench_pure_python() -> dict:
    """Same workload on every device: 200k-bar EMA in pure Python."""
    n, k = 200_000, 2.0 / 21.0
    xs = [1800.0 + (i % 97) * 0.1 for i in range(n)]
    t0 = time.perf_counter()
    e = xs[0]
    for x in xs:
        e += (x - e) * k
    return {"ema_200k_pure_python_ms": round((time.perf_counter() - t0) * 1e3, 1)}


def bench_numpy() -> dict:
    try:
        import numpy as np
    except Exception:  # noqa: BLE001
        return {"skipped": "numpy not installed"}
    x = np.cumsum(np.random.default_rng(1).normal(0, 1, 200_000)) + 1800
    t0 = time.perf_counter()
    c = np.cumsum(x)
    sma = (c[50:] - c[:-50]) / 50
    out = {"sma_200k_numpy_ms": round((time.perf_counter() - t0) * 1e3, 2), "check": float(sma[-1]) > 0}
    try:
        import talib

        t0 = time.perf_counter()
        talib.RSI(x, 14)
        talib.ATR(x + 1, x - 1, x, 14)
        out["talib_rsi_atr_200k_ms"] = round((time.perf_counter() - t0) * 1e3, 2)
    except Exception as e:  # noqa: BLE001
        out["talib"] = f"unavailable: {type(e).__name__}"
    return out


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--json", help="write the report to this JSON file")
    args = ap.parse_args()

    is_termux = "com.termux" in os.environ.get("PREFIX", "") or os.path.isdir("/data/data/com.termux")
    report = {
        "probe_version": "0.1.0",
        "utc": datetime.now(timezone.utc).isoformat(timespec="seconds"),
        "is_termux": is_termux,
        "sys_platform": sys.platform,
        "machine": platform.machine(),
        "python": sys.version.split()[0],
        "implementation": platform.python_implementation(),
        "termux_tools": {t: bool(shutil.which(t)) for t in ("termux-wake-lock", "termux-wake-unlock", "sv", "pkg", "clang", "rustc")},
        "resources": probe_resources(),
        "sqlite": probe_sqlite(),
        "zones": probe_zones(),
        "imports": {name: {**probe_import(name), "role": role} for name, role, _ in OPTIONAL},
        "bench": {**bench_pure_python(), **bench_numpy()},
    }
    try:
        from pip._internal.utils.compatibility_tags import get_supported  # type: ignore

        report["pip_top_tags"] = [str(t) for t in get_supported()[:3]]
    except Exception as e:  # noqa: BLE001
        report["pip_top_tags"] = f"unavailable: {type(e).__name__}"

    print(json.dumps(report, indent=2, ensure_ascii=False))
    if args.json:
        with open(args.json, "w", encoding="utf-8") as f:
            json.dump(report, f, indent=2, ensure_ascii=False)
    return 0


if __name__ == "__main__":
    sys.exit(main())
