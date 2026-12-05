"""EV Trading Labs archive reader (history source: bid + ask OHLC).

Accepts the downloaded ZIP (read in place, never extracted) or an already-extracted folder with
the same layout: manifest.json + <SYMBOL>/<TF>/<year>.json.gz. Each gzip holds a JSON list of
{ts (epoch s, UTC, bar open), o,h,l,c (bid), ao,ah,al,ac (ask), v}. Volume is ignored (unit undocumented).

Attribution required by the data licence: "EV Trading Labs" (see THIRD_PARTY_NOTICES.md).
"""

from __future__ import annotations

import gzip
import hashlib
import io
import json
import re
import zipfile
from pathlib import Path
from typing import Iterator

from ...core.errors import DataError
from ..bar import Bar

SOURCE = "evtradelabs"
TF_MAP = {"M15": "M15", "H1": "H1", "M5": "M5", "H4": "H4"}
MAX_MEMBER_BYTES = 50_000_000  # per compressed member
MAX_UNCOMPRESSED_BYTES = 400_000_000  # per decompressed year file
_MEMBER = re.compile(r"^([A-Z0-9]+)/([A-Z0-9]+)/(\d{4})\.json\.gz$")


def file_sha256(path: Path) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


class EVTradeLabsArchive:
    def __init__(self, path: str | Path):
        self.path = Path(path)
        if not self.path.exists():
            raise DataError(f"archive not found: {self.path}")
        self.is_zip = self.path.is_file()
        if self.is_zip:
            self._zip = zipfile.ZipFile(self.path)
            for info in self._zip.infolist():
                n = info.filename
                if n.startswith("/") or ".." in n.split("/") or "\\" in n:
                    raise DataError(f"unsafe member path in archive: {n!r}")
                if (info.external_attr >> 16) & 0o170000 == 0o120000:
                    raise DataError(f"symlink member in archive: {n!r}")
                if info.compress_size > MAX_MEMBER_BYTES:
                    raise DataError(f"member too large: {n!r}")
        self.manifest = json.loads(self._read("manifest.json"))
        self.license = self.manifest.get("license", "")
        if self.manifest.get("failed"):
            raise DataError(f"archive manifest reports failed files: {self.manifest['failed']}")

    def _read(self, name: str) -> bytes:
        if self.is_zip:
            return self._zip.read(name)
        p = (self.path / name).resolve()
        if self.path.resolve() not in p.parents:
            raise DataError(f"unsafe path {name!r}")
        return p.read_bytes()

    def members(self, symbol: str, tf: str) -> list[tuple[int, str]]:
        names = self._zip.namelist() if self.is_zip else [str(p.relative_to(self.path)).replace("\\", "/")
                                                           for p in self.path.rglob("*.json.gz")]
        out = []
        for n in names:
            m = _MEMBER.match(n)
            if m and m.group(1) == symbol and m.group(2) == tf:
                out.append((int(m.group(3)), n))
        listed = {f["key"] for f in self.manifest.get("files", [])}
        missing = [n for _, n in out if listed and n not in listed]
        if missing:
            raise DataError(f"files not listed in manifest: {missing[:3]}")
        return sorted(out)

    def fingerprint(self) -> str:
        return file_sha256(self.path) if self.is_zip else hashlib.sha256(self._read("manifest.json")).hexdigest()

    def bars(self, symbol: str = "XAUUSD", tf: str = "M15", end_ms: int | None = None) -> Iterator[Bar]:
        if tf not in TF_MAP:
            raise DataError(f"unsupported timeframe {tf}")
        for year, name in self.members(symbol, tf):
            raw = self._read(name)
            with gzip.GzipFile(fileobj=io.BytesIO(raw)) as g:
                data = g.read(MAX_UNCOMPRESSED_BYTES + 1)
            if len(data) > MAX_UNCOMPRESSED_BYTES:
                raise DataError(f"{name}: decompressed size exceeds limit")
            rows = json.loads(data)
            if not isinstance(rows, list):
                raise DataError(f"{name}: expected a JSON list")
            for r in rows:
                ts = int(r["ts"]) * 1000
                if end_ms is not None and ts >= end_ms:
                    return
                yield Bar(symbol=symbol, tf=tf, ts=ts, basis="bid_ask", source=SOURCE,
                          bo=r.get("o"), bh=r.get("h"), bl=r.get("l"), bc=r.get("c"),
                          ao=r.get("ao"), ah=r.get("ah"), al=r.get("al"), ac=r.get("ac"))
