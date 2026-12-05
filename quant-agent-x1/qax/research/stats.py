"""Statistics used by market research - standard library only, documented formulas.

* mean_test: mean with Newey-West (Bartlett) HAC standard error -> robust to autocorrelation from
  overlapping horizons and to heteroskedasticity. Two-sided normal p-value.
* bootstrap_mean_ci: circular block bootstrap (fixed seed -> reproducible).
* acf / robust ACF t-stats (heteroskedasticity-consistent, Taylor 2005 form) / Ljung-Box.
* variance_ratio: Lo-MacKinlay (1988) VR(q) with the heteroskedasticity-robust z*(q).
* bh_fdr: Benjamini-Hochberg q-values (multiple-testing control over every test in a run).
"""

from __future__ import annotations

import math
import random
from typing import Sequence


def norm_sf(z: float) -> float:
    return 0.5 * math.erfc(z / math.sqrt(2))


def p_two_sided(z: float) -> float:
    return min(1.0, 2 * norm_sf(abs(z)))


def _gammainc_upper_reg(a: float, x: float) -> float:
    """Regularised upper incomplete gamma Q(a, x) (series / continued fraction)."""
    if x <= 0:
        return 1.0
    gln = math.lgamma(a)
    if x < a + 1:
        ap, s, d = a, 1.0 / a, 1.0 / a
        for _ in range(1000):
            ap += 1
            d *= x / ap
            s += d
            if abs(d) < abs(s) * 1e-15:
                break
        return max(0.0, 1.0 - s * math.exp(-x + a * math.log(x) - gln))
    b = x + 1 - a
    c = 1 / 1e-300
    d = 1 / b
    h = d
    for i in range(1, 1000):
        an = -i * (i - a)
        b += 2
        d = an * d + b
        d = 1e-300 if abs(d) < 1e-300 else d
        c = b + an / c
        c = 1e-300 if abs(c) < 1e-300 else c
        d = 1 / d
        delta = d * c
        h *= delta
        if abs(delta - 1) < 1e-15:
            break
    return math.exp(-x + a * math.log(x) - gln) * h


def chi2_sf(x: float, dof: int) -> float:
    return _gammainc_upper_reg(dof / 2, x / 2)


def moments(x: Sequence[float]) -> dict:
    n = len(x)
    if n < 2:
        return {"n": n}
    m = sum(x) / n
    d2 = sum((v - m) ** 2 for v in x)
    sd = math.sqrt(d2 / (n - 1))
    if sd == 0:
        return {"n": n, "mean": m, "sd": 0.0}
    m3 = sum((v - m) ** 3 for v in x) / n
    m4 = sum((v - m) ** 4 for v in x) / n
    s = math.sqrt(d2 / n)
    return {"n": n, "mean": m, "sd": sd, "skew": m3 / s ** 3, "excess_kurtosis": m4 / s ** 4 - 3}


def nw_lag(n: int, min_lag: int = 0) -> int:
    return max(min_lag, int(4 * (n / 100) ** (2 / 9)))


def mean_test(x: Sequence[float], lags: int | None = None, min_lag: int = 0) -> dict:
    """Mean, Newey-West SE, t, p, 95% CI, effect size (mean/sd)."""
    n = len(x)
    if n < 3:
        return {"n": n, "mean": (sum(x) / n) if n else None, "se": None, "t": None, "p": None,
                "ci95": [None, None], "effect_size": None}
    m = sum(x) / n
    d = [v - m for v in x]
    L = nw_lag(n, min_lag) if lags is None else lags
    L = min(L, n - 1)
    s = sum(v * v for v in d) / n
    g0 = s
    for l in range(1, L + 1):
        g = sum(d[t] * d[t - l] for t in range(l, n)) / n
        s += 2 * (1 - l / (L + 1)) * g
    se = math.sqrt(max(s, 0.0) / n)
    t = m / se if se > 0 else 0.0
    sd = math.sqrt(g0 * n / (n - 1))
    return {"n": n, "mean": m, "se": se, "t": t, "p": p_two_sided(t), "ci95": [m - 1.96 * se, m + 1.96 * se],
            "effect_size": m / sd if sd > 0 else None, "nw_lags": L}


def bootstrap_mean_ci(x: Sequence[float], block: int = 10, reps: int = 2000, seed: int = 7,
                      alpha: float = 0.05) -> tuple[float, float]:
    n = len(x)
    if n == 0:
        return (float("nan"), float("nan"))
    rnd = random.Random(seed)
    block = max(1, min(block, n))
    nb = math.ceil(n / block)
    means = []
    for _ in range(reps):
        tot = 0.0
        cnt = 0
        for _ in range(nb):
            st = rnd.randrange(n)
            for j in range(block):
                if cnt == n:
                    break
                tot += x[(st + j) % n]
                cnt += 1
        means.append(tot / n)
    means.sort()
    lo = means[int(alpha / 2 * (reps - 1))]
    hi = means[int((1 - alpha / 2) * (reps - 1))]
    return (lo, hi)


def acf(x: Sequence[float], max_lag: int) -> list[float]:
    n = len(x)
    m = sum(x) / n
    d = [v - m for v in x]
    den = sum(v * v for v in d)
    return [sum(d[t] * d[t - k] for t in range(k, n)) / den for k in range(1, max_lag + 1)]


def acf_robust_t(x: Sequence[float], max_lag: int) -> list[float]:
    """t-stat of each autocorrelation under heteroskedasticity: rho_k / se_k,
    se_k = sqrt(sum d_t^2 d_{t-k}^2) / sum d_t^2."""
    n = len(x)
    m = sum(x) / n
    d = [v - m for v in x]
    den = sum(v * v for v in d)
    out = []
    for k in range(1, max_lag + 1):
        num = 0.0
        q = 0.0
        for t in range(k, n):
            p = d[t] * d[t - k]
            num += p
            q += p * p
        out.append((num / den) / (math.sqrt(q) / den) if q > 0 else 0.0)
    return out


def ljung_box(rho: Sequence[float], n: int) -> dict:
    m = len(rho)
    q = n * (n + 2) * sum(r * r / (n - k) for k, r in enumerate(rho, start=1))
    return {"Q": q, "dof": m, "p": chi2_sf(q, m)}


def variance_ratio(r: Sequence[float], q: int) -> dict:
    """Lo-MacKinlay VR(q) on one-period returns r with heteroskedasticity-robust z*."""
    n = len(r)
    mu = sum(r) / n
    d = [v - mu for v in r]
    var1 = sum(v * v for v in d) / (n - 1)
    # overlapping q-period sums
    s = sum(d[:q])
    acc = s * s
    for t in range(q, n):
        s += d[t] - d[t - q]
        acc += s * s
    m = q * (n - q + 1) * (1 - q / n)
    varq = acc / m
    vr = varq / var1  # m already contains the factor q (Lo-MacKinlay 1988, eq. for sigma_c^2)
    den = sum(v * v for v in d) ** 2
    sq = [v * v for v in d]
    theta = 0.0
    for j in range(1, q):
        delta = sum(sq[t] * sq[t - j] for t in range(j, n)) / den * n
        theta += (2 * (q - j) / q) ** 2 * delta
    z = (vr - 1) * math.sqrt(n) / math.sqrt(theta) if theta > 0 else 0.0
    return {"q": q, "vr": vr, "z": z, "p": p_two_sided(z), "n": n}


def bh_fdr(pvals: Sequence[float]) -> list[float]:
    m = len(pvals)
    order = sorted(range(m), key=lambda i: pvals[i])
    q = [0.0] * m
    prev = 1.0
    for rank in range(m, 0, -1):
        i = order[rank - 1]
        prev = min(prev, pvals[i] * m / rank)
        q[i] = prev
    return q
