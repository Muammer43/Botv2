# DATA INTAKE REPORT — EV Trading Labs XAUUSD arşivi

Sürüm 0.1.1 · 2026-12-05 · Ham veri depoya **konmadı** (yerelde, `data/raw/` altında tutulacak).

## 1. Arşiv

- Dosya: `evtradelabs-data-2026-12-05.zip` (15.5 MB), 34 dosya + `manifest.json`;
  path traversal / symlink yok. Manifest: `source: https://evtradelabs.com/data`,
  `license: "Free use with attribution to EV Trading Labs"`, `failed: []`.
- İçerik: `XAUUSD/M15/2010–2026.json.gz`, `XAUUSD/H1/2010–2026.json.gz`.
- Bar alanları: `ts` (epoch saniye, UTC, **bar açılış zamanı**), `o,h,l,c` (**bid**),
  `ao,ah,al,ac` (**ask**), `v` (birimi belgelenmemiş; kullanılmayacak).

## 2. Kalite denetimi (`tools/data_audit/evtradelabs_audit.py`, çıktı `evtradelabs_audit.json`)

| Kontrol | M15 | H1 |
|---|---|---|
| Bar sayısı | 402.056 | 100.576 |
| Aralık (UTC) | 2010-01-01 00:00 → **2026-12-01 23:45** | 2010-01-01 → 2026-12-01 23:00 |
| Eksik alan / sırasızlık / tekrar / zaman hizası hatası | 0 / 0 / 0 / 0 | 0 / 0 / 0 / 0 |
| Geçersiz bid OHLC / ask OHLC | 0 / 0 | 0 / 0 |
| Negatif spread (ask < bid) | 0 | 0 |
| Sıfır aralıklı bar | 10 | 0 |
| Kapanış spread'i (ask−bid) medyan / p95 / p99 / maks | 0.35 / 0.71 / 1.14 / 12.52 $ | 0.35 / 0.78 / 1.57 / 9.64 $ |
| Hafta sonu boşluğu / günlük bakım arası (NY 17:00) | 822 / 2954 | 821 / 2943 |
| Diğer boşluklar | 217 (toplam 4.853 saat) | 198 |
| Robust z > 20 hareket | 122 | 17 |

- **M15 → H1 toplaması teslim edilen H1 ile birebir aynı** (100.449 tam saatlik grupta 0 fark >1 sent).
  Yani H1 bağımsız bir kaynak değil, aynı akıştan türetilmiş → **yalnızca M15 saklanacak**, H1/H4
  türetilecek (tekrar saklama yok).
- "Diğer boşluklar": Noel, Yılbaşı, Paskalya (Kutsal Cuma) kapanışları ve ABD tatillerindeki erken
  kapanışlar (MLK, Presidents Day, Memorial Day, 4 Temmuz, Labor Day, Şükran Günü). Tatil dışı açıklanamayan boşluk
  örneklemi az; 2014'te 32 kısa boşluk var (V0.2 takvim kontrolüyle tek tek sınıflanacak).
- "Kapalı piyasa" bayrağı alan 398 bar: tamamı 2010–2011'de Pazar 17:00 NY saatine ait — o
  dönemde haftalık açılış 17:00'ydi. Veri hatası değil; takvimin tarihsel olması gerekiyor.
- Spread UTC 21–22'de (rollover) medyan 0.45 $'a çıkıyor; maliyet modeli saate göre spread
  için bu veriyi kullanabilir.

## 3. Twelve Data ile çapraz kontrol (`tools/data_audit/compare_twelvedata.py`, `twelvedata_crosscheck.json`)

| Dönem | Eşleşen bar | TD close − EV **mid** (medyan / p95 / maks) | Getiri korelasyonu |
|---|---|---|---|
| 2022-06-01 → 08-15, 1h | 1216 | 0.005 / 0.145 / 1.22 $ | **0.9992** |
| 2026-10-01 → 12-01, 1h | 1006 | 0.053 / 2.82 / 9.73 $ | 0.986 |
| 2026-03-23 09:00–13:00, 15m | 17 | −1.67 / 15.3 / 18.3 $ | 0.992 |
| 2026-01-29 14:00–16:30, 15m | 11 | 1.84 / 12.5 / 27.5 $ | 0.989 |

- Twelve Data fiyatı, EV **bid/ask ortalamasına (mid)** karşılık geliyor; spread bilgisi vermiyor.
- 2026'daki en büyük hareketler (23.03 11:00 M15 +%4.3; 29.01 15:00–15:15 ≈ −%6) **iki
  kaynakta da var** → gerçek piyasa olayları, veri hatası değil. Bu barlarda EV spread'i 2–3.8 $'a
  çıkıyor (normalin 3–10 katı).
- TD'nin piyasa açıkken EV'de karşılığı olmayan 40 barı = her gün NY 17:00 bakım saati
  (EV o saatte bar üretmiyor). TD'nin 442 kapalı-piyasa barı (hafta sonu) zaten filtrelenecek.
- Son dönemde iki kaynak arasındaki fark büyüyor (p95 2.8 $). Canlı veri (TD) ile geçmiş veri
  (EV) farklı akışlar olduğu için **sağlayıcı bağımlılığı** riski var; Data Intelligence Agent
  örtüşen dönemde farkı sürekli ölçecek.

## 4. Rejim özeti (`yearly_summary.txt`)

Fiyat 2010'da ~1.100 $, 2025 sonunda ~4.300 $, Ocak 2026'da zirve ~5.597 $, 2026-12-01 kapanış
3.594 $. **Medyan M15 bar aralığı 2017'de 0.93 $, 2025'te 4.45 $, 2026'da 8.25 $.** Dolar
cinsinden sabit parametreler (stop = 5 $ vb.) dönemler arasında anlamsız → feature'lar ve stoplar
fiyat/ATR ile normalize edilecek.

## 5. Veri bölünmesi önerisi (bar sayısına göre 60/20/20; kilitleme V0.2'de)

| Bölüm | Aralık (UTC) |
|---|---|
| Geliştirme | 2010-01-01 → 2020-02-13 |
| Doğrulama | 2020-02-13 → 2023-07-10 |
| Kilitli nihai test | 2023-07-10 → 2026-12-01 |
| Forward / ileriye dönük | 2026-12-02 → (Twelve Data + paper) |

Uyarı: kilitli test dönemi tarihsel olarak olağandışı bir yükseliş ve volatilite rejimini
(2024–2026) içeriyor; geliştirme dönemi ise düşük volatiliteli 2014–2019'u. Nihai test sonucu
bu rejim farkıyla birlikte yorumlanacak.

## 6. Karar

- **Geçmiş veri (2010-01-01 → 2026-12-01): EV Trading Labs M15, bid + ask.** Backtest gerçek
  geçmiş spread ile çalışabilir (long girişi ask, short girişi bid).
- **Güncel ve canlı veri (2026-12-02 →): Twelve Data.** TD mid fiyatından bid/ask, EV'den
  öğrenilen saat + volatilite bazlı spread modeliyle türetilir; bu model varsayımı raporlarda
  açıkça belirtilir.
- **Lisans:** "Free use with attribution to EV Trading Labs" → `THIRD_PARTY_NOTICES.md`'ye atıf
  eklendi; ham veri yeniden dağıtılmayacak (repo ve yedek ZIP'lerine konmaz).
