"""Logging with secret redaction: known secret values and `apikey=...`-style parameters are masked."""

from __future__ import annotations

import logging
import re
from logging.handlers import RotatingFileHandler
from pathlib import Path

from .secrets import secret_values

_PATTERNS = [
    re.compile(r"(?i)(apikey|api_key|token|secret|password|authorization)(\s*[=:]\s*|\"\s*:\s*\")([^&\s\"',]+)"),
    re.compile(r"(?i)(bearer\s+)([A-Za-z0-9._\-]{8,})"),
]


def redact(text: str) -> str:
    for v in secret_values():
        if len(v) >= 6:
            text = text.replace(v, "***")
    text = _PATTERNS[1].sub(lambda m: f"{m.group(1)}***", text)  # bearer first: "Authorization: Bearer x"
    text = _PATTERNS[0].sub(lambda m: f"{m.group(1)}{m.group(2)}***", text)
    return text


class RedactingFilter(logging.Filter):
    def filter(self, record: logging.LogRecord) -> bool:
        msg = record.getMessage()
        red = redact(msg)
        if red != msg:
            record.msg, record.args = red, ()
        return True


def setup_logging(log_dir: str | Path | None = None, level: str = "INFO") -> logging.Logger:
    root = logging.getLogger("qax")
    root.setLevel(level)
    if root.handlers:
        return root
    fmt = logging.Formatter("%(asctime)s %(levelname)s %(name)s: %(message)s")
    sh = logging.StreamHandler()
    sh.setFormatter(fmt)
    sh.addFilter(RedactingFilter())
    root.addHandler(sh)
    if log_dir:
        Path(log_dir).mkdir(parents=True, exist_ok=True)
        fh = RotatingFileHandler(Path(log_dir) / "qax.log", maxBytes=5_000_000, backupCount=3, encoding="utf-8")
        fh.setFormatter(fmt)
        fh.addFilter(RedactingFilter())
        root.addHandler(fh)
    return root
