# Referans backtestler — geliştirme verisi (2010-01-01 → 2020-02-13)

Split kilidi `58312e73fdac3488` · sermaye 10,000 $ · maliyet varsayımları: {'commission_per_oz_side': 0.035, 'slippage_per_oz': 0.02, 'slippage_atr_fraction': 0.01, 'swap_long_rate': 0.055, 'swap_short_rate': 0.015, 'swap_triple_weekday': 2, 'spread_mult': 1.0, 'broker_leverage': 20.0, 'stop_out_level': 0.5} · risk: {'risk_per_trade': 0.005, 'max_open_risk': 0.015, 'daily_loss_limit': 0.02, 'weekly_loss_limit': 0.04, 'hard_drawdown_stop': 0.15, 'max_effective_leverage': 2.0}

**Bunlar motor doğrulama ve kıyas çalıştırmalarıdır, strateji adayı değildir.** Kırılım kuralı V0.3'te aynı veride gözlenen bir hipotezden türediği için buradaki sonucu bağımsız kanıt **değildir**.

| Strateji | TF | Maliyet | İşlem | Son özsermaye $ | Getiri % | CAGR % | Maks DD % | Sharpe | PF | Beklenti R | İsabet % | Komisyon $ | Slippage $ | Swap $ | Spread (tahmini) $ | Hash |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| buy_and_hold  | H4 | 1x | 1 | 7,398.33 | -26.02 | -2.93 | 70.10 | -0.03 | 0.00 | – | 0.0 | 0.63 | 0.91 | 6,857.67 | 4.36 | `19a8e4108c18` |
| buy_and_hold  | H4 | 2x | 1 | 165.90 | -98.34 | -33.32 | 98.90 | -0.35 | 0.00 | – | 0.0 | 1.26 | 1.69 | 11,457.59 | 7.65 | `e28838dd19cb` |
| buy_and_hold_spot_no_swap  | H4 | 1x | 1 | 14,256.00 | 42.56 | 3.57 | 44.64 | 0.28 | – | – | 100.0 | 0.63 | 0.91 | 0.00 | 4.36 | `2505fe1b336a` |
| pivot_breakout {'stop_atr': 2.0, 'max_bars': 5, 'longs': True, 'shorts': True, 'pivot_left_right': 5} | H1 | 1x | 391 | 8,517.90 | -14.82 | -1.57 | 15.01 | -0.75 | 0.71 | -0.086 | 43.2 | 146.09 | 248.11 | 58.87 | 1,028.53 | `118214a0a123` |
| pivot_breakout {'stop_atr': 2.0, 'max_bars': 5, 'longs': True, 'shorts': True, 'pivot_left_right': 5} | H1 | 2x | 161 | 8,505.84 | -14.94 | -1.59 | 15.10 | -1.19 | 0.42 | -0.218 | 32.3 | 110.88 | 196.43 | 34.51 | 777.85 | `801023f73981` |
| pivot_breakout {'stop_atr': 2.0, 'max_bars': 5, 'longs': True, 'shorts': True, 'pivot_left_right': 5} | H4 | 1x | 844 | 10,922.16 | 9.22 | 0.88 | 6.59 | 0.33 | 1.11 | 0.027 | 48.8 | 189.14 | 488.74 | 441.43 | 840.08 | `a67812bf282e` |
| pivot_breakout {'stop_atr': 2.0, 'max_bars': 5, 'longs': True, 'shorts': True, 'pivot_left_right': 5} | H4 | 2x | 843 | 9,104.01 | -8.96 | -0.92 | 12.57 | -0.32 | 0.89 | -0.024 | 44.5 | 334.60 | 868.89 | 774.19 | 1,506.10 | `c7da22b396b8` |
| pivot_breakout {'stop_atr': 2.0, 'max_bars': 5, 'longs': True, 'shorts': False, 'pivot_left_right': 5} | H4 | 1x | 439 | 10,440.05 | 4.40 | 0.43 | 5.24 | 0.24 | 1.11 | 0.026 | 51.5 | 96.04 | 246.24 | 345.45 | 445.06 | `bfbca5ce6fdf` |
| pivot_breakout {'stop_atr': 2.0, 'max_bars': 5, 'longs': True, 'shorts': False, 'pivot_left_right': 5} | H4 | 2x | 441 | 9,354.63 | -6.45 | -0.66 | 9.58 | -0.36 | 0.85 | -0.036 | 46.0 | 176.96 | 455.68 | 627.08 | 828.39 | `5fb427b7fb0a` |

**Rastgele giriş (H1, 20 tohum, 1x maliyet):** getiri % min -15.0 / medyan -13.3 / maks -9.0; beklenti R min -0.223 / medyan -0.062 / maks -0.040; ortalama işlem sayısı 420; pozitif getirili tohum 0/20.

**Rastgele giriş (H1, 20 tohum, 2x maliyet):** getiri % min -15.2 / medyan -14.4 / maks -10.3; beklenti R min -0.381 / medyan -0.159 / maks -0.089; ortalama işlem sayısı 193; pozitif getirili tohum 0/20.

Çıkış nedenleri, MAE/MFE, uzun/kısa dağılımı ve atlanan girişler: `backtest_reference_dev.json`.
