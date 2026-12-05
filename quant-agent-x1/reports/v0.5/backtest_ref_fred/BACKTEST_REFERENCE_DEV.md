# Referans backtestler — geliştirme verisi (2010-01-01 → 2020-02-13)

Split kilidi `58312e73fdac3488` · sermaye 10,000 $ · maliyet varsayımları: {'commission_per_oz_side': 0.035, 'slippage_per_oz': 0.02, 'slippage_atr_fraction': 0.01, 'swap_long_rate': 0.055, 'swap_short_rate': 0.015, 'swap_triple_weekday': 2, 'spread_mult': 1.0, 'broker_leverage': 20.0, 'stop_out_level': 0.5, 'swap_model': 'rate_plus_markup', 'swap_long_markup': 0.025, 'swap_short_markup': 0.015, 'swap_allow_credit': False, 'swap_scale': 1.0, 'rates': {'series': 'DFF', 'first': '1954-07-01', 'last': '2026-12-03', 'n': 26454, 'max_stale_days': 10}} · risk: {'risk_per_trade': 0.005, 'max_open_risk': 0.015, 'daily_loss_limit': 0.02, 'weekly_loss_limit': 0.04, 'hard_drawdown_stop': 0.15, 'max_effective_leverage': 2.0}

**Bunlar motor doğrulama ve kıyas çalıştırmalarıdır, strateji adayı değildir.** Kırılım kuralı V0.3'te aynı veride gözlenen bir hipotezden türediği için buradaki sonucu bağımsız kanıt **değildir**.

| Strateji | TF | Maliyet | İşlem | Son özsermaye $ | Getiri % | CAGR % | Maks DD % | Sharpe | PF | Beklenti R | İsabet % | Komisyon $ | Slippage $ | Swap $ | Spread (tahmini) $ | Hash |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| buy_and_hold  | H4 | 1x | 1 | 10,373.52 | 3.74 | 0.36 | 54.67 | 0.10 | – | – | 100.0 | 0.63 | 0.91 | 3,882.47 | 4.36 | `c9dfd1d993f0` |
| buy_and_hold  | H4 | 2x | 1 | 6,485.14 | -35.15 | -4.19 | 71.71 | -0.08 | 0.00 | – | 0.0 | 1.26 | 1.82 | 7,764.95 | 8.73 | `6e564452e05e` |
| buy_and_hold_spot_no_swap  | H4 | 1x | 1 | 14,256.00 | 42.56 | 3.57 | 44.64 | 0.28 | – | – | 100.0 | 0.63 | 0.91 | 0.00 | 4.36 | `2505fe1b336a` |
| pivot_breakout {'stop_atr': 2.0, 'max_bars': 5, 'longs': True, 'shorts': True, 'pivot_left_right': 5} | H1 | 1x | 398 | 8,502.53 | -14.97 | -1.59 | 15.17 | -0.76 | 0.71 | -0.086 | 43.5 | 148.54 | 252.46 | 33.28 | 1,047.38 | `f53b7f40a19d` |
| pivot_breakout {'stop_atr': 2.0, 'max_bars': 5, 'longs': True, 'shorts': True, 'pivot_left_right': 5} | H1 | 2x | 161 | 8,513.52 | -14.86 | -1.58 | 15.02 | -1.19 | 0.43 | -0.216 | 32.3 | 111.02 | 196.60 | 19.19 | 778.22 | `2a0020679c03` |
| pivot_breakout {'stop_atr': 2.0, 'max_bars': 5, 'longs': True, 'shorts': True, 'pivot_left_right': 5} | H4 | 1x | 844 | 11,044.54 | 10.45 | 0.99 | 6.56 | 0.37 | 1.12 | 0.032 | 48.8 | 191.03 | 493.47 | 267.41 | 847.62 | `bd8006ec7b4d` |
| pivot_breakout {'stop_atr': 2.0, 'max_bars': 5, 'longs': True, 'shorts': True, 'pivot_left_right': 5} | H4 | 2x | 845 | 9,380.78 | -6.19 | -0.63 | 10.47 | -0.22 | 0.93 | -0.016 | 44.7 | 341.18 | 886.21 | 469.72 | 1,532.92 | `be92c94baabb` |
| pivot_breakout {'stop_atr': 2.0, 'max_bars': 5, 'longs': True, 'shorts': False, 'pivot_left_right': 5} | H4 | 1x | 439 | 10,585.08 | 5.85 | 0.56 | 4.90 | 0.32 | 1.15 | 0.033 | 51.5 | 96.81 | 247.88 | 211.58 | 447.98 | `e31695b2bcfd` |
| pivot_breakout {'stop_atr': 2.0, 'max_bars': 5, 'longs': True, 'shorts': False, 'pivot_left_right': 5} | H4 | 2x | 441 | 9,586.00 | -4.14 | -0.42 | 7.70 | -0.22 | 0.90 | -0.023 | 46.7 | 180.04 | 463.30 | 383.15 | 840.93 | `7a33ac9a2e83` |

**Rastgele giriş (H1, 20 tohum, 1x maliyet):** getiri % min -15.1 / medyan -13.3 / maks -8.9; beklenti R min -0.222 / medyan -0.059 / maks -0.036; ortalama işlem sayısı 435; pozitif getirili tohum 0/20.

**Rastgele giriş (H1, 20 tohum, 2x maliyet):** getiri % min -15.1 / medyan -14.4 / maks -10.2; beklenti R min -0.377 / medyan -0.149 / maks -0.083; ortalama işlem sayısı 207; pozitif getirili tohum 0/20.

Çıkış nedenleri, MAE/MFE, uzun/kısa dağılımı ve atlanan girişler: `backtest_reference_dev.json`.
