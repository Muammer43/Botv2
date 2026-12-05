import math
import random

import pytest

from qax.research import stats


def ar1(n, phi, seed=1):
    r = random.Random(seed)
    y = [0.0]
    for _ in range(n):
        y.append(phi * y[-1] + r.gauss(0, 1))
    return y[1:]


def test_chi2_sf_known_values():
    assert stats.chi2_sf(3.841459, 1) == pytest.approx(0.05, abs=1e-5)
    assert stats.chi2_sf(18.307038, 10) == pytest.approx(0.05, abs=1e-5)
    assert stats.chi2_sf(0.0, 5) == 1.0
    assert stats.chi2_sf(2.0, 4) == pytest.approx(0.7357588823, abs=1e-8)


def test_mean_test_iid_matches_classical_se():
    rnd = random.Random(2)
    x = [rnd.gauss(0.1, 1) for _ in range(5000)]
    m = stats.mean_test(x, lags=0)
    n = len(x)
    sd = math.sqrt(sum((v - m["mean"]) ** 2 for v in x) / (n - 1))
    assert m["se"] == pytest.approx(sd / math.sqrt(n) * math.sqrt((n - 1) / n), rel=1e-9)
    assert m["ci95"][0] < 0.1 < m["ci95"][1]


def test_newey_west_wider_under_positive_autocorrelation():
    y = ar1(20000, 0.5)
    assert stats.mean_test(y, lags=20)["se"] > 1.5 * stats.mean_test(y, lags=0)["se"]


def test_acf_and_robust_t():
    y = ar1(20000, 0.3)
    rho = stats.acf(y, 3)
    assert rho[0] == pytest.approx(0.3, abs=0.03) and rho[1] == pytest.approx(0.09, abs=0.03)
    assert stats.acf_robust_t(y, 1)[0] > 10
    lb = stats.ljung_box(stats.acf(ar1(5000, 0.0, seed=9), 10), 5000)
    assert lb["p"] > 0.01


def test_variance_ratio_iid_and_ar1():
    x = ar1(20000, 0.0, seed=4)
    for q in (2, 4, 8):
        v = stats.variance_ratio(x, q)
        assert abs(v["vr"] - 1) < 0.05 and abs(v["z"]) < 3
    y = ar1(20000, 0.3)
    assert stats.variance_ratio(y, 2)["vr"] == pytest.approx(1.3, abs=0.04)
    assert stats.variance_ratio(y, 4)["vr"] == pytest.approx(1.5535, abs=0.06)
    neg = ar1(20000, -0.3)
    assert stats.variance_ratio(neg, 2)["vr"] == pytest.approx(0.7, abs=0.04) and stats.variance_ratio(neg, 2)["z"] < -10


def test_bh_fdr():
    q = stats.bh_fdr([0.01, 0.04, 0.03, 0.005])
    assert q == pytest.approx([0.02, 0.04, 0.04, 0.02])
    assert stats.bh_fdr([0.5, 0.9]) == pytest.approx([0.9, 0.9])


def test_bootstrap_reproducible_and_covers():
    rnd = random.Random(3)
    x = [rnd.gauss(1.0, 2) for _ in range(800)]
    a = stats.bootstrap_mean_ci(x, block=5, reps=500, seed=1)
    assert a == stats.bootstrap_mean_ci(x, block=5, reps=500, seed=1)
    assert a[0] < sum(x) / len(x) < a[1]


def test_moments():
    m = stats.moments([1, 2, 3, 4, 100])
    assert m["skew"] > 1 and m["n"] == 5
