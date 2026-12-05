# DEVELOPMENT_ROADMAP

Her aşama: bağımsız teslim, gerçek test çıktısı, sürüm etiketi, ZIP paketi, kullanıcı onayı
olmadan sonraki aşamaya geçilmez. "Çıkış kriteri" karşılanmazsa aşama başarısız raporlanır.

| Sürüm | Kapsam | Çıkış kriterleri (ölçülebilir) | Bağımlılık |
|---|---|---|---|
| **V0.1 ✔** | Kaynak incelemesi, mimari, uyumluluk probu, prototipler | 7+ belge; kaynak testleri çalıştırıldı; prototip testleri geçti; Termux probu hazır | – |
| **V0.2** Data Intelligence Foundation ✅ (0.2.0 — sonuçlar `reports/v0.2/V0.2_TEST_REPORT.md`) | EV Trading Labs arşiv içe aktarıcı (bid+ask M15, 2010→2026-12-01), Twelve Data sağlayıcı (2026-12-02→; sayfalama, rate limit, retry, tamamlanmamış mum filtresi, mid→bid/ask spread modeli), CSV içe aktarma, doğrulama (reddet+kaydet), piyasa takvimi (DST, tatil, indicative), 15m kanonik + 1h/4h türetme, SQLite şema+migration+yedek/geri yükleme, `data_split.lock.json` | EV verisi (402.056 M15 bar) içe aktarıldı ve parmak izi kaydedildi; TD ile 2026-12-02→son final mum tamamlandı; örtüşme dönemi EV–TD fark raporu; kalite raporu (boşluk, indicative, tekrar, OHLC hatası sayıları); sağlayıcı 1h ile türetilmiş 1h karşılaştırması; geri yükleme testi; split dosyası commitlendi | Twelve Data anahtarı |
| **V0.3** Quantitative Market Research ✅ (0.3.0 — `reports/v0.3/V0.3_TEST_REPORT.md`) | Koşullu getiri dağılımları (1/3/5/10/20 bar), otokorelasyon, VR, volatilite kümelenmesi, seans davranışı (Asya/Londra/NY, DST'li), rejim ölçümü (belirsiz sınıflı), onaylı pivot/kırılım olay istatistikleri — **yalnızca geliştirme verisinde** | Her bulgu: etki büyüklüğü, güven aralığı, n, maliyet sonrası değer; grafikler gerçek veriden; kârlı strateji iddiası yok | V0.2 |
| **V0.4** Backtest Core ✅ (0.4.0 — `reports/v0.4/V0.4_TEST_REPORT.md`) | Tek strateji çekirdeği, olay sıralı motor, XAU maliyet modeli (spread/komisyon/slippage/swap), teminat/kaldıraç, boyutlandırma, işlem listesi, MAE/MFE, metrikler; referans stratejiler (al-tut, rastgele giriş, basit kırılım) | §12 zorunlu testlerin hepsi geçer; aynı girdi → aynı hash; yapay senaryolar yalnızca doğruluk testi | V0.2 |
| **V0.5** Strategy Discovery ✅ (0.5.0 — `reports/v0.5/V0.5_TEST_REPORT.md`) | DSL (ATSA uyarlaması), Strategy DNA, araştırma aileleri A–L şablonları, bütçeli döngü, deneme kaydı, başarısız arşiv, offline mod | Her aday hipotez+gerekçe+kural içerir; deneme sayısı kalıcı; validation/test verisine erişim girişimi testte exception | V0.3, V0.4 |
| **V0.6** Robustness & Selection | Walk-forward (purge/embargo), stres (2×/3× maliyet, gecikme, emir kaçırma), block bootstrap Monte Carlo, parametre hassasiyeti, DSR (toplam deneme), gate, kilitli nihai test (tek seferlik) | Gate sonuçları ve nihai test sonucu raporlandı — **başarısızsa başarısız olarak** | V0.5 |
| **V0.7** Agent Orchestration | 13 ajanın ortak arayüzü, orkestratör, adversarial ajan, hafıza, kanıt zinciri, opsiyonel LLM gateway (bütçe/timeout/circuit breaker) | LLM kapalıyken tüm akış çalışır; LLM sayısal iddiaları kanıta bağlı; bütçe aşımında güvenli durma testi | V0.6 |
| **V0.8** Paper Execution | Gerçek zamanlı bar-kapanışı tetikleyici, paper broker, kalıcı hesap, hash zincirli karar kaydı, Risk Guardian veto, kill switch, yeniden başlatma kurtarma | Senaryo testleri: veri gecikmesi, API hatası, aynı sinyal tekrar, süreç öldürme ortasında yeniden başlatma, DD stop-out — hepsi geçer | V0.6 (onaylı strateji yoksa sistem bekler) |
| **V0.9** Professional Web Terminal | Starlette API + Türkçe mobil-öncelikli frontend (19.1–19.10 modülleri), koyu/açık tema, gerçek backend verisi, auth | Mobil ekran (360×800) gerçek tarayıcı testi, sayfa yükleme ölçümü, sahte veri yok denetimi | V0.8 |
| **V0.95** Adaptive Research & Forward Test | Champion–Challenger, shadow hesaplar, bozulma tespiti (beklenen vs gerçekleşen), forward test merkezi | Shadow hesap ayrımı testi; kullanıcı onayı olmadan champion değişmez | V0.9 |
| **V1.0** Stabilization | Termux cihaz testi, bellek/CPU ölçümü, uzun süreli çalışma (gerçek süre raporlanır), bağlantı kopma, DB bütünlük, güvenlik denetimi | Tüm sonuçlar gerçek ölçümle; ölçülmeyen iddia yok | Hepsi |

## Açık riskler

1. **Kârlı strateji bulunamayabilir.** Bu meşru bir sonuçtur; sistem işlem açmadan bekler.
2. **Geçmiş ve canlı veri farklı akışlar:** Geçmiş EV (bid/ask), canlı Twelve Data (mid, spread
   yok). 2026 sonunda iki akışın farkı p95 ≈ 2.8 $; spread canlıda modellenecek. Twelve Data
   basic plan 8/dk, 800/gün.
3. **Kilitli test dönemi** (2023-07 → 2026-12) olağandışı yükseliş ve volatiliteye (M15 medyan aralık 2017: 0.93 $, 2026: 8.25 $) denk geliyor → rejim bağımlılığı;
   raporda açıkça gösterilecek.
4. **Termux performansı** ölçülmedi; araştırma bütçesi cihaz ölçümüne göre ayarlanacak.
5. **Minimum lot / kaldıraç çelişkisi** (ARCHITECTURE §6) kullanıcı kararı gerektiriyor.
6. Vibe-Trading arşivi eksik.
