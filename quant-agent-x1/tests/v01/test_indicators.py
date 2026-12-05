"""V0.1: reference indicators - TA-Lib parity, streaming == batch, causality (prefix invariance)."""

from __future__ import annotations

import math
import random

import pytest

from qax_proto import indicators as ind


def _series(n: int = 3000, seed: int = 11):
    rng = random.Random(seed)
    close, high, low = [], [], []
    px = 1800.0
    for _ in range(n):
        px *= math.exp(rng.gauss(0.0, 0.002))
        h = px * (1 + abs(rng.gauss(0, 0.001)))
        lo = px * (1 - abs(rng.gauss(0, 0.001)))
        close.append(px)
        high.append(h)
        low.append(lo)
    return high, low, close


def _eq(a, b, tol=1e-9):
    assert len(a) == len(b)
    for i, (x, y) in enumerate(zip(a, b)):
        if x is None or y is None or (isinstance(y, float) and math.isnan(y)):
            assert (x is None) and (y is None or math.isnan(y)), f"warm-up mismatch at {i}: {x} vs {y}"
            continue
        assert abs(x - y) <= tol * max(1.0, abs(y)), f"value mismatch at {i}: {x} vs {y}"


@pytest.mark.parametrize("n", [1, 2, 14, 50, 200])
def test_streaming_equals_batch(n):
    high, low, close = _series()
    s, e, r, a = ind.SMA(n), ind.EMA(n), ind.RSI(n), ind.ATR(n)
    _eq([s.update(x) for x in close], ind.sma(close, n), 0)
    _eq([e.update(x) for x in close], ind.ema(close, n), 0)
    _eq([r.update(x) for x in close], ind.rsi(close, n), 0)
    _eq([a.update(h, l, c) for h, l, c in zip(high, low, close)], ind.atr(high, low, close, n), 0)


@pytest.mark.parametrize("cut", [300, 1000, 2500])
def test_prefix_invariance(cut):
    """Changing bars after `cut` must not change any value before `cut` (no look-ahead)."""
    high, low, close = _series()
    h2 = high[:cut] + [x * 1.3 for x in high[cut:]]
    l2 = low[:cut] + [x * 1.3 for x in low[cut:]]
    c2 = close[:cut] + [x * 1.3 for x in close[cut:]]
    for f in (lambda h, l, c: ind.sma(c, 20), lambda h, l, c: ind.ema(c, 20),
              lambda h, l, c: ind.rsi(c, 14), lambda h, l, c: ind.atr(h, l, c, 14)):
        assert f(high, low, close)[:cut] == f(h2, l2, c2)[:cut]


def test_invalid_bar_is_rejected_not_repaired():
    with pytest.raises(ValueError):
        ind.ATR(14).update(1.0, 2.0, 1.5)  # high < low
