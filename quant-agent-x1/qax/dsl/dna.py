"""Strategy DNA: the versioned, hashable description of a rule-based strategy.

Two hashes:
* `logic_hash` - sha256 of the canonical trading logic only (market, timeframe, parsed rule
  expressions in canonical form, stop/target/holding, DSL version). Two candidates with the same
  logic_hash trade identically, whatever their names or texts say -> duplicates are detected.
* `content_hash` - sha256 of the whole canonical document (logic + hypothesis, rationale, ...).
`strategy_id` = "S-" + logic_hash[:12].

Position sizing and risk limits are NOT part of a DNA: they come from config/risk and cannot be
changed by a strategy (or by an LLM proposing one).
"""

from __future__ import annotations

import hashlib
import json
from dataclasses import asdict, dataclass, field

from .expr import DSL_VERSION, DSLError, parse

TIMEFRAMES = ("M15", "H1", "H4")
MAX_TEXT = 1200
VALIDATION_STATUSES = ("candidate", "rejected_development", "development_screen_passed",
                       "validation_passed", "validation_failed", "retired")


@dataclass
class StrategyDNA:
    name: str
    family: str                       # research family letter A..L
    template: str                     # template id (one research idea; parameter variants share it)
    hypothesis: str
    rationale: str
    timeframe: str
    long_entry: str | None = None     # bool expressions (DSL)
    short_entry: str | None = None
    long_exit: str | None = None
    short_exit: str | None = None
    regime: str | None = None         # must be true to enter (both sides)
    no_trade: str | None = None       # blocks entries when true
    stop_atr: float = 2.0             # stop distance = stop_atr * ATR(14) at the decision bar
    target_atr: float | None = None   # None = no take-profit
    max_bars: int | None = None       # time exit
    parameters: dict = field(default_factory=dict)
    market: str = "XAUUSD"
    version: int = 1
    research_date: str = ""
    data_fingerprint: str = ""        # split lock id the candidate was researched on
    source_references: list = field(default_factory=list)
    validation_status: str = "candidate"
    provenance: dict = field(default_factory=dict)   # generator, seed, parent ...
    dsl_version: str = DSL_VERSION

    RULE_FIELDS = ("long_entry", "short_entry", "long_exit", "short_exit", "regime", "no_trade")

    # ---- validation -----------------------------------------------------------------------------
    def validate(self) -> dict:
        """Parse every rule (raises DSLError) and check fields. Returns {field: Expr}."""
        if self.timeframe not in TIMEFRAMES:
            raise DSLError(f"timeframe {self.timeframe!r} not allowed")
        if self.market != "XAUUSD":
            raise DSLError("only XAUUSD is supported")
        if not (isinstance(self.family, str) and len(self.family) == 1 and "A" <= self.family <= "L"):
            raise DSLError("family must be one letter A..L")
        for f in ("name", "template", "hypothesis", "rationale"):
            v = getattr(self, f)
            if not isinstance(v, str) or not v.strip() or len(v) > MAX_TEXT:
                raise DSLError(f"{f} must be non-empty text <= {MAX_TEXT} chars")
        if not self.long_entry and not self.short_entry:
            raise DSLError("a strategy needs a long or a short entry rule")
        if not (0.25 <= float(self.stop_atr) <= 10):
            raise DSLError("stop_atr must be in [0.25, 10] (every trade has a stop)")
        if self.target_atr is not None and not (0.25 <= float(self.target_atr) <= 30):
            raise DSLError("target_atr must be in [0.25, 30] or null")
        if self.max_bars is not None and not (1 <= int(self.max_bars) <= 2000):
            raise DSLError("max_bars must be in [1, 2000] or null")
        if self.validation_status not in VALIDATION_STATUSES:
            raise DSLError(f"unknown validation_status {self.validation_status!r}")
        for k, v in self.parameters.items():
            if not isinstance(k, str) or not isinstance(v, (int, float, bool, str)) or (isinstance(v, str) and len(v) > 40):
                raise DSLError("parameters must be a flat map of short scalars")
        return {f: parse(getattr(self, f)) for f in self.RULE_FIELDS if getattr(self, f)}

    # ---- canonical forms --------------------------------------------------------------------------
    def logic(self) -> dict:
        exprs = self.validate()
        return {"market": self.market, "timeframe": self.timeframe, "dsl_version": self.dsl_version,
                "rules": {f: exprs[f].source if f in exprs else None for f in self.RULE_FIELDS},
                "stop_atr": float(self.stop_atr),
                "target_atr": None if self.target_atr is None else float(self.target_atr),
                "max_bars": None if self.max_bars is None else int(self.max_bars)}

    def logic_hash(self) -> str:
        return hashlib.sha256(_canon(self.logic()).encode()).hexdigest()

    def strategy_id(self) -> str:
        return "S-" + self.logic_hash()[:12]

    def to_dict(self) -> dict:
        d = asdict(self)
        d["strategy_id"] = self.strategy_id()
        d["logic_hash"] = self.logic_hash()
        d["required_features"] = sorted(self.required_features())
        d["lookback"] = self.lookback()
        return d

    def content_hash(self) -> str:
        return hashlib.sha256(_canon(self.to_dict()).encode()).hexdigest()

    def to_json(self) -> str:
        return _canon(self.to_dict())

    @classmethod
    def from_dict(cls, d: dict) -> "StrategyDNA":
        allowed = set(cls.__dataclass_fields__)
        unknown = set(d) - allowed - {"strategy_id", "logic_hash", "required_features", "lookback"}
        if unknown:
            raise DSLError(f"unknown DNA fields: {sorted(unknown)}")
        dna = cls(**{k: v for k, v in d.items() if k in allowed})
        dna.validate()
        if "logic_hash" in d and d["logic_hash"] != dna.logic_hash():
            raise DSLError("logic_hash does not match the rules (tampered or different DSL version)")
        return dna

    @classmethod
    def from_json(cls, text: str) -> "StrategyDNA":
        if len(text) > 50_000:
            raise DSLError("DNA document too large")
        return cls.from_dict(json.loads(text))

    def required_features(self) -> set:
        out = {"atr"}
        for e in self.validate().values():
            out |= e.variables()
        return out

    def lookback(self) -> int:
        return max([14] + [e.lookback for e in self.validate().values()])


def _canon(obj) -> str:
    return json.dumps(obj, sort_keys=True, separators=(",", ":"), ensure_ascii=True, allow_nan=False)
