"""V0.1 micro-benchmark: reference pure-Python indicators vs TA-Lib on ~175k bars (XAU/USD 15m since 2020)."""
import json, math, random, sys, time
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "prototypes"))
from qax_proto import indicators as ind

N = 175_000
rng = random.Random(5); px = 1800.0; C = []; H = []; L = []
for _ in range(N):
    px *= math.exp(rng.gauss(0, 0.0015)); C.append(px); H.append(px * 1.001); L.append(px * 0.999)
res = {"bars": N, "python": sys.version.split()[0]}
for name, fn in [("sma20", lambda: ind.sma(C, 20)), ("ema20", lambda: ind.ema(C, 20)),
                 ("rsi14", lambda: ind.rsi(C, 14)), ("atr14", lambda: ind.atr(H, L, C, 14))]:
    t0 = time.perf_counter(); fn(); res[f"pure_{name}_ms"] = round((time.perf_counter() - t0) * 1e3, 1)
try:
    import numpy as np, talib
    a, h, l = np.array(C), np.array(H), np.array(L)
    for name, fn in [("sma20", lambda: talib.SMA(a, 20)), ("ema20", lambda: talib.EMA(a, 20)),
                     ("rsi14", lambda: talib.RSI(a, 14)), ("atr14", lambda: talib.ATR(h, l, a, 14))]:
        t0 = time.perf_counter(); fn(); res[f"talib_{name}_ms"] = round((time.perf_counter() - t0) * 1e3, 2)
except ImportError as e:
    res["talib"] = f"unavailable ({e})"
print(json.dumps(res, indent=1))
