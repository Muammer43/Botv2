"""Configuration: config/default.toml overlaid by config/local.toml (and an explicit file)."""

from __future__ import annotations

import copy
import tomllib
from pathlib import Path
from typing import Any

from .errors import ConfigError

ROOT = Path(__file__).resolve().parents[2]
DEFAULT = ROOT / "config" / "default.toml"
LOCAL = ROOT / "config" / "local.toml"


def _merge(a: dict, b: dict) -> dict:
    out = copy.deepcopy(a)
    for k, v in b.items():
        if isinstance(v, dict) and isinstance(out.get(k), dict):
            out[k] = _merge(out[k], v)
        else:
            out[k] = v
    return out


def _check(cfg: dict) -> None:
    r = cfg["risk"]
    for k in ("risk_per_trade", "max_open_risk", "daily_loss_limit", "weekly_loss_limit", "hard_drawdown_stop"):
        if not 0 < float(r[k]) < 1:
            raise ConfigError(f"risk.{k} must be a fraction in (0, 1), got {r[k]}")
    if r["risk_per_trade"] > r["max_open_risk"]:
        raise ConfigError("risk.risk_per_trade cannot exceed risk.max_open_risk")
    if not 0 < float(r["max_effective_leverage"]) <= 30:
        raise ConfigError("risk.max_effective_leverage out of range")
    if float(cfg["account"]["initial_capital_usd"]) <= 0:
        raise ConfigError("account.initial_capital_usd must be positive")
    if cfg["account"].get("mode") != "paper":
        raise ConfigError("only account.mode = 'paper' is supported")


class Config:
    def __init__(self, data: dict[str, Any], root: Path = ROOT):
        _check(data)
        self.data = data
        self.root = root

    def get(self, dotted: str, default: Any = None) -> Any:
        cur: Any = self.data
        for part in dotted.split("."):
            if not isinstance(cur, dict) or part not in cur:
                return default
            cur = cur[part]
        return cur

    def __getitem__(self, dotted: str) -> Any:
        v = self.get(dotted, KeyError)
        if v is KeyError:
            raise ConfigError(f"missing config key {dotted!r}")
        return v

    @property
    def data_dir(self) -> Path:
        p = Path(self["project.data_dir"])
        return p if p.is_absolute() else self.root / p

    def db_path(self, name: str) -> Path:
        return self.data_dir / f"{name}.db"


def load_config(extra: str | Path | None = None, root: Path = ROOT) -> Config:
    with open(DEFAULT, "rb") as f:
        data = tomllib.load(f)
    for p in (LOCAL, Path(extra) if extra else None):
        if p and p.exists():
            with open(p, "rb") as f:
                data = _merge(data, tomllib.load(f))
    return Config(data, root)
