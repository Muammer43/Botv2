# ARCHITECTURE — QUANT AGENT X1 PROFESSIONAL

Sürüm 0.1.0 (tasarım). Bu belge V0.2–V1.0 boyunca uygulanacak mimariyi tanımlar. Henüz
uygulanmış production modülü yoktur; yalnızca `prototypes/` altındaki V0.1 prototipleri vardır.

## 1. Tasarım ilkeleri

1. **Üç katman, tek yönlü yetki:** Araştırma → (aday) → Doğrulama → (onaylı, sürümlü strateji +
   kullanıcı onayı) → İşlem. Araştırma katmanı işlem katmanının hiçbir tablosuna yazamaz.
2. **Deterministik çekirdek:** Hesaplama, backtest, risk ve emir yürütme saf Python (+opsiyonel
   NumPy) fonksiyonlarıdır; LLM paketlerini import edemez (FinRobot "leaf layer" kuralı; import
   testiyle zorlanır).
3. **Bağımlılık hafifliği:** Çekirdek yalnızca stdlib ile çalışabilmeli (Termux). Hızlandırıcılar
   opsiyoneldir ve sonuç eşitliği testlerle korunur.
4. **Reddet, onarma:** Hatalı veri sessizce düzeltilmez; reddedilir, kaydedilir, gerekirse işlem durur.
5. **Nihai test izolasyonu:** Kilitli test verisine erişim tek bir kod yolundan, kayıtlı ve
   strateji başına bir kez.
6. **Tekrarlanabilirlik:** Her backtest çıktısı `(veri parmak izi, strateji DNA hash, motor
   sürümü, maliyet modeli, seed)` ile yeniden üretilebilir.
7. **Görünür belirsizlik:** Hesaplanmamış metrik "Test bekleniyor"; kalibre edilmemiş puan
   olasılık gibi gösterilmez.

## 2. Süreç modeli (Termux için)

```
                      ┌─────────────────────────────┐
  Twelve Data / CSV → │ P1  qax-trader  (öncelikli) │  wake-lock, nice 0
                      │  data sync → clock → strategy core → Risk Guardian → paper broker │
                      └──────────────┬──────────────┘
                                     │ SQLite (WAL)  market.db · trading.db · research.db
  Tarayıcı (localhost) ⇄ ┌──────────┴──────────┐
                         │ P2  qax-web (Starlette/uvicorn, 127.0.0.1) │  okur + komut kuyruğuna yazar
                         └──────────┬──────────┘
                      ┌──────────────┴──────────────┐
                      │ P3  qax-research (nice 10)  │  iş kuyruğu, parça parça, iptal edilebilir
                      │  araştırma, backtest, doğrulama, opsiyonel LLM │
                      └─────────────────────────────┘
```

- **Yalnızca 3 süreç** (Android phantom-process sınırı). P3 çoklu işlem havuzu kullanmaz;
  işler küçük parçalara bölünür, her parça arasında iptal bayrağı ve bellek kontrol edilir.
- P3'ün kaynak sınırları: `os.nice(10)`, yapılandırılabilir `max_rss_mb` (aşılırsa iş askıya
  alınır), aynı anda tek ağır iş. P1, P3 çökse de çalışmaya devam eder.
- P2 asla emir vermez: kullanıcı komutları (`kill_switch`, `pause`, `approve_champion`,
  `reset_account`) `commands` tablosuna yazılır; P1 her döngüde okur, doğrular, uygular, sonucu yazar.
- Süreç denetimi: `scripts/start.sh|stop.sh|status.sh` (pid dosyaları) ve opsiyonel
  `termux-services` (runit) servis tanımları.

## 3. Veritabanları (SQLite, WAL)

Yazma çakışmasını azaltmak için **3 dosya**, her birinin tek yazıcı süreci var:

| Dosya | Yazıcı | Tablolar |
|---|---|---|
| `market.db` | P1 | `bars`, `bar_quality`, `provider_fetch_log`, `market_calendar`, `macro_series` |
| `trading.db` | P1 (P2 yalnızca `commands`) | `paper_accounts`, `orders`, `positions`, `trades`, `risk_events`, `decisions` (hash zinciri), `active_strategy`, `forward_tests`, `commands`, `system_events`, `config_changes` |
| `research.db` | P3 | `hypotheses`, `strategies`, `strategy_versions`, `backtest_runs`, `validation_results`, `trial_ledger` (kalıcı deneme sayacı), `stop_autopsies`, `agent_decisions`, `research_memory`, `final_test_access_log` |

- Zaman damgaları: `INTEGER` epoch ms **UTC**. Gösterim katmanında Europe/Istanbul.
- `bars` birincil anahtar `(symbol, timeframe, ts_open)`; `ts_close`, `source`, `fetched_at`,
  `status` (`final` / `forming` / `indicative` / `rejected`), fiyatlar `REAL`.
- **Tekrar saklama yok:** Kanonik veri 15m bid+ask (`bars` tablosunda `bo,bh,bl,bc,ao,ah,al,ac`).
  1h/4h, belgelenmiş çapa (UTC 00:00) ile deterministik olarak türetilir (EV H1 dosyasının M15
  toplamıyla birebir aynı olduğu doğrulandı); sağlayıcının kendi 1h verisi yalnızca çapraz
  doğrulama için örneklenir. Feature'lar diske yazılmaz; süreç içi önbellek.
- Migration: `database/migrations/NNNN_*.sql` + `schema_version` tablosu; her migration test edilir.
- Yedekleme: SQLite `backup` API ile tutarlı anlık kopya → `backups/YYYYMMDD/`; geri yükleme testi
  otomatik. Ham piyasa verisi isteğe bağlı (yeniden indirilebilir, lisans kısıtı).
- Karar kaydı: `decisions.prev_hash` + `hash = sha256(prev_hash || canonical_json(row))`
  (ai-hedge-fund ledger fikri). Doğrulama komutu zinciri baştan sona kontrol eder.

## 3a. Veri kaynakları (v0.1.1 kararı)

| Dönem | Kaynak | Fiyat tabanı | Not |
|---|---|---|---|
| 2010-01-01 → 2026-12-01 | EV Trading Labs M15 (kullanıcı arşivi) | **bid + ask OHLC** | Ana geçmiş kaynak; gerçek spread geçmişi |
| 2026-12-02 → canlı | Twelve Data 15min | mid (spread yok) | bid/ask = mid ± modellenmiş yarım spread (EV'den saat+volatilite bazlı) |
| İsteğe bağlı | EV arşivinin yeni sürümleri | bid + ask | Kullanıcı yeni arşiv verirse TD verisinin yerini alır, fark raporlanır |

Backtest dolum kuralı: long giriş/short çıkış **ask**, short giriş/long çıkış **bid** üzerinden;
stop/hedef tetiklemesi ilgili tarafın high/low'u ile. TD dönemi için aynı kural modellenmiş
bid/ask ile uygulanır ve raporlarda "modellenmiş spread" olarak işaretlenir.

## 3b. Uygulama düzeni (v0.2.0)

V0.1 taslağındaki modül adları tek bir `qax/` Python paketi altında toplandı (sapma; işlev aynı):

| Paket | İçerik |
|---|---|
| `qax/core` | config (TOML, doğrulamalı), timeutil (UTC ms), secrets (.env), logging (redaksiyon), errors |
| `qax/database` | bağlantı (WAL), ileri-yönlü checksum'lı migration, yedek/geri yükleme |
| `qax/data` | Bar, doğrulama, takvim, MarketStore (tek yazar), resample, clock, spread modeli, split kilidi/DataView, kalite raporu, çapraz kontrol, senkron |
| `qax/data/providers` | `evtradelabs` (zip/klasör, güvenli okuma), `twelvedata` (stdlib istemci), `csv_provider` |
| `qax/indicators` | SMA/EMA/RSI/ATR (akış + toplu), onaylı pivotlar (V0.1 prototiplerinden) |
| `qax/research` | istatistik çekirdeği, geliştirme-fazı çerçevesi, analizler, bulgu kaydı (`research.db`), rapor + SVG |
| `qax/backtest` | fiyat serisi, nedensel özellikler, maliyet modeli, faiz tablosu (`rates.py`, FRED as-of), olay sıralı motor + risk koruyucu, strateji arayüzü, metrikler, referans koşucu |
| `qax/dsl` | (v0.5) beyaz listeli, tip denetimli, nedensel ifade dili (`expr.py`), Strategy DNA + mantık/içerik hash (`dna.py`), DNA → motor stratejisi (`strategy.py`) |
| `qax/discovery` | (v0.5) araştırma aileleri A–L şablonları (`families.py`), offline üretici, bütçeli döngü + geliştirme taraması (`loop.py`), kalıcı deneme kaydı (`ledger.py`), rapor |
| `main.py` | CLI: init-db, import-evtl, sync-td, crosscheck-td, fit-spread, quality-report, split-lock/verify, backup/restore, status, research, sync-fred, backtest-ref, discover, ledger |

`bars` tablosu tek satırda bid OHLC (`bo..bc`), ask OHLC (`ao..ac`) veya mid OHLC (`mo..mc`) tutar;
`basis` sütunu hangisinin dolu olduğunu CHECK kısıtıyla zorlar. Birincil anahtar (symbol, tf, ts).

## 4. Zaman, mum ve piyasa takvimi

- **Mum durumu:** Bir mum yalnızca `now_utc >= ts_close + provider_grace` olduğunda `final`.
  V0.1 ölçümü: Twelve Data hâlâ oluşan mumu döndürüyor → bu filtre zorunlu.
- **Takvim tarihseldir:** EV verisinde 2010–2011'de haftalık açılış NY 17:00, sonrasında 18:00.
- **XAU/USD işlem haftası:** Pazar ~22:00/23:00 UTC açılış → Cuma ~21:00/22:00 UTC kapanış,
  her gün New York 17:00–18:00 bakım arası (UTC karşılığı DST'ye göre değişir). Takvim New York
  saatine göre tanımlanıp UTC'ye `zoneinfo` ile çevrilir; tatiller ve erken kapanışlar
  `market_calendar` tablosunda.
- **Gösterge (indicative) mumlar:** Kapalı piyasa saatinde gelen mumlar `indicative` olarak
  işaretlenir; feature/backtest/işlem hesaplarına girmez. (V0.1 ölçümü: son hafta sonları
  ~0.22 $ aralıklı kesintisiz mumlar.)
- **Üst zaman dilimi:** Bir 1h/4h değeri, o üst mumun `ts_close`'undan **sonraki** ilk alt mum
  kapanışında kullanılabilir hale gelir (TradingView `[1] + lookahead_on` eşdeğeri).
- **Pivotlar:** `pivot_index` ve `confirmed_index` ayrı saklanır; kurallar yalnızca
  `confirmed_index`'i görür (prototip + test: `prototypes/qax_proto/pivots.py`).

## 5. Katmanlar ve modüller

```
quant-agent-x1/
  core/         sabitler, zaman, hata türleri, logging (anahtar maskeleme), secrets, config yükleyici
  config/       default.toml, limits (tek yerde), data_split.lock.json
  data/         providers/{twelvedata,csv,fred,webhook}, validate.py, calendar.py, clock.py, resample.py, sync.py
  features/     indicators.py (saf Python + NumPy yolu), backends/talib_backend.py, structure.py, mtf.py, session.py
  research/     stats.py (koşullu dağılımlar, otokorelasyon, VR, Hurst, anlamlılık), events.py, families/ (A–L)
  dsl/          expr.py (whitelist AST), strategy_dna.py (sürümlü DNA, içerik hash)
  discovery/    loop.py (bütçeli araştırma döngüsü), offline_generator.py, dedupe.py
  backtest/     engine.py (olay sıralı bar motoru), costs.py, instruments.py, fills.py, portfolio.py
  validation/   splits.py (kilitli bölünme), walk_forward.py, purge.py, stats.py (PSR/DSR), gate.py,
                stress.py, monte_carlo.py (block bootstrap), final_test.py (tek giriş noktası)
  strategies/   onaylı strateji sürümleri (JSON DNA) — yalnızca doğrulama katmanı yazar
  risk/         guardian.py (veto), sizing.py, limits.py, kill_switch.py
  execution/    scheduler.py (bar kapanışı tetikleyici, idempotent), order_manager.py
  paper/        broker_sim.py, account.py, ledger.py, recovery.py
  agents/       base.py (ortak arayüz) + 13 ajan (bkz. §9)
  llm/          gateway.py (bütçe, timeout, retry, circuit breaker), providers/ (HTTP, SDK'sız), parse.py
  memory/       research_memory.py, settlement.py
  database/     connection.py, migrations/, backup.py
  api/          app.py (Starlette), routes/, auth.py, webhook.py (opsiyonel)
  frontend/     statik derlenmiş dosyalar (Türkçe, mobil öncelikli)
  monitoring/   health.py, metrics.py
  scripts/      install_termux.sh, start/stop/status/logs/backup.sh
  tests/        unit / property / integration / regression
```

## 6. Enstrüman ve maliyet modeli (XAU/USD)

- Fiyat: USD / troy ons. Birim: **ons (oz)**. 1 standart lot = 100 oz (yapılandırılabilir).
- PnL = `(çıkış − giriş) × oz × yön`; long/short simetrisi testle korunur.
- Maliyet bileşenleri ayrı ayrı hesaplanır ve raporlanır: **spread** (fiyat biriminde, seansa
  ve saate göre tablo; hafta açılışı/haber saatlerinde genişleme), **komisyon** (lot başı),
  **slippage** (sabit + ATR oranı), **swap** (gece taşıma, Çarşamba ×3, long/short ayrı oran).
- Teminat: `notional / leverage_broker`; efektif kaldıraç = toplam notional / equity.
- **Sermaye kararı (v0.2.0, kullanıcı):** başlangıç sermayesi **10.000 $**. Altın ≈ 3.790 $/oz ile
  2× efektif kaldıraç → en fazla ~20.000 $ notional ≈ **5,3 oz**; %0,5 risk = **50 $**. 1 oz adım
  (0.01 lot) ile gerçekçi boyutlama mümkün; V0.1'deki "minimum lot risk kuralını ihlal eder"
  çatışması bu kararla çözüldü. Boyut kuralı yine her zaman **aşağı yuvarlar**; minimum birim
  risk bütçesini aşıyorsa işlem **açılmaz**. (`config/default.toml` → `[account]`, `[instrument.XAUUSD]`.)
- **Spread kaynağı:** geçmişte gerçek bid/ask (EV); canlı dönemde Twelve Data yalnızca mid verdiği
  için UTC saatine göre spread modeli (son 365 gün, medyan ve %90 kantil; paper dolumlarında
  varsayılan muhafazakâr %90). Bkz. `qax/data/spread_model.py`.

## 7. Backtest motoru (tek çekirdek, backtest = paper)

- `StrategyCore.on_bar_close(features_t) -> Intent` saf fonksiyondur; backtest ve paper motoru
  aynı çekirdeği çağırır.
- Yürütme: sinyal mum kapanışında → piyasa emri **sonraki mum açılışında** (+spread/2 +slippage).
- Stop/hedef: mum içi sıra bilinmiyorsa iyimser varsayım yok; aynı mumda ikisi birden → stop.
  Stop ötesine gap → açılış fiyatından (kötü) dolum. Limit emirleri fiyat **içinden geçerse**
  dolar (dokunma yetmez).
- Dönem sonu açık pozisyon son kapanışta **maliyetli** kapatılır ve raporda ayrı gösterilir.
- **v0.4.0 uygulama kararları:** strateji yalnızca `Context` üzerinden geçmişi okur (negatif gecikme →
  `LookAheadError`), boyutlandırmaz, G/Ç yapmaz; stop/hedef dolum fiyatına göre mesafe olarak verilir;
  tek pozisyon, ters sinyal önce kapatır; swap 17:00 NY rollover başına (Çarşamba ×3); broker
  stop-out (özsermaye < kullanılan teminatın %50'si) her şeye uygulanır; al-tut **kıyası** risk
  koruyucusundan muaftır (ölçüt, işlem değildir). Maliyet varsayımları `config/default.toml [costs]`.
- **v0.5.0 swap kararı (kullanıcı onayı: "Çöz ve başla"):** varsayılan `swap_model = "rate_plus_markup"`:
  her rollover gecesi için FRED DFF'nin o geceden **önceki** son değeri r (as-of, 10 günden eskiyse
  hata — faiz uydurulmaz); long `r + %2,5`, short `%1,5 − r`, sıfırın altı alacak yazılmaz
  (`swap_allow_credit = false`, muhafazakâr). Altın kira oranı (lease) yok sayılır. 2× stres yalnızca
  ödemeleri büyütür. Sabit oran modeli (`fixed`) ve finansmansız (`none`) seçenek olarak durur;
  dataclass varsayılanı `fixed` kaldı → V0.4 regresyon hash'i değişmedi.
- **v0.5.0 DSL kararları:** kurallar Python ifade sözdiziminin küçük bir alt kümesiyle yazılır,
  `ast.parse(mode="eval")` ile ayrıştırılır (çalıştırılmaz), her düğüm beyaz listeyle denetlenip kendi
  düğüm nesnelerimize derlenir; eval/exec yok. Gelecek okuyan operatör yoktur: `lag(x, k)` için k ≥ 1
  sabit; tüm pencereler sabit tamsayı. Değerlendirme sütun bazlıdır ve her ilkel nedenseldir (önek
  değişmezliği testi). Sinyal sütunları motora özellik olarak verilir ve `Context.feature` ile okunur
  → backtest ve paper aynı yolu kullanır. DNA'da boyutlandırma/risk alanı **yoktur** (bilinmeyen alan
  reddedilir); risk her zaman config/Risk Guardian'dan gelir.
- Zorunlu testler (V0.4): batch=incremental, gelecek mum değişiminde geçmiş sinyal değişmez,
  eksik mum, çakışan stop/hedef, gap, komisyon, long/short PnL simetrisi, yeniden başlatma
  tutarlılığı, aynı veride bit-bit deterministik sonuç.

## 8. Veri bölünmesi ve doğrulama protokolü

- Kronolojik: **%60 geliştirme / %20 doğrulama / %20 kilitli nihai test.** Sınır tarihleri
  **araştırmadan önce** hesaplanıp `config/data_split.lock.json`'a veri parmak izi (sha256) ile
  yazılır ve git'e commitlenir. Geçmiş veri EV Trading Labs (2010-01-01 → 2026-12-01); bar
  sayısına göre öneri: geliştirme 2010-01-01→2020-02-13, doğrulama →2023-07-10, kilitli test
  →2026-12-01; 2026-12-02 sonrası forward (Twelve Data + paper). Bkz.
  `reports/v0.2-pre/DATA_INTAKE_REPORT.md`.
- Araştırma ve keşif kodu veriye yalnızca `DataView(phase="development")` ile erişir; bu nesne
  bitiş tarihini zorla keser (test: kilitli döneme erişim denemesi exception).
- Geliştirme içinde walk-forward (genişleyen/kayan pencere), örtüşen etiketler için purge,
  sınırda embargo (≥ maksimum tutma süresi).
- Doğrulama bölümü: aday seçimi için kullanılabilir; kullanıldıktan sonra "bağımsız" sayılmaz.
- `validation/final_test.py`: tek giriş noktası; strateji DNA hash'i önceden `trial_ledger`'a
  kaydedilmiş olmalı; her erişim `final_test_access_log`'a yazılır; aynı strateji ailesi için
  ikinci erişim reddedilir. Sonuç başarısızsa gizlenmez; yeni döngü için forward test planı.
- Çoklu test: `trial_ledger` tüm denemeleri (kümeleme ile bağımsız fikir sayısı) kalıcı tutar;
  DSR bu toplam sayıyla hesaplanır.
- Robustness gate eşikleri ana prompt §14'teki değerlerdir (config'te); kriter yoksa hiçbir
  strateji kabul edilmez ve sistem işlem açmadan bekler.

## 9. Ajanlar

Ortak arayüz: `run(task) -> AgentResult{decision, evidence_ids, metrics, warnings, cost}`.
Her ajanın çıktısı `agent_decisions` tablosuna yazılır. "Ajan" = deterministik bir modül +
(opsiyonel) LLM danışmanı; LLM hiçbir zaman sayı üretmez, yalnızca hipotez/yorum üretir ve her
sayısal iddiası kanıt ID'sine bağlanır (FinRobot grounding fikri).

| Ajan | Girdi | Çıktı | Yetki | Ölçüt |
|---|---|---|---|---|
| Chief Orchestrator | iş kuyruğu, kaynak durumu | görev planı | P3 iş zamanlama; işlem katmanına yetkisi yok | kuyruk gecikmesi, iptal oranı |
| Data Intelligence | ham mumlar | kalite raporu, `status` bayrakları | veri reddi; kalite düşükse "trading-unsafe" bayrağı | tespit edilen anomali, gecikme |
| Market Regime | kapanmış feature'lar | rejim + "belirsiz" | yalnızca etiket | sonraki-N-bar ayrışma (settlement) |
| Market Structure | OHLC | onaylı pivot, kırılım olayları | yalnızca feature | olay sayısı/istikrarı |
| Statistical Research | geliştirme verisi | anomali raporu (etki, CI, n, maliyet sonrası) | hipotez önerisi | anlamlılık, tekrar edilebilirlik |
| Strategy Discovery | anomali raporları, hafıza | DSL strateji adayları | aday kaydı (bütçe dahilinde) | doğrulamayı geçen bağımsız fikir oranı |
| Adversarial | aday + backtest | çürütme raporu | adayı "reddet" önerisi (gate'te bağlayıcı kontroller) | yakaladığı sorun sayısı |
| Backtest | DNA + veri görünümü | deterministik sonuç | yok (hesap) | – |
| Execution | onaylı intent | paper emir | yalnızca Risk Guardian onayından sonra | dolum sapması |
| Risk Guardian | intent, hesap, veri sağlığı | ONAY / VETO + sebep | **mutlak veto**; LLM değiştiremez | ihlal sayısı (0 hedef) |
| Exit Intelligence | işlemler, MAE/MFE | çıkış yöntemi ablation raporu | araştırma önerisi | ablation farkı |
| Stop Autopsy | stop olan işlemler | sınıflandırma (belirsiz dahil) | yok | sınıf dağılımı |
| Learning & Memory | tüm sonuçlar | başarısız fikir hafızası | aktif stratejiyi değiştiremez | tekrar deneme engelleme oranı |

## 10. LLM katmanı (opsiyonel)

- Modlar: **Offline** (varsayılan), **AI Research**, **Hybrid**. Paper trading hiçbir modda LLM'e bağlı değildir.
- `llm/gateway.py`: sağlayıcı/model adları yapılandırmadan; adım/token/süre sınırları (TradingAgents
  Caps), günlük $ bütçesi, timeout, sınırlı retry (TradingAgents recovery politikası), circuit
  breaker. Sağlayıcılar SDK'sız HTTPS istemcileri (OpenAI-uyumlu, Anthropic, Gemini).
- Girdi anonimleştirme: araştırma LLM'ine mutlak tarih ve sembol verilmez (eğitim verisinden
  gelecek bilgisi sızıntısını azaltmak için); yalnızca normalize istatistikler.
- Dış metin (haber, webhook) güvenilmeyen veri olarak işaretlenir; talimat olarak yorumlanmaz.

## 11. Risk Guardian kuralları (deterministik)

İşlem öncesi: işlem başı risk ≤ %0.5, toplam açık risk ≤ %1.5, günlük kayıp < %2, haftalık < %4,
sert DD < %15 (aşılırsa tüm işlemler durur, kullanıcı onayı olmadan devam yok), efektif kaldıraç
≤ 2×, veri tazeliği (son final mum yaşı) ≤ eşik, spread ≤ eşik, piyasa açık (indicative değil),
sistem sağlığı OK, kill switch kapalı, aynı `(strategy_version, bar_ts)` için mevcut emir yok.
Yasak: martingale, grid, kayıp sonrası boyut büyütme. Limit değişiklikleri `config_changes`'a
kim/ne zaman/eski/yeni olarak yazılır.

## 12. Güvenlik

- Web varsayılan `127.0.0.1`. Uzak erişim yalnızca yapılandırma + kimlik doğrulama (parola hash +
  oturum token, CSRF koruması) ile; kritik komutlar (risk değişikliği, reset, kill switch kapama)
  ikinci onay ister.
- Anahtarlar `.env` (izin 0600); log filtresi bilinen anahtar desenlerini maskeler.
- Hiçbir ajan sistem komutu çalıştıramaz; `eval/exec`/dinamik import yok (statik test ile taranır).
- Webhook (opsiyonel): header token + `hmac.compare_digest`, ±60 sn zaman penceresi, nonce
  tekrar koruması, 64 KB limit, oran sınırı.

## 13. Test stratejisi

Birim + özellik (property) testleri (nedensellik/prefix-invariance, batch=stream, simetri) +
entegrasyon (sync→feature→sinyal→risk→paper, yeniden başlatma) + regresyon (sabit veri
parmak izinde backtest çıktısı hash'i) + katman testi (çekirdek LLM import etmez) + güvenlik
testleri (DSL saldırıları, webhook replay). Termux'ta çalıştırılmamış test "Termux'ta doğrulandı"
olarak raporlanmaz.
