import random

from qax.backtest.costs import CostModel
from qax.backtest.engine import Engine, RiskLimits
from qax.backtest.features import standard
from qax.backtest.series import PriceSeries
from qax.backtest.strategy import Enter, Strategy
from qax.core.timeutil import parse_utc
from qax.data.calendar import session_state

ZERO = CostModel(0, 0, 0, 0, 0)


def series(rows, start="2026-01-05 01:00", spread=0.2, tf="M15", gaps=()):
    """rows: list of mid (o, h, l, c). Consecutive open-session bars; `gaps`: indices with brk=1."""
    ps = PriceSeries(tf)
    t = parse_utc(start)
    step = {"M15": 900_000, "H1": 3_600_000, "H4": 14_400_000}[tf]
    h = spread / 2
    for k, (o, hi, lo, c) in enumerate(rows):
        while session_state(t) == "closed":
            t += step
        ps.append(t, o - h, hi - h, lo - h, c - h, o + h, hi + h, lo + h, c + h, 1 if k in gaps else 0)
        t += step
    return ps


def random_walk(n, seed=1, start="2026-01-05 01:00", tf="M15", p0=200000):
    """Integer-cent random walk (platform independent: only integer RNG)."""
    rnd = random.Random(seed)
    rows, p = [], p0
    for _ in range(n):
        o = p
        c = o + rnd.randrange(-150, 151)
        hi = max(o, c) + rnd.randrange(0, 80)
        lo = min(o, c) - rnd.randrange(0, 80)
        rows.append((o / 100, hi / 100, lo / 100, c / 100))
        p = c
    return series(rows, start=start, tf=tf, spread=0.3)


class Script(Strategy):
    """Enter given intents at given bar indices (test helper)."""
    name = "script"

    def __init__(self, plan, benchmark=False):
        self.plan = plan
        self.benchmark = benchmark

    def decide(self, ctx):
        return self.plan.get(ctx.i)


def engine(ps, strat, costs=ZERO, capital=10000.0, risk=None, feats=None, **kw):
    return Engine(ps, feats if feats is not None else standard(ps), strat, capital=capital, costs=costs,
                  risk=risk or RiskLimits(), **kw)
