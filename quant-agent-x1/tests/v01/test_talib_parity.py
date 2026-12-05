"""V0.1: reference indicators vs TA-Lib (skipped when TA-Lib is not installed, e.g. bare Termux)."""

from __future__ import annotations

import pytest

from qax_proto import indicators as ind
from test_indicators import _eq, _series

talib = pytest.importorskip("talib")
np = pytest.importorskip("numpy")


@pytest.mark.parametrize("n", [2, 14, 50, 200])
def test_talib_parity(n):
    high, low, close = _series()
    H, L, C = (np.asarray(v, dtype=float) for v in (high, low, close))
    _eq(ind.sma(close, n), list(talib.SMA(C, n)), 1e-9)
    _eq(ind.ema(close, n), list(talib.EMA(C, n)), 1e-9)
    _eq(ind.rsi(close, n), list(talib.RSI(C, n)), 1e-9)
    _eq(ind.atr(high, low, close, n), list(talib.ATR(H, L, C, n)), 1e-9)


def test_talib_stateful_stream_matches_reference_every_bar():
    """TA-Lib >= 0.8 stream objects: seed with history, then update() bar by bar (live-engine model)."""
    from talib import stream

    high, low, close = _series(800)
    C = np.asarray(close, dtype=float)
    ref_rsi, ref_ema = ind.rsi(close, 14), ind.ema(close, 20)
    s_rsi, s_ema = stream.RSI(C[:300], 14), stream.EMA(C[:300], 20)
    for i in range(300, len(close)):
        assert abs(s_rsi.update(C[i]) - ref_rsi[i]) < 1e-9
        assert abs(s_ema.update(C[i]) - ref_ema[i]) < 1e-9
