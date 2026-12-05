from qax.core.timeutil import parse_utc
from qax.data.bar import Bar


def ba(ts, mid=2000.0, spread=0.4, rng=1.0, tf="M15", source="evtradelabs", symbol="XAUUSD"):
    if isinstance(ts, str):
        ts = parse_utc(ts)
    h = spread / 2
    o, hi, lo, c = mid, mid + rng / 2, mid - rng / 2, mid + rng / 4
    return Bar(symbol, tf, ts, "bid_ask", source, o - h, hi - h, lo - h, c - h, o + h, hi + h, lo + h, c + h)


def mid(ts, price=2000.0, tf="M15", source="twelvedata", symbol="XAUUSD"):
    if isinstance(ts, str):
        ts = parse_utc(ts)
    return Bar(symbol, tf, ts, "mid", source, mo=price, mh=price + 0.5, ml=price - 0.5, mc=price + 0.1)


def series(start, n, tf="M15", fn=ba, **kw):
    from qax.core.timeutil import tf_ms
    t0 = parse_utc(start) if isinstance(start, str) else start
    return [fn(t0 + i * tf_ms(tf), tf=tf, **kw) for i in range(n)]
