"""V0.1: swing pivots are only usable after their right-hand confirmation bars have closed."""

from __future__ import annotations

import random

from qax_proto.pivots import confirmed_pivots, known_levels_at


def test_pivot_is_confirmed_right_bars_later():
    high = [1, 2, 3, 10, 3, 2, 1, 1]
    low = [0.5] * 8
    pv = [p for p in confirmed_pivots(high, low, left=2, right=2) if p.kind == "high"]
    assert len(pv) == 1
    assert pv[0].pivot_index == 3
    assert pv[0].confirmed_index == 5
    assert known_levels_at(pv, 4) == (None, None)  # not yet knowable at bar 4
    assert known_levels_at(pv, 5)[0] == 10


def test_equal_highs_do_not_form_pivot():
    high = [1, 2, 5, 5, 2, 1, 1]
    low = [0.5] * 7
    assert not [p for p in confirmed_pivots(high, low, 2, 2) if p.kind == "high"]


def test_pivots_prefix_invariant():
    rng = random.Random(3)
    high = [100 + rng.random() * 5 for _ in range(400)]
    low = [h - 1 - rng.random() for h in high]
    cut = 250
    h2 = high[:cut] + [x + 50 for x in high[cut:]]
    l2 = low[:cut] + [x - 50 for x in low[cut:]]
    a = [p for p in confirmed_pivots(high, low, 3, 3) if p.confirmed_index < cut]
    b = [p for p in confirmed_pivots(h2, l2, 3, 3) if p.confirmed_index < cut]
    assert a == b
