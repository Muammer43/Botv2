# V0.5 Strateji keşfi — geliştirme verisi (2010-01-01 → 2020-02-13)

Çalıştırma #1 · split kilidi `58312e73fdac3488` · mod **offline** (LLM yok) · tohum 0 · bütçe {'families': None, 'max_seconds': 900.0, 'max_trials': 200, 'per_template': 12} · süre 66.8 sn

**Bu sonuçlar örneklem içidir (in-sample).** Aynı veride çok sayıda deneme yapıldı; en iyi görünen aday seçim yanlılığı taşır. Geliştirme taramasını geçmek doğrulama değildir; doğrulama verisi bu aşamada açılmadı.

## Sayılar

- Yeni deneme (kalıcı deneme kaydına yazıldı): **163**; tekrar (aynı mantık hash'i, sayılmadı): 0; DSL reddi: 0; hata: 0; bütçe dışında kalan: 0
- Deneme kaydı toplamı (tüm çalıştırmalar, geriye dönük V0.4 kayıtları dahil): {'discovery_runs': 1, 'failed_ideas': 163, 'independent_ideas': 20, 'strategies': 163, 'trials_development': 166, 'trials_total': 166}
- 1x maliyette pozitif getirili: 42/163; 2x maliyette pozitif: 10/163
- **Geliştirme taramasını geçen: 0/163** (eşikler: {'cost_stress_mult': 2.0, 'dsr_min': 0.95, 'expectancy_r_min': 0.15, 'max_drawdown_pct_max': 15.0, 'min_trades': 50, 'profit_factor_min': 1.3, 'sharpe_min': 1.0, 'walk_forward_positive_min': 0.7})

- Beklenti R (1x) dağılımı: min -0.444 · medyan -0.062 · maks 0.352 (V0.4 rastgele giriş medyanı ≈ −0,06R)

## Araştırma aileleri

| Aile | Ad | Durum | Şablon | Deneme | 1x pozitif | Taramayı geçen | En iyi beklenti R (1x) |
|---|---|---|---|---|---|---|---|
| A | Failed Auction | etkin | A1, A2 | 20 | 0 | 0 | -0.021 |
| B | Volatility Compression | etkin | B1, B2 | 20 | 17 | 0 | 0.352 |
| C | Liquidity Sweep | etkin | C1, C2 | 16 | 0 | 0 | -0.061 |
| D | Regime Transition | etkin | D1, D2 | 16 | 4 | 0 | 0.198 |
| E | Return Persistence | etkin | E1, E2 | 24 | 8 | 0 | 0.127 |
| F | Statistical Dislocation | etkin | F1, F2 | 16 | 0 | 0 | -0.030 |
| G | Session Intelligence | etkin | G1, G2, G3, G4 | 28 | 2 | 0 | 0.048 |
| H | Conditional Probability | etkin | H1, H2 | 11 | 3 | 0 | 0.037 |
| I | Intermarket Divergence | devre dışı | – | 0 | 0 | 0 | – |
| J | Adaptive Holding Period | etkin | J1, J2 | 12 | 8 | 0 | 0.086 |
| K | Market Microstructure | devre dışı | – | 0 | 0 | 0 | – |
| L | Meta-Strategy | devre dışı | – | 0 | 0 | 0 | – |

- **I devre dışı:** Gümüş, dolar endeksi ve reel faiz serileri veri deposunda yok; FRED DFF yalnızca finansman maliyeti için kullanılıyor. Etkinleştirmek için yayın tarihli (point-in-time) veri ve revizyon takibi gerekir.
- **K devre dışı:** Tick, işlem akışı veya emir defteri verisi yok (EV yalnızca bid/ask OHLC mumları sağlıyor). Kural gereği devre dışı.
- **L devre dışı:** Doğrulanmış temel strateji yok (doğrulama V0.6). Meta-strateji ancak doğrulanmış stratejilerin doğrulama sonuçlarıyla, final teste sızmadan kurulabilir.

## Şablon bazında (her şablon = bir fikir; parametre varyantları bağımsız keşif sayılmaz)

| Şablon | Başlık | TF | Deneme | İşlem (medyan) | Beklenti R medyan / en iyi | PF en iyi | 2x pozitif | Geçen | Gelişt. verisinden türetildi |
|---|---|---|---|---|---|---|---|---|---|
| A1 | Başarısız kırılım (fitil) dönüşü | H1,H4 | 12 | 436 | -0.079 / -0.047 | 0.86 | 0/12 | 0 | hayır |
| A2 | Aralık dışı kapanış sonrası aralığa dönüş | H1,H4 | 8 | 480 | -0.060 / -0.021 | 0.93 | 0/8 | 0 | hayır |
| B1 | Sıkışma sonrası kırılım | H1,H4 | 12 | 240 | 0.036 / 0.352 | 2.25 | 4/12 | 0 | hayır |
| B2 | Sıkışma kırılımı, trend filtresiyle | H1,H4 | 8 | 301 | 0.040 / 0.086 | 1.28 | 1/8 | 0 | hayır |
| C1 | Önceki gün seviyesinin süpürülüp geri alınması | H1 | 8 | 275 | -0.125 / -0.075 | 0.78 | 0/8 | 0 | hayır |
| C2 | Onaylı swing seviyesinin süpürülmesi | H1,H4 | 8 | 304 | -0.116 / -0.061 | 0.87 | 0/8 | 0 | hayır |
| D1 | Yataydan trende geçiş | H1,H4 | 8 | 184 | -0.017 / 0.198 | 1.37 | 1/8 | 0 | hayır |
| D2 | Trend yönü değişimi (hızlı/yavaş EMA) | H1,H4 | 8 | 117 | -0.043 / 0.092 | 1.17 | 0/8 | 0 | hayır |
| E1 | Ardışık kapanış serisi sonrası dönüş | H1,H4 | 12 | 380 | -0.066 / -0.042 | 0.87 | 0/12 | 0 | hayır |
| E2 | Büyük hareket sonrası devam | H1,H4 | 12 | 478 | 0.006 / 0.127 | 1.31 | 3/12 | 0 | hayır |
| F1 | Z-skor sapması, yatay rejimde ortalamaya dönüş | H1,H4 | 8 | 184 | -0.132 / -0.030 | 0.92 | 0/8 | 0 | hayır |
| F2 | Kısa RSI uç değeri | H1,H4 | 8 | 534 | -0.063 / -0.042 | 0.84 | 0/8 | 0 | hayır |
| G1 | Asya aralığının Londra'da kırılması | H1 | 8 | 140 | -0.230 / -0.131 | 0.70 | 0/8 | 0 | hayır |
| G2 | Asya aralığı süpürmesi Londra'da | H1 | 8 | 320 | -0.164 / -0.061 | 0.86 | 0/8 | 0 | hayır |
| G3 | New York sabahı gün yönünde devam | H1 | 8 | 331 | -0.084 / -0.062 | 0.82 | 0/8 | 0 | hayır |
| G4 | Cuma long (V0.3 gözlemi) | H1 | 4 | 514 | 0.010 / 0.048 | 1.12 | 0/4 | 0 | evet |
| H1 | Güçlü mum sonrası koşullu getiri | H1 | 10 | 721 | -0.038 / 0.037 | 1.07 | 0/10 | 0 | hayır |
| H2 | H4 onaylı pivot yukarı kırılımı (V0.3 ön-kayıtlı hipotez) | H4 | 1 | 439 | 0.033 / 0.033 | 1.15 | 0/1 | 0 | evet |
| J1 | Koşul sürdükçe tut (ortalama üstü trend) | H1,H4 | 4 | 209 | 0.011 / 0.086 | 1.50 | 1/4 | 0 | hayır |
| J2 | Kanal kırılımı, iz süren kanal çıkışı | H1,H4 | 8 | 617 | 0.011 / 0.038 | 1.12 | 0/8 | 0 | hayır |

## En yüksek beklentili 15 deneme (seçim yanlılığı uyarısı: bunlar 'en iyi görünen'lerdir)

| Strateji | Şablon | TF | Parametreler | İşlem | Getiri % | Maks DD % | Sharpe | PF | Beklenti R | 2x getiri % | Tarama |
|---|---|---|---|---|---|---|---|---|---|---|---|
| `S-d56abc5426e1` | B1 | H4 | {'hold': 10, 'm': 100, 'n': 20, 'q': 0.7, 'stop': 2.0, 'target': None} | 47 | 8.10 | 1.40 | 0.59 | 2.25 | 0.352 | 5.83 | işlem sayısı 47 < 50; Sharpe 0.59 <= 1.0 |
| `S-166168104397` | B1 | H4 | {'hold': 10, 'm': 100, 'n': 20, 'q': 0.7, 'stop': 2.0, 'target': 4.0} | 47 | 7.19 | 1.40 | 0.66 | 2.19 | 0.333 | 5.23 | işlem sayısı 47 < 50; Sharpe 0.66 <= 1.0 |
| `S-405fe0a6e807` | B1 | H4 | {'hold': 10, 'm': 100, 'n': 10, 'q': 0.7, 'stop': 2.0, 'target': 4.0} | 72 | 8.83 | 2.17 | 0.66 | 1.96 | 0.271 | 6.33 | Sharpe 0.66 <= 1.0 |
| `S-3a7b26d73cf9` | B1 | H4 | {'hold': 30, 'm': 100, 'n': 10, 'q': 0.7, 'stop': 2.0, 'target': 4.0} | 66 | 5.72 | 3.38 | 0.35 | 1.39 | 0.209 | 3.56 | Sharpe 0.35 <= 1.0 |
| `S-0f8b369f4ed7` | D1 | H1 | {'hi': 0.5, 'hold': 30, 'lo': 0.2, 'n': 20, 'stop': 2.0, 'target': None} | 197 | 17.98 | 8.45 | 0.52 | 1.37 | 0.198 | 11.15 | Sharpe 0.52 <= 1.0 |
| `S-f90bad5dd282` | E2 | H4 | {'hold': 20, 'n': 4, 'stop': 2.0, 'target': None, 'z': 3.0} | 98 | 4.30 | 2.21 | 0.27 | 1.31 | 0.127 | 2.17 | beklenti 0.127R < 0.15R; Sharpe 0.27 <= 1.0 |
| `S-94df4207e1cc` | E2 | H4 | {'hold': 20, 'n': 1, 'stop': 2.0, 'target': None, 'z': 3.0} | 222 | 9.52 | 3.35 | 0.37 | 1.24 | 0.104 | 4.38 | PF 1.24 < 1.3; beklenti 0.104R < 0.15R |
| `S-b1e4cef34742` | E2 | H1 | {'hold': 20, 'n': 4, 'stop': 2.0, 'target': None, 'z': 3.0} | 480 | 21.79 | 6.24 | 0.56 | 1.25 | 0.094 | 4.68 | PF 1.25 < 1.3; beklenti 0.094R < 0.15R |
| `S-2e3c3d23d163` | D2 | H4 | {'e': 0.3, 'f': 10, 'hold': 60, 's': 50, 'stop': 2.5, 'target': None} | 93 | 3.19 | 3.52 | 0.16 | 1.17 | 0.092 | -1.53 | PF 1.17 < 1.3; beklenti 0.092R < 0.15R |
| `S-cb58617f7b53` | J1 | H4 | {'e': 0.3, 'hold': 200, 'n': 100, 'stop': 3.0, 'target': None} | 119 | 6.28 | 3.77 | 0.33 | 1.50 | 0.086 | 3.24 | beklenti 0.086R < 0.15R; Sharpe 0.33 <= 1.0 |
| `S-26dc7c6ca4cb` | B2 | H1 | {'hold': 30, 'q': 0.8, 'stop': 2.0, 't': 200, 'target': None} | 466 | 18.84 | 13.45 | 0.36 | 1.13 | 0.086 | -2.85 | PF 1.13 < 1.3; beklenti 0.086R < 0.15R |
| `S-08d50f38ddaa` | B2 | H4 | {'hold': 10, 'q': 0.8, 'stop': 2.0, 't': 200, 'target': None} | 119 | 4.95 | 4.03 | 0.29 | 1.28 | 0.085 | 1.18 | PF 1.28 < 1.3; beklenti 0.085R < 0.15R |
| `S-a9c863abbf9b` | E2 | H1 | {'hold': 20, 'n': 1, 'stop': 2.0, 'target': None, 'z': 3.0} | 850 | 26.91 | 7.29 | 0.50 | 1.15 | 0.069 | -4.73 | PF 1.15 < 1.3; beklenti 0.069R < 0.15R |
| `S-be1c1a276e78` | B2 | H4 | {'hold': 10, 'q': 0.8, 'stop': 2.0, 't': 100, 'target': None} | 136 | 4.50 | 3.31 | 0.26 | 1.21 | 0.066 | -0.42 | PF 1.21 < 1.3; beklenti 0.066R < 0.15R |
| `S-0cce718662ed` | B2 | H4 | {'hold': 30, 'q': 0.8, 'stop': 2.0, 't': 200, 'target': None} | 101 | 2.05 | 6.66 | 0.10 | 1.08 | 0.050 | -1.92 | PF 1.08 < 1.3; beklenti 0.05R < 0.15R |

## Ret nedenleri (bir deneme birden çok nedenle reddedilebilir)

- Sharpe ≤ 1.0: 163
- beklenti < 0.15R: 158
- PF < 1.3: 156
- 2x maliyette pozitif değil: 153
- %15 sert düşüş kuralıyla durdu: 96
- maks DD ≥ %15.0: 96
- işlem sayısı < 50: 8

Tüm denemeler, DNA'lar ve metrikler: `discovery_dev.json` ve `var/research.db` (`strategies`, `trial_ledger`, `trial_results`, `failed_ideas`).
