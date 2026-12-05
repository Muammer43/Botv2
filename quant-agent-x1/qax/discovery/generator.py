"""Offline candidate generator: research-family templates x small explicit parameter grids.

Deterministic for a given seed: the order of parameter variants inside a template is a hash
shuffle of (seed, template, params); at most `per_template` variants are produced per template.
Numbers only are substituted into rule templates, then the DSL validates the result.
"""

from __future__ import annotations

import hashlib
import itertools
import json
from datetime import datetime, timezone

from ..dsl.dna import StrategyDNA
from .families import DISABLED, FAMILIES, TEMPLATES, Template

RESERVED = ("tf", "stop", "target", "hold")


def _fmt(v):
    if isinstance(v, bool) or not isinstance(v, (int, float)):
        raise ValueError(f"template parameter must be a number: {v!r}")
    return repr(v)


def variants(t: Template, seed: int) -> list[dict]:
    keys = sorted(t.grid)
    combos = [dict(zip(keys, vals)) for vals in itertools.product(*(t.grid[k] for k in keys))]
    key = lambda p: hashlib.sha256(f"{seed}:{t.id}:{json.dumps(p, sort_keys=True)}".encode()).hexdigest()  # noqa: E731
    return sorted(combos, key=key)


def build(t: Template, p: dict, *, lock_id: str = "", seed: int = 0) -> StrategyDNA:
    sub = {k: _fmt(v) for k, v in p.items() if k not in ("tf", "target") and v is not None}
    text = {k: (str(v) if v is not None else "yok") for k, v in p.items()}
    fill = lambda s: None if s is None else s.format(**sub)  # noqa: E731
    name = f"{t.id} " + " ".join(f"{k}={p[k]}" for k in sorted(p))
    return StrategyDNA(
        name=name, family=t.family, template=t.id,
        hypothesis=t.hypothesis.format(**text), rationale=t.rationale.format(**text),
        timeframe=p["tf"], long_entry=fill(t.long_entry), short_entry=fill(t.short_entry),
        long_exit=fill(t.long_exit), short_exit=fill(t.short_exit), regime=fill(t.regime),
        stop_atr=float(p["stop"]), target_atr=None if p.get("target") is None else float(p["target"]),
        max_bars=None if p.get("hold") is None else int(p["hold"]),
        parameters={k: v for k, v in p.items() if v is not None},
        research_date=datetime.now(timezone.utc).date().isoformat(), data_fingerprint=lock_id,
        source_references=list(t.refs) + ([f"geliştirme verisi gözlemi: {t.source}"] if t.dev_observed else []),
        provenance={"generator": "offline_templates", "seed": seed, "template": t.id,
                    "behaviour": t.behaviour.format(**text), "dev_observed": t.dev_observed})


def generate(seed: int = 0, per_template: int = 12, families: str | None = None, lock_id: str = ""):
    """Yield (template, params, dna) in a deterministic order (round-robin over templates so a
    budget cut does not starve later families)."""
    lists = []
    for t in TEMPLATES:
        if t.family in DISABLED or (families and t.family not in families):
            continue
        lists.append([(t, p) for p in variants(t, seed)[:per_template]])
    for row in itertools.zip_longest(*lists):
        for item in row:
            if item is not None:
                t, p = item
                yield t, p, build(t, p, lock_id=lock_id, seed=seed)


def family_table() -> list[dict]:
    out = []
    for f, name in FAMILIES.items():
        ts = [t for t in TEMPLATES if t.family == f]
        out.append({"family": f, "name": name, "enabled": f not in DISABLED, "templates": [t.id for t in ts],
                    "grid_size": sum(len(list(itertools.product(*t.grid.values()))) for t in ts),
                    "disabled_reason": DISABLED.get(f)})
    return out
