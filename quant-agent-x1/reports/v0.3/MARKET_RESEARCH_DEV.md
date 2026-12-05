# Piyasa araştırması — XAU/USD, yalnızca geliştirme verisi

Çalıştırma #1 · sürüm 0.3.0 · split kilidi `58312e73fdac3488` · faz **development** · toplam **221 test** (hepsi tek Benjamini-Hochberg düzeltmesine girer) · 28.5 sn

- **M15**: 240,953 bar, 2010-01-01T00:00+00:00 → 2020-02-12T23:45+00:00; beklenmeyen veri kesintisi 68; seans dışı atılan M15 bar 248; eksik bileşenli kova 0
- **H1**: 60,261 bar, 2010-01-01T00:00+00:00 → 2020-02-12T23:00+00:00; beklenmeyen veri kesintisi 43; seans dışı atılan M15 bar 248; eksik bileşenli kova 56
- **H4**: 16,184 bar, 2010-01-01T00:00+00:00 → 2020-02-12T20:00+00:00; beklenmeyen veri kesintisi 0; seans dışı atılan M15 bar 248; eksik bileşenli kova 2814

## Çoklu test sonrası anlamlı (q < 0,05)

| Test | Açıklama | n | Brüt ort. bps | Fazla getiri bps [%95 GA] | Etki (ort/sd) | t | p | q (BH) | Net ort. bps |
|---|---|---|---|---|---|---|---|---|---|
| `M15.pastret.m1.0.5..1.5.k1` | Son 1 bar getirisi 0.5..1.5 (σ-normalize) → aynı yönde devam, 1 bar | 44,619 | -0.18 | -0.19 [-0.28, -0.10] | -0.020 | -4.2 | 2.3e-05 | 0.0051 | -2.72 |
| `M15.pastret.m1.-1.5..-0.5.k1` | Son 1 bar getirisi -1.5..-0.5 (σ-normalize) → aynı yönde devam, 1 bar | 43,652 | -0.19 | -0.18 [-0.27, -0.08] | -0.018 | -3.7 | 0.00021 | 0.023 | -2.73 |
| `M15.pastret.m4.-1.5..-0.5.k5` | Son 4 bar getirisi -1.5..-0.5 (σ-normalize) → aynı yönde devam, 5 bar | 43,570 | -0.63 | -0.56 [-0.87, -0.25] | -0.025 | -3.5 | 0.00046 | 0.027 | -3.18 |
| `M15.session.rollover.long` | Seans boyunca long tutma: rollover | 2,562 | 1.12 | 1.12 [0.49, 1.74] | 0.070 | 3.5 | 0.00048 | 0.027 | -3.45 |
| `M15.pastret.m4.0.5..1.5.k5` | Son 4 bar getirisi 0.5..1.5 (σ-normalize) → aynı yönde devam, 5 bar | 44,793 | -0.43 | -0.50 [-0.80, -0.20] | -0.023 | -3.3 | 0.00094 | 0.042 | -3.00 |

## Spread sonrası net ortalaması %95 GA'da sıfırın üstünde olanlar (1)

Not: net GA çoklu teste göre düzeltilmemiştir; bunlar strateji değil, V0.5 için hipotez adaylarıdır.

| Test | Açıklama | n | Brüt ort. bps | Fazla getiri bps [%95 GA] | Etki (ort/sd) | t | p | q (BH) | Net ort. bps |
|---|---|---|---|---|---|---|---|---|---|
| `H4.breakout.up.k5` | Onaylı pivot kırılımı (up, L=R=5) → kırılım yönünde, 5 bar | 548 | 8.56 | 7.48 [1.71, 13.26] | 0.113 | 2.5 | 0.011 | 0.17 | 5.96 |

## M15 — tanımlayıcı istatistikler

| Ufuk (bar) | n | Ort. long bps | SD bps | Çarpıklık | Fazla basıklık |
|---|---|---|---|---|---|
| 1 | 240,884 | 0.015 | 9.7 | -0.02 | 29.2 |
| 3 | 240,748 | 0.044 | 16.8 | -0.13 | 19.3 |
| 5 | 240,612 | 0.071 | 21.7 | -0.11 | 17.0 |
| 10 | 240,272 | 0.140 | 30.7 | -0.10 | 14.3 |
| 20 | 239,597 | 0.287 | 43.4 | -0.11 | 10.6 |

Getiri ACF(1..3) = -0.0068, -0.0037, -0.0003 (dayanıklı t: -1.5, -0.9, -0.1); Ljung-Box(20) p = 0.00031. |getiri| ACF(1, 10, 50, 100) = 0.273, 0.141, 0.053, 0.124; Ljung-Box(20) p = 0.
VR: VR(2) = 0.993 (z* -1.5), VR(4) = 0.986 (z* -1.7), VR(8) = 0.985 (z* -1.2), VR(16) = 0.979 (z* -1.2).

Rejim (ER n=20; rastgele yürüyüş eşikleri: range ≤ 0.090, trend ≥ 0.460): pay % {'trend': 9.79, 'uncertain': 65.43, 'range': 24.22}; 20 bar sonra aynı rejimde kalma % {'trend': 9.5, 'uncertain': 65.8, 'range': 24.2}. Volatilite rejimi → sonraki bar ort. |getiri| bps: low: 4.38 (n=73,361), normal: 5.98 (n=123,873), high: 8.95 (n=43,450).

Onaylı pivot: 30,070; yukarı kırılım olayı 8,034, aşağı 7,650.

| Seans | Bar | Ort. |getiri| bps/bar | Varyans payı % | Medyan spread bps | Seans-long brüt bps | p | Net bps |
|---|---|---|---|---|---|---|---|
| asia | 84,162 | 4.59 | 19.4 | 2.34 | 1.41 | 0.074 | -1.50 |
| london | 51,525 | 5.88 | 17.8 | 2.22 | -1.61 | 0.032 | -4.00 |
| ny_am | 41,749 | 9.81 | 39.6 | 2.23 | -0.65 | 0.58 | -3.01 |
| ny_pm | 51,179 | 5.70 | 18.7 | 2.36 | 0.65 | 0.39 | -3.92 |
| rollover | 12,269 | 4.94 | 4.6 | 3.09 | 1.12 | 0.00048 | -3.45 |

## H1 — tanımlayıcı istatistikler

| Ufuk (bar) | n | Ort. long bps | SD bps | Çarpıklık | Fazla basıklık |
|---|---|---|---|---|---|
| 1 | 60,217 | 0.057 | 19.4 | -0.07 | 18.9 |
| 3 | 60,129 | 0.162 | 33.8 | -0.07 | 14.2 |
| 5 | 60,041 | 0.272 | 43.6 | -0.07 | 11.2 |
| 10 | 59,821 | 0.559 | 61.8 | -0.28 | 7.8 |
| 20 | 59,381 | 1.237 | 88.2 | -0.56 | 7.0 |

Getiri ACF(1..3) = 0.0037, -0.0096, -0.0029 (dayanıklı t: 0.4, -1.3, -0.5); Ljung-Box(20) p = 0.0016. |getiri| ACF(1, 10, 50, 100) = 0.246, 0.061, 0.089, 0.038; Ljung-Box(20) p = 0.
VR: VR(2) = 1.004 (z* 0.4), VR(4) = 0.994 (z* -0.4), VR(8) = 0.995 (z* -0.2), VR(16) = 1.007 (z* 0.2).

Rejim (ER n=20; rastgele yürüyüş eşikleri: range ≤ 0.090, trend ≥ 0.460): pay % {'trend': 13.15, 'uncertain': 63.77, 'range': 21.62}; 20 bar sonra aynı rejimde kalma % {'trend': 9.4, 'uncertain': 64.8, 'range': 20.4}. Volatilite rejimi → sonraki bar ort. |getiri| bps: low: 10.63 (n=10,801), normal: 11.76 (n=42,046), high: 17.10 (n=7,170).

Onaylı pivot: 7,489; yukarı kırılım olayı 1,951, aşağı 1,865.

| Seans | Bar | Ort. |getiri| bps/bar | Varyans payı % | Medyan spread bps | Seans-long brüt bps | p | Net bps |
|---|---|---|---|---|---|---|---|
| asia | 21,016 | 9.30 | 19.6 | 2.33 | 1.40 | 0.076 | -1.51 |
| london | 12,882 | 11.76 | 17.7 | 2.23 | -1.61 | 0.031 | -4.00 |
| ny_am | 10,440 | 20.19 | 39.6 | 2.24 | -0.63 | 0.6 | -2.98 |
| ny_pm | 12,805 | 11.40 | 18.9 | 2.52 | 0.68 | 0.38 | -3.91 |
| rollover | 3,074 | 10.36 | 4.2 | 3.18 | 2.88 | 0.0033 | -1.49 |

## H4 — tanımlayıcı istatistikler

| Ufuk (bar) | n | Ort. long bps | SD bps | Çarpıklık | Fazla basıklık |
|---|---|---|---|---|---|
| 1 | 16,183 | 0.196 | 37.4 | 0.21 | 13.9 |
| 3 | 16,181 | 0.637 | 64.8 | -0.24 | 7.1 |
| 5 | 16,179 | 1.073 | 84.3 | -0.40 | 5.8 |
| 10 | 16,174 | 2.113 | 119.7 | -0.72 | 6.4 |
| 20 | 16,164 | 4.182 | 168.9 | -0.72 | 4.9 |

Getiri ACF(1..3) = 0.0017, -0.0063, 0.0102 (dayanıklı t: 0.1, -0.7, 1.0); Ljung-Box(20) p = 3.2e-05. |getiri| ACF(1, 10, 50, 100) = 0.142, 0.036, 0.119, 0.082; Ljung-Box(20) p = 0.
VR: VR(2) = 1.002 (z* 0.2), VR(4) = 1.002 (z* 0.1), VR(8) = 1.023 (z* 0.7), VR(16) = 1.018 (z* 0.4).

Rejim (ER n=20; rastgele yürüyüş eşikleri: range ≤ 0.090, trend ≥ 0.460): pay % {'trend': 14.91, 'uncertain': 64.77, 'range': 20.19}; 20 bar sonra aynı rejimde kalma % {'trend': 11.6, 'uncertain': 64.6, 'range': 19.7}. Volatilite rejimi → sonraki bar ort. |getiri| bps: low: 21.91 (n=2,517), normal: 22.50 (n=11,693), high: 35.19 (n=1,773).

Onaylı pivot: 2,132; yukarı kırılım olayı 548, aşağı 496.

## Grafikler (gerçek geliştirme verisinden)

- [M15 getiri otokorelasyonu](acf_returns_M15.svg)
- [H1 getiri otokorelasyonu](acf_returns_H1.svg)
- [M15 |getiri| otokorelasyonu (volatilite kümelenmesi)](acf_abs_returns_M15.svg)
- [Saat başına ortalama |getiri| (NY saati)](hourly_abs_return_M15.svg)
- [Saat başına medyan spread (NY saati)](hourly_spread_M15.svg)
- [Seans boyunca long tutma: brüt ve spread sonrası net](session_long_M15.svg)
- [H1 pivot kırılımı sonrası fazla getiri](breakout_H1.svg)
- [H4 pivot kırılımı sonrası fazla getiri](breakout_H4.svg)

## Tüm testler

Tam tablo: `FINDINGS_ALL.md` ve `research_dev.json`.
