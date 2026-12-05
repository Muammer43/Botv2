"""V0.3 market research analyses (development data only). Every test becomes a `finding` dict.

Trade convention used for every conditional / event statistic (no look-ahead):
    decision at the CLOSE of bar i (features use bars <= i only),
    entry at the OPEN of bar i+1, exit at the CLOSE of bar i+k.
    gross  = direction * ln(mid_close[i+k] / mid_open[i+1])            (bps)
    net    = long: ln(bid_close[i+k] / ask_open[i+1]); short: ln(bid_open[i+1] / ask_close[i+k])
    excess = gross - direction * (unconditional mean gross for that tf and k)
Net includes the REAL historical bid/ask spread only (no commission, slippage or swap yet: V0.4).
A horizon never spans an unexpected data gap. p-values: Newey-West HAC (lags >= k); every test
of a run enters a single Benjamini-Hochberg correction.
"""

from __future__ import annotations

import math
import random
from datetime import datetime
from zoneinfo import ZoneInfo

from ..core.timeutil import NY, UTC
from ..data.calendar import trading_day
from ..indicators.core import ATR
from ..indicators.pivots import confirmed_pivots
from . import stats

HORIZONS = (1, 3, 5, 10, 20)
LONDON = ZoneInfo("Europe/London")


# ---------------------------------------------------------------------------------------------
class Horizon:
    """Cached forward-trade arrays for one frame."""

    def __init__(self, fr):
        self.fr = fr
        self.n = len(fr)
        self.nb = fr.clean_until()
        self.base: dict[int, float] = {}

    def valid(self, i: int, k: int) -> bool:
        return i + k < self.n and i + k < self.nb[i]

    def trade(self, i: int, k: int, d: int) -> tuple[float, float]:
        f = self.fr
        g = 1e4 * math.log(f.c[i + k] / f.o[i + 1]) * d
        if d > 0:
            net = 1e4 * math.log(f.bid_c[i + k] / f.ask_o[i + 1])
        else:
            net = 1e4 * math.log(f.bid_o[i + 1] / f.ask_c[i + k])
        return g, net

    def baseline(self, k: int) -> float:
        if k not in self.base:
            vals = [self.trade(i, k, 1)[0] for i in range(self.n) if self.valid(i, k)]
            self.base[k] = sum(vals) / len(vals)
        return self.base[k]


def finding(fid, family, tf, k, desc, gross, excess, net, min_lag, extra=None, bootstrap=False) -> dict:
    t_ex = stats.mean_test(excess, min_lag=min_lag)
    t_net = stats.mean_test(net, min_lag=min_lag) if net else None
    f = {"id": fid, "family": family, "tf": tf, "horizon": k, "description": desc, "n": len(excess),
         "gross_mean_bps": (sum(gross) / len(gross)) if gross else None,
         "excess_mean_bps": t_ex["mean"], "excess_ci95": t_ex["ci95"], "t": t_ex["t"], "p": t_ex["p"],
         "effect_size": t_ex["effect_size"],
         "net_mean_bps": t_net["mean"] if t_net else None, "net_ci95": t_net["ci95"] if t_net else None,
         "net_t": t_net["t"] if t_net else None, "extra": extra or {}}
    if bootstrap and len(excess) >= 30:
        f["excess_bootstrap_ci95"] = list(stats.bootstrap_mean_ci(excess, block=max(5, k), reps=1000))
    return f


def _conditional(H, events, k, d_of, fid, family, tf, desc, extra=None, bootstrap=False):
    g, ex, nt = [], [], []
    b = H.baseline(k)
    for i in events:
        if not H.valid(i, k):
            continue
        d = d_of(i)
        gr, net = H.trade(i, k, d)
        g.append(gr); ex.append(gr - d * b); nt.append(net)
    if len(ex) < 30:
        return None
    return finding(fid, family, tf, k, desc, g, ex, nt, min_lag=k, extra=extra, bootstrap=bootstrap)


# ---- A. unconditional --------------------------------------------------------------------------
def unconditional(H, tf) -> tuple[list[dict], dict]:
    out, desc = [], {}
    for k in HORIZONS:
        g, nt = [], []
        for i in range(H.n):
            if H.valid(i, k):
                gr, net = H.trade(i, k, 1)
                g.append(gr); nt.append(net)
        mt = stats.mean_test(g, min_lag=k)
        m = stats.moments(g)
        f = finding(f"{tf}.uncond.long.k{k}", "unconditional", tf, k,
                    f"Koşulsuz long getiri ({k} bar)", g, g, nt, min_lag=k,
                    extra={"sd_bps": m.get("sd"), "skew": m.get("skew"), "excess_kurtosis": m.get("excess_kurtosis")})
        out.append(f)
        desc[k] = {"n": mt["n"], "mean": mt["mean"], "sd": m.get("sd"), "skew": m.get("skew"),
                   "excess_kurtosis": m.get("excess_kurtosis")}
    return out, desc


# ---- B. past-return (momentum / reversal) buckets ---------------------------------------------
Z_EDGES = (-math.inf, -1.5, -0.5, 0.5, 1.5, math.inf)
Z_NAMES = ("z<-1.5", "-1.5..-0.5", "-0.5..0.5", "0.5..1.5", "z>1.5")


def ewma_var(fr, span: int = 500) -> list[float | None]:
    lam = 1 - 2 / (span + 1)
    out: list[float | None] = [None] * len(fr)
    v = None
    cnt = 0
    for i in range(1, len(fr)):
        if fr.brk[i]:
            continue
        r = 1e4 * math.log(fr.c[i] / fr.c[i - 1])
        v = r * r if v is None else lam * v + (1 - lam) * r * r
        cnt += 1
        if cnt >= span:
            out[i] = v
    return out


def past_return_buckets(H, tf, var) -> tuple[list[dict], dict]:
    fr = H.fr
    out, table = [], {}
    nb_prev = _break_back(fr)
    for m in (1, 4, 20):
        buckets: list[list[int]] = [[] for _ in Z_NAMES]
        sign: dict[int, int] = {}
        for i in range(m, H.n):
            if var[i] is None or nb_prev[i] > i - m:
                continue
            pr = 1e4 * math.log(fr.c[i] / fr.c[i - m])
            z = pr / math.sqrt(var[i] * m)
            for bi in range(5):
                if Z_EDGES[bi] <= z < Z_EDGES[bi + 1]:
                    buckets[bi].append(i)
                    break
            sign[i] = 1 if pr > 0 else -1
        for bi, name in enumerate(Z_NAMES):
            for k in (1, 5, 20):
                if bi == 2:
                    continue  # the neutral bucket has no direction
                f = _conditional(H, buckets[bi], k, lambda i: sign[i], f"{tf}.pastret.m{m}.{name}.k{k}",
                                 "past_return", tf, f"Son {m} bar getirisi {name} (σ-normalize) → aynı yönde devam, {k} bar",
                                 extra={"m": m, "bucket": name, "share_pct": round(100 * len(buckets[bi]) / H.n, 2)})
                if f:
                    out.append(f)
                    table[(m, name, k)] = f
    return out, table


def _break_back(fr) -> list[int]:
    """lb[i] = index of the most recent break at or before i (bars lb..i are contiguous)."""
    lb, last = [0] * len(fr), 0
    for i in range(len(fr)):
        if fr.brk[i]:
            last = i
        lb[i] = last
    return lb


# ---- C. dependence: ACF, |r| ACF, Ljung-Box, variance ratio -------------------------------------
def dependence(fr, tf) -> tuple[list[dict], dict]:
    r, _ = fr.log_returns()
    n = len(r)
    lags = 20
    rho = stats.acf(r, lags)
    rt = stats.acf_robust_t(r, lags)
    a = [abs(x) for x in r]
    rho_abs = stats.acf(a, 100)
    lb = stats.ljung_box(rho, n)
    lb_abs = stats.ljung_box(rho_abs[:20], n)
    out = []
    for k in (1, 2, 3):
        out.append({"id": f"{tf}.acf.lag{k}", "family": "dependence", "tf": tf, "horizon": k,
                    "description": f"Getiri otokorelasyonu, gecikme {k} (heteroskedastisiteye dayanıklı t)",
                    "n": n, "excess_mean_bps": None, "t": rt[k - 1], "p": stats.p_two_sided(rt[k - 1]),
                    "effect_size": rho[k - 1], "net_mean_bps": None, "extra": {"rho": rho[k - 1]}})
    vr = {}
    for q in (2, 4, 8, 16):
        v = stats.variance_ratio(r, q)
        vr[q] = v
        out.append({"id": f"{tf}.vr.q{q}", "family": "dependence", "tf": tf, "horizon": q,
                    "description": f"Varyans oranı VR({q}) (Lo-MacKinlay, dayanıklı z*)", "n": n,
                    "excess_mean_bps": None, "t": v["z"], "p": v["p"], "effect_size": v["vr"] - 1,
                    "net_mean_bps": None, "extra": {"vr": v["vr"]}})
    return out, {"n": n, "acf": rho, "acf_t": rt, "acf_abs": rho_abs, "ljung_box_r_20": lb,
                 "ljung_box_absr_20": lb_abs, "vr": vr}


# ---- D. sessions -------------------------------------------------------------------------------
SESSIONS = ("asia", "london", "ny_am", "ny_pm", "rollover")


def session_of(ts: int) -> str:
    u = datetime.fromtimestamp(ts / 1000, tz=UTC)
    ny = u.astimezone(NY)
    ln = u.astimezone(LONDON)
    hny = ny.hour + ny.minute / 60
    if 17 <= hny < 19:
        return "rollover"
    if 8 <= hny < 12:
        return "ny_am"
    if 12 <= hny < 17:
        return "ny_pm"
    # between 19:00 NY and 08:00 NY: london from 08:00 London time
    hln = ln.hour + ln.minute / 60
    if 8 <= hln and hny < 8:
        return "london"
    return "asia"


def sessions(H, tf) -> tuple[list[dict], dict]:
    fr = H.fr
    r_by = {s: [] for s in SESSIONS}
    spread_by = {s: [] for s in SESSIONS}
    hour_abs = {h: [] for h in range(24)}
    hour_spread = {h: [] for h in range(24)}
    blocks: dict[tuple, list[int]] = {}
    for i in range(H.n):
        s = session_of(fr.ts[i])
        spread_by[s].append(1e4 * (fr.ask_c[i] - fr.bid_c[i]) / fr.c[i])
        hny = datetime.fromtimestamp(fr.ts[i] / 1000, tz=UTC).astimezone(NY).hour
        hour_spread[hny].append(fr.ask_c[i] - fr.bid_c[i])
        if i and not fr.brk[i]:
            r = 1e4 * math.log(fr.c[i] / fr.c[i - 1])
            r_by[s].append(r)
            hour_abs[hny].append(abs(r))
        key = (trading_day(fr.ts[i]), s)
        blocks.setdefault(key, []).append(i)
    out = []
    summary = {}
    for s in SESSIONS:
        g, nt = [], []
        for (day, ss), idx in blocks.items():
            if ss != s or len(idx) < 2:
                continue
            a, b = idx[0], idx[-1]
            if any(fr.brk[j] for j in range(a + 1, b + 1)):
                continue
            g.append(1e4 * math.log(fr.c[b] / fr.o[a]))
            nt.append(1e4 * math.log(fr.bid_c[b] / fr.ask_o[a]))
        if len(g) < 30:
            continue
        f = finding(f"{tf}.session.{s}.long", "session", tf, 0, f"Seans boyunca long tutma: {s}", g, g, nt, min_lag=1,
                    extra={"days": len(g)})
        out.append(f)
        tot_var = sum(x * x for v in r_by.values() for x in v)
        summary[s] = {"bars": len(r_by[s]), "mean_bar_bps": sum(r_by[s]) / max(1, len(r_by[s])),
                      "mean_abs_bar_bps": sum(map(abs, r_by[s])) / max(1, len(r_by[s])),
                      "variance_share_pct": 100 * sum(x * x for x in r_by[s]) / tot_var,
                      "median_spread_bps": sorted(spread_by[s])[len(spread_by[s]) // 2] if spread_by[s] else None,
                      "session_long": {k: f[k] for k in ("n", "gross_mean_bps", "excess_ci95", "p", "net_mean_bps")}}
    # day of week (trading day): full-day long return
    days: dict = {}
    for (day, s), idx in blocks.items():
        days.setdefault(day, []).extend(idx)
    dow = {w: ([], []) for w in range(5)}
    for day, idx in days.items():
        idx.sort()
        if day.weekday() > 4 or len(idx) < 8 or any(fr.brk[j] for j in range(idx[0] + 1, idx[-1] + 1)):
            continue
        a, b = idx[0], idx[-1]
        dow[day.weekday()][0].append(1e4 * math.log(fr.c[b] / fr.o[a]))
        dow[day.weekday()][1].append(1e4 * math.log(fr.bid_c[b] / fr.ask_o[a]))
    names = ("Pzt", "Sal", "Çar", "Per", "Cum")
    for w, (g, nt) in dow.items():
        if len(g) >= 30:
            out.append(finding(f"{tf}.dow.{w}.long", "day_of_week", tf, 0, f"Gün boyu long: {names[w]}", g, g, nt, min_lag=1))
    hours = {h: {"mean_abs_bps": (sum(v) / len(v)) if v else None, "n": len(v),
                 "median_spread_usd": sorted(hour_spread[h])[len(hour_spread[h]) // 2] if hour_spread[h] else None}
             for h, v in hour_abs.items()}
    return out, {"sessions": summary, "hours_ny": hours}


# ---- E. regimes --------------------------------------------------------------------------------
def rw_er_quantiles(n: int = 20, sims: int = 20000, seed: int = 11) -> tuple[float, float]:
    """Efficiency-ratio quantiles (25 %, 90 %) of a Gaussian random walk: the 'no structure' null."""
    rnd = random.Random(seed)
    ers = []
    for _ in range(sims):
        steps = [rnd.gauss(0, 1) for _ in range(n)]
        ers.append(abs(sum(steps)) / sum(abs(s) for s in steps))
    ers.sort()
    return ers[int(0.25 * sims)], ers[int(0.90 * sims)]


def regimes(H, tf, er_n: int = 20) -> tuple[list[dict], dict]:
    fr = H.fr
    lo_q, hi_q = rw_er_quantiles(er_n)
    lb = _break_back(fr)
    atr_f, atr_s = ATR(14), ATR(200)
    label: list[str | None] = [None] * H.n
    vol: list[str | None] = [None] * H.n
    sign: dict[int, int] = {}
    for i in range(H.n):
        prev_c = fr.c[i - 1] if i else fr.c[i]
        af = atr_f.update(fr.h[i], fr.l[i], prev_c)
        as_ = atr_s.update(fr.h[i], fr.l[i], prev_c)
        if af and as_:
            ratio = af / as_
            vol[i] = "high" if ratio > 1.25 else "low" if ratio < 0.8 else "normal"
        if i < er_n or lb[i] > i - er_n:
            continue
        net = fr.c[i] - fr.c[i - er_n]
        path = sum(abs(fr.c[j] - fr.c[j - 1]) for j in range(i - er_n + 1, i + 1))
        if path <= 0:
            continue
        er = abs(net) / path
        sign[i] = 1 if net > 0 else -1
        label[i] = "trend" if er >= hi_q else "range" if er <= lo_q else "uncertain"
    out = []
    groups = {g: [i for i in range(H.n) if label[i] == g] for g in ("trend", "uncertain", "range")}
    for g, idx in groups.items():
        for k in (1, 5, 20):
            f = _conditional(H, idx, k, lambda i: sign[i], f"{tf}.regime.{g}.cont.k{k}", "regime", tf,
                             f"Rejim={g}: son {er_n} bar yönünde devam, {k} bar",
                             extra={"share_pct": round(100 * len(idx) / H.n, 2)})
            if f:
                out.append(f)
    # persistence and volatility regime -> future absolute move (descriptive)
    pers = {}
    for g, idx in groups.items():
        same = [label[i + er_n] == g for i in idx if i + er_n < H.n and label[i + er_n] is not None]
        pers[g] = round(100 * sum(same) / len(same), 1) if same else None
    vol_next = {}
    for v in ("low", "normal", "high"):
        vals = [abs(1e4 * math.log(fr.c[i + 1] / fr.c[i])) for i in range(H.n - 1)
                if vol[i] == v and H.valid(i, 1)]
        vol_next[v] = {"n": len(vals), "mean_abs_next_bar_bps": (sum(vals) / len(vals)) if vals else None}
    return out, {"er_thresholds_rw": {"range_below": lo_q, "trend_above": hi_q, "n": er_n},
                 "share_pct": {g: round(100 * len(i) / H.n, 2) for g, i in groups.items()},
                 "persistence_after_n_bars_pct": pers, "vol_regime_next_bar": vol_next}


# ---- F. confirmed pivot breakouts ----------------------------------------------------------------
def breakout_events(fr, left: int = 5, right: int = 5) -> tuple[list[tuple], list, list]:
    """Events (t, direction, level, pivot_confirmed_index): close[t] crosses the most recent swing
    level that was CONFIRMED at or before bar t-1. Returns (events, pivots, atr14)."""
    piv = confirmed_pivots(list(fr.h), list(fr.l), left, right)
    piv.sort(key=lambda p: p.confirmed_index)
    atr = ATR(14)
    atr_v = [atr.update(fr.h[i], fr.l[i], fr.c[i - 1] if i else fr.c[i]) for i in range(len(fr))]
    events = []
    hi = lo = None
    pi = 0
    for t in range(1, len(fr)):
        while pi < len(piv) and piv[pi].confirmed_index <= t - 1:
            if piv[pi].kind == "high":
                hi = piv[pi]
            else:
                lo = piv[pi]
            pi += 1
        if fr.brk[t] or atr_v[t] is None:
            continue
        if hi is not None and fr.c[t] > hi.price >= fr.c[t - 1]:
            events.append((t, 1, hi.price, hi.confirmed_index))
        if lo is not None and fr.c[t] < lo.price <= fr.c[t - 1]:
            events.append((t, -1, lo.price, lo.confirmed_index))
    return events, piv, atr_v


def breakouts(H, tf, left: int = 5, right: int = 5) -> tuple[list[dict], dict]:
    fr = H.fr
    events, piv, atr_v = breakout_events(fr, left, right)
    up = [e[0] for e in events if e[1] > 0]
    dn = [e[0] for e in events if e[1] < 0]
    out, path = [], {}
    for name, ev, d in (("up", up, 1), ("down", dn, -1)):
        for k in HORIZONS:
            f = _conditional(H, ev, k, lambda i, d=d: d, f"{tf}.breakout.{name}.k{k}", "breakout", tf,
                             f"Onaylı pivot kırılımı ({name}, L=R={left}) → kırılım yönünde, {k} bar",
                             bootstrap=True)
            if f:
                atr_units = [H.trade(i, k, d)[0] / (1e4 * atr_v[i] / fr.c[i]) for i in ev if H.valid(i, k)]
                f["extra"]["gross_mean_atr"] = sum(atr_units) / len(atr_units)
                f["extra"]["hit_rate_pct"] = round(100 * sum(1 for i in ev if H.valid(i, k) and H.trade(i, k, d)[0] > 0) /
                                                   max(1, sum(1 for i in ev if H.valid(i, k))), 1)
                out.append(f)
                path[(name, k)] = f
    return out, {"pivots": len(piv), "events_up": len(up), "events_down": len(dn)}
