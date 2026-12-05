"""Run a StrategyDNA in the common backtest/paper engine.

Rule expressions are evaluated column-wise once per price series (causal by construction and
tested by prefix invariance); the resulting signal columns are passed to the engine as features
and read through `Context.feature(name, lag>=0)`, exactly like any other strategy.
"""

from __future__ import annotations

from ..backtest.strategy import Enter, Exit, Strategy
from .dna import StrategyDNA
from .expr import Frame


def signal_columns(dna: StrategyDNA, frame: Frame) -> dict[str, list]:
    exprs = dna.validate()
    lb = dna.lookback()
    out = {}
    for f in StrategyDNA.RULE_FIELDS:
        if f in exprs:
            col = exprs[f].evaluate(frame)
            out["sig_" + f] = [bool(v) and i >= lb for i, v in enumerate(col)]
    return out


class DSLStrategy(Strategy):
    name = "dsl"

    def __init__(self, dna: StrategyDNA):
        self.dna = dna
        self.name = dna.strategy_id()
        dna.validate()

    def params(self):
        return {"strategy_id": self.dna.strategy_id(), "template": self.dna.template, **self.dna.parameters}

    def decide(self, ctx):
        d = self.dna
        f = ctx.feature
        pos = ctx.position
        if pos is not None:
            key = "sig_long_exit" if pos.direction > 0 else "sig_short_exit"
            if key in ctx._feat and f(key):
                return Exit("rule")
            return None
        if ctx.gap_before(0):
            return None
        if "sig_no_trade" in ctx._feat and f("sig_no_trade"):
            return None
        if "sig_regime" in ctx._feat and not f("sig_regime"):
            return None
        a = f("atr14")
        if a is None or a <= 0:
            return None
        lg = "sig_long_entry" in ctx._feat and f("sig_long_entry")
        sh = "sig_short_entry" in ctx._feat and f("sig_short_entry")
        if lg == sh:  # none, or contradictory -> no trade
            return None
        tgt = None if d.target_atr is None else d.target_atr * a
        return Enter(1 if lg else -1, d.stop_atr * a, tgt, d.max_bars)
