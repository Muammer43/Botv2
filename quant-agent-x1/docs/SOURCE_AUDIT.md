# SOURCE_AUDIT — V0.1 Kaynak Kod İncelemesi

Sürüm: 0.1.0 · Tarih: 2026-12-05 · Ortam: x86_64 Linux build container (Termux **değil**)

Bu belge, kullanıcının yüklediği arşivlerin **kaynak kodunun** incelenmesi ve mümkün olan yerlerde
**çalıştırılmasıyla** elde edilen bulguları içerir. README'lere dayanan değerlendirme yapılmamıştır;
her iddianın yanında kanıt türü belirtilmiştir:

- **[ÇALIŞTIRILDI]** — kod/test bu ortamda gerçekten çalıştırıldı, çıktı `reports/v0.1/` altında.
- **[KOD]** — ilgili dosya satır satır okundu, ama davranış çalıştırılarak doğrulanmadı.
- **[DOĞRULANMADI]** — yalnızca yapısal inceleme; çalıştırılamadı (neden yazılı).

## 0. Arşiv güvenliği ve teslim durumu

| # | Beklenen arşiv | Teslim | Dosya | Açılmış boyut | Path traversal / symlink |
|---|---|---|---|---|---|
| 1 | Vibe-Trading-main.zip | **YÜKLENMEDİ** | – | – | – |
| 2 | tradingview-indicator-for-ai-agents-main.zip | Var | 14 | 0.1 MB | Yok |
| 3 | TradingAgents-main (3).zip | Var | 281 | 8.0 MB | Yok |
| 4 | ta-lib-python-master.zip | Var | 78 | 27.5 MB | Yok |
| 5 | FinRobot-master.zip | Var | 1238 | 45.4 MB | Yok |
| 6 | ai-trading-strategy-agents-main.zip | Var | 81 | 6.9 MB | Yok |
| 7 | ai-hedge-fund-main (2).zip | Var | 172 | 1.6 MB | Yok |

Açma öncesi kontrol: her girdi için mutlak yol, `..` bileşeni, symlink (`external_attr`) ve toplam
açılmış boyut / sıkıştırma oranı (en yüksek 13.8×, TA-Lib) kontrol edildi; sorun bulunmadı. Arşivler
kendi boş dizinlerine açıldı; hiçbir kurulum scripti (`setup.py`, `install.sh`, `dev.sh`, `npm ci`,
Makefile) çalıştırılmadı. Python testleri `-I` ve izole venv'lerle, kaynak dizininin dışından çalıştırıldı.

> **Vibe-Trading eksik.** Forex/değerli metal motoru, CSV/Parquet yükleyicileri ve frontend
> bileşenleri için planlanan referans bu nedenle incelenemedi. Bu alanlar ARCHITECTURE.md'de
> kendi tasarımımızla kapsandı; arşiv yüklenirse V0.2 başında ek bir denetim yapılacaktır.

---

## 1. ai-trading-strategy-agents (ATSA) — MIT

**Teknoloji:** Python ≥3.10, NumPy, Polars, Numba (JIT), Pydantic v2, httpx, Typer, Rich,
FastAPI (opsiyonel dashboard), SQLite (stdlib). ~5.300 satır.

**Mimari:** `pipeline.py` döngüsü: Quant Analyst brief (`research/analyst.py`, LLM'siz istatistik)
→ persona ajanları paralel LLM çağrısı (`agents/swarm.py`) → güvenli DSL doğrulaması
(`dsl/expr.py`, `dsl/strategy.py`) → Numba backtest (`backtest/engine.py`) → değerlendirme
(`backtest/evaluate.py`) → robustness gate (`backtest/gate.py`) → liderler ve başarısızlar bir
sonraki nesle → SQLite leaderboard (`store.py`). `llm/offline.py` API anahtarsız deterministik
şablon üretici.

**Test:** Kendi test paketi **[ÇALIŞTIRILDI]** — 53/53 geçti (numba 0.68.1, polars 2.2.0, numpy 2.5.5).
Ek davranış denetimi `tools/source_audit/atsa_findings.py` **[ÇALIŞTIRILDI]**, çıktı
`reports/v0.1/atsa_findings.txt`.

| Bulgu | Sonuç | Kanıt |
|---|---|---|
| F1 Strateji sıralaması (`raw_score`) OOS Sharpe'ı %50 ağırlıkla kullanıyor; liderler (`leaders`) bir sonraki nesle aktarılıyor ve `_champions` leaderboard'dan geri yükleniyor → **OOS verisine aşırı uyum** | **Doğrulandı** (aynı IS, OOS 0.2→2.0: skor 0.60→1.50) | [ÇALIŞTIRILDI] |
| F2 `clean_frame` hatalı OHLC'yi (high<low) hata vermeden "onarıyor" (high=max, low=min) → veri hatası gizleniyor | **Doğrulandı** | [ÇALIŞTIRILDI] |
| F3 İndikatörler (sma, ema, rsi, atr, adx, zscore, fv_gap, pct_rank) nedensel mi? | **Sızıntı bulunmadı** (gelecek barlar değişince geçmiş değişmiyor) | [ÇALIŞTIRILDI] |
| F4 DSL güvenliği: `__import__`, attribute, subscript, lambda, `lag(close,-1)`, `lag(close,0)` | **Hepsi reddedildi** | [ÇALIŞTIRILDI] |
| F5 Aynı mumda stop ve hedef → stop öncelikli | **Doğru** | [ÇALIŞTIRILDI] |
| F6 Stop'un ötesine gap → açılış fiyatından (kötüleşmiş) dolum | **Doğru** | [ÇALIŞTIRILDI] |
| F7 Maliyet modeli tek bir bps oranı (fee+slippage); spread fiyat biriminde değil, lot/kontrat yok, swap yok, kaldıraç/teminat yok, pozisyon boyutu yok (her zaman %100 notional) | **Doğrulandı** | [ÇALIŞTIRILDI]+[KOD] |
| F8 "Walk-forward" aslında tüm getiri serisinin (IS+OOS) eşit dilimlere bölünmesi; dilim başına yeniden uydurma yok | **Doğrulandı** | [ÇALIŞTIRILDI]+[KOD] |
| F9 İlk mumdaki sinyal okunmuyor (döngü t=1'den başlıyor) — warm-up nedeniyle pratikte zararsız | Gözlendi | [ÇALIŞTIRILDI] |
| F10 IS/OOS dilimindeki işlem getirileri `_slice_trades` ile *yaklaşık* hesaplanıyor (pozisyon koşularından), gerçek işlem listesi değil | [KOD] | `evaluate.py` |
| F11 DSR'deki deneme sayısı yalnızca **o döngüdeki** değerlendirmelerden; döngüler arası toplam deneme sayısı birikmiyor → çoklu test düzeltmesi zamanla eksik kalır | [KOD] | `gate.py::trial_universe` |
| F12 Profit factor yüzde getiri üzerinden; R-multiple / expectancy(R) yok | [KOD] | `metrics.py::summarize` |
| F13 `rolling_mean` koşan toplam kullanıyor (uzun serilerde kayan nokta birikimi; küçük) | [KOD] | `indicators.py` |
| F14 Veri kaynakları: CSV/Parquet, Yahoo, Binance. **Twelve Data ve XAU/USD forex verisi yok**; Binance hariç tamamlanmamış mum ayıklama yok | [KOD] | `data/sources.py` |

**Gerçekten kullanılabilir:** DSL yaklaşımı (AST whitelist + vektörel değerlendirme + indikatör
önbelleği), Strategy JSON sözleşmesi ve içerik-hash ID, PSR/DSR/beklenen-maksimum-Sharpe
fonksiyonları, korelasyon kümelemesiyle bağımsız deneme sayımı (`effective_trials`),
Quant Analyst istatistikleri (Hurst, varyans oranı, yarı ömür), offline şablon üretici fikri,
SQLite WAL leaderboard.

**Yeniden yazılacak:** Backtest motoru (fiyat birimli spread, lot, swap, teminat, R tabanlı
boyutlandırma, işlem listesi), değerlendirme/gate (izole kilitli test, gerçek walk-forward,
kalıcı deneme sayacı), veri katmanı (Twelve Data, piyasa takvimi, reddetme yerine onarma yok),
pipeline (OOS sıralamadan çıkarılacak).

**Strateji araştırmasına katkı:** Yüksek — keşif döngüsünün iskeleti. **Backtest güvenilirliği:**
Orta (yürütme sırası doğru, maliyet ve doğrulama metodolojisi yetersiz). **Veri sızıntısı:**
İndikatörlerde yok; **seçim sürecinde var (F1, F8)**.
**Termux:** Numba ve Polars Termux'ta hazır paket değil (bkz. TERMUX_COMPATIBILITY.md); Numba
olmadan saf Python'a düşüyor (çalışır ama yavaş). **Güvenlik:** DSL sağlam; dashboard varsayılan
127.0.0.1; API anahtarı env'den. **Lisans:** MIT. **Öncelik:** 1 (çekirdek referans).

---

## 2. TradingAgents (TypeScript sürümü) — Apache-2.0

**Teknoloji:** TypeScript 7, Node ≥22, Bun, Vercel AI SDK (Anthropic/OpenAI/Google/DeepSeek/
OpenRouter), Zod, Ajv, Ink/React (TUI), PDFKit, yahoo-finance2. ~70.000 satır (≈33.000'i
üretilmiş OpenAPI şeması).

**Mimari:** `agents/loop.ts` — model adımı + araç çağrısı döngüsü; `Caps` (adım, token, tur-token,
duvar saati, final cevap için ayrılmış süre), limitlere ulaşınca araçsız tek "toparlama" adımı.
`agents/budget.ts` — **para bütçesi değil, bağlam penceresi bütçesi**: istek boyutunu tahmin eder,
eski araç sonuçlarını kanıt ID'sine işaret eden bir notla değiştirir (`elideOldest`).
`agents/recovery.ts` — tek politika: geçici hata → bekle-tekrar (`MODEL.retryMs=[1s,2s]`),
bağlam taşması → bir kez sıkıştır, boş/yarım cevap → bir kez yeniden üret (çıktı limiti ×2),
iptal → fatal. `engine/memory.ts` + `engine/settlement.ts` — kararları append-only kaydedip
N seans sonra **yalnızca kesinleşmiş (final) kapanışlarla** sonucunu ölçme. `contracts/limits.ts`
— tüm sınırlar tek dosyada.

**Test:** Arşivde **hiç test dosyası yok** (`*.test.ts` = 0). Kod çalıştırılmadı
(npm bağımlılık ağacı ~300 MB ve bu aşamada gerekmiyor) — **[KOD]/[DOĞRULANMADI]**.

**Kullanılabilir (fikir olarak, Python'da yeniden yazılacak):** Caps modeli, tek merkezli
recovery politikası, bağlam bütçesi, kanıt ID'leriyle referanslama, kararların sonradan sabit
gözlem penceresiyle "settle" edilmesi, sınırların tek sözleşme dosyasında toplanması, anahtar
maskeleme (`models/scrub.ts`).

**Alınmayacak:** Tüm TS/Node kod tabanı, Ink TUI, Tauric veri istemcisi, PDF, ChatGPT oturum
akışı (`chatgpt-auth.ts`). Hisse/şirket odaklı araçlar (filings, valuation).

**Strateji araştırması:** Doğrudan katkı düşük (hisse araştırma asistanı). **Backtest:** Yok.
**Sızıntı:** Settlement final kapanış kullanıyor (iyi). **Termux:** Node 26 Termux'ta mevcut
ama gereksiz; kullanılmayacak. **Bağımlılık riski:** Çok yüksek (40+ doğrudan/derin npm paketi).
**Güvenlik:** Anahtar scrub mevcut. **Lisans:** Apache-2.0 + iki OFL font. **Öncelik:** 4 (yalnızca
LLM gateway tasarımı için).

---

## 3. FinRobot — Apache-2.0 (+ NOTICE, ticari marka politikası)

Üç ayrı ürün: `finrobot_autogen` (AutoGen tabanlı eski V0), `finrobot_desktop` (pydantic-ai +
FastAPI + aiosqlite; asıl modern kod), `finrobot_equity` (rapor üretici web uygulaması).
~90.000 satır Python.

**Mimari (desktop):** ADR'lerle katmanlanmış: `engine/compute/operators/*` "leaf layer" — LLM
kütüphanesi import etmeyen saf hesaplama fonksiyonları (sinyal isabet oranı, Monte Carlo DCF,
WACC vb.); `operators/audit/*` — LLM anlatısındaki sayıları deterministik hesaplamayla
karşılaştıran denetleyiciler (`narrative_numeric_grounding.py`: her iddia whitelisted bir sayıya
bağlanmalı); `engine/backtest/strategy_agent.py` — LLM parametre önerir, BackTrader çalıştırır.

**Önemli olumlu bulgu [KOD]:** `strategy_agent.py` IS/OOS ayrımını ATSA'dan daha doğru yapıyor:
LLM 3 iterasyonda yalnızca IS penceresini görüyor, en iyi IS parametresi OOS'ta **bir kez**
çalıştırılıp o sonuç raporlanıyor; OOS çok kısaysa "overfit" uyarısı sonuca yapıştırılıyor.

**Sorunlar [KOD]:**
- LLM'e ticker ve tarih aralığı veriliyor → model, eğitim verisinden o dönemin fiyat seyrini
  "biliyor" olabilir (**LLM bilgi sızıntısı**). Bizde LLM'e tarih/sembol anonimleştirilmiş veri
  verilmeli veya LLM yalnızca hipotez üretmeli, sayısal seçim yapmamalı.
- BackTrader adaptörü sıfır komisyon ve sıfır slippage varsayıyor (uyarı metni kodda).
- IS/OOS sınır günü her iki pencerede (çakışma, embargo yok); OOS penceresi soğuk başlıyor
  (indikatör warm-up OOS'tan yiyor).
- `finrobot_autogen/finrobot/agents/workflow.py`: `code_execution_config={"use_docker": False}`
  ve `human_input_mode="NEVER"` → **LLM'in ürettiği kod yerel makinede onaysız çalıştırılıyor.**
  Kesinlikle alınmayacak.
- `module:ClassName` strateji yükleme `importlib` kullanıyor; whitelist ile korunmuş ama bizim
  sistemde dinamik import hiç olmayacak.

**Kullanılabilir (fikir):** leaf-layer kuralı (hesaplama modülleri LLM import edemez — import
linter testiyle zorlanacak), sayısal temellendirme denetimi, IS'te ayar / OOS'ta tek koşu
disiplini, uyarıların sonuçla birlikte taşınması, `secret_store.py` soyutlaması (keychain/plaintext,
hata mesajında değer yok).

**Strateji araştırması:** Orta (disiplin fikirleri). **Backtest:** Düşük (sıfır maliyet).
**Termux:** desktop sürümü pydantic-ai, edgartools, keyring, matplotlib… → ağır; alınmayacak.
**Bağımlılık riski:** Çok yüksek (autogen requirements'ta sabitlenmiş eski sürümler:
`langchain==0.1.20`, `aiohttp==3.8.5` vb.). **Lisans:** Apache-2.0; NOTICE korunmalı, "FinRobot"
adı kullanılamaz (marka politikası). **Öncelik:** 3 (tasarım ilkeleri).

---

## 4. ai-hedge-fund — MIT

**Teknoloji:** Python ≥3.11, Poetry, LangChain (Anthropic/OpenAI/DeepSeek/Gemini/xAI), pandas,
numpy, scipy, pydantic, Textual (TUI), opsiyonel x402 (kripto cüzdanıyla API ödemesi). ~22.800
satır, **testler kodla yan yana** (`test_*.py`).

**Test:** `risk/`, `brokers/`, `paper/`, `pipeline/` testleri **[ÇALIŞTIRILDI]** — **192/192
geçti** (LangChain kurulmadan; bu modüller LLM'den bağımsız).

**Mimari ve kullanılabilir bileşenler [KOD + test ile desteklenmiş]:**
- `risk/limits.py` — "Conviction requests, risk disposes": risk aşaması yalnızca **küçültür**,
  kırpılan maruziyet başka pozisyona dağıtılmaz; her kırpma `ClampEvent` olarak kaydedilir;
  drawdown yarıya indirme ve stop-out kademeleri; `extra="forbid"` ile sessiz yapılandırma hatası yok.
- `paper/ledger.py` — append-only, her kayıt öncekinin hash'ini taşır; durum ayrıca saklanmaz,
  zincir üzerinden yeniden kurulur (drift yok); bozulmuş zincirde `replay` reddeder; `control.json`
  kill switch'i `advance` her çağrıda ilk iş kontrol eder.
- `paper/tick.py` — aynı seans tekrar çalıştırılırsa kayıt aynen döner (**idempotent**; yinelenen
  emir koruması için model).
- `pipeline/clock.py` — "bu seansa henüz bakılabilir mi?" (`is_complete`) soyutlaması; analistin
  gördüğü fiyat ile motorun yürüttüğü fiyatın aynı olması (`PinnedQuotes`).
- `brokers/costs.py` — yarım spread + komisyon + karekök piyasa etkisi + no-trade band;
  `brokers/sim.py` deterministik.

**Alınmayacak:** Yatırımcı persona ajanları (Buffett, Graham, Lynch… — hisse temel analizi,
altına uygulanamaz), LangChain, Textual TUI, Financial Datasets istemcisi, **x402 cüzdan özel
anahtarı** (`X402_WALLET_PRIVATE_KEY`; kapsam dışı ve risk), hisse/sektör/beta limitleri.

**Sızıntı:** Clock tasarımı tamamlanmamış seansa bakmayı engelliyor (iyi). **Termux:** pandas ve
scipy Termux'ta hazır paket olarak var; ama biz yalnızca fikirleri alıyoruz. **Lisans:** MIT.
**Öncelik:** 2 (risk + paper + ledger referansı).

---

## 5. TradingView AI Agent Lens (Pine Script v6) — MIT

**Teknoloji:** Pine Script (582 satır), Python stdlib webhook alıcısı (111 satır), JSON şema belgeleri.

**Doğru uygulamalar [KOD]:**
- Üst zaman dilimi ve önceki gün seviyeleri `request.security(..., x[1], lookahead_on)` →
  yalnızca **kapanmış** HTF mumu (repaint yok).
- `ta.pivothigh/pivotlow(…, swingLen, swingLen)` — pivot, sağdaki `swingLen` mum kapandıktan
  sonra döner; swing seviyeleri o anda güncelleniyor (geçmişe yazılmıyor).
- Sinyaller ve trade takibi `barstate.isconfirmed` ile yalnızca kapanmış mumda; trade takibinde
  stop önce kontrol ediliyor (konservatif).

**Sınırlar / sorunlar:**
- Rejim tanımı (`HIGH_VOLATILITY/TREND_UP/TREND_DOWN/RANGE`) sabit eşikli; "belirsiz" sınıfı yok.
- Confluence skoru (0–100) kalibre edilmemiş puan; olasılık gibi gösterilmemeli.
- Hacim faktörü: XAU/USD spot'ta gerçek hacim yok (tick hacmi) → bizde kullanılmayacak.
- Webhook alıcısı: token **URL query string**'inde (proxy/log'lara düşer), sabit-zamanlı
  karşılaştırma yok, zaman damgası/replay koruması yok, varsayılan `0.0.0.0`, token opsiyonel,
  oran sınırı yok, dosya yazımı atomik değil. Bizde yeniden yazılacak (header token +
  `hmac.compare_digest` + timestamp penceresi + nonce + boyut limiti + localhost).

**Kullanılabilir:** Pivot onay gecikmesi mantığı (prototip: `prototypes/qax_proto/pivots.py`,
testli), HTF kapanmış-mum kuralı, önceki gün seviyeleri, JSON paket şeması fikri (isteğe bağlı
webhook). **Termux:** Pine TradingView'de çalışır; alıcı stdlib → uyumlu. **Lisans:** MIT.
**Öncelik:** 3.

---

## 6. ta-lib-python — BSD-2-Clause (TA-Lib C: BSD-3-Clause)

**Teknoloji:** Cython sarmalayıcı (`_ta_lib.pyx`), TA-Lib C 0.8.4. `setup.py` C kaynağını
ağdan indirip SHA-256 ile doğruluyor ve derliyor (çalıştırılmadı; PyPI'daki hazır wheel kullanıldı).

**Test:** PyPI wheel (0.8.4) ile projenin kendi `test_stream.py` + `test_func.py` testleri
**[ÇALIŞTIRILDI]** — **2092 geçti, 1 atlandı**. Testler projenin kaynak dizininden çalıştırıldığında
yerel `talib/` paketi kurulu modülü gölgelediği için toplama hatası verdi; testler ayrı dizine
kopyalanarak çalıştırıldı.

**Önemli API değişikliği [ÇALIŞTIRILDI]:** 0.8.x'te `talib.stream.RSI(x, 14)` artık **float değil,
durumlu bir `RSI_Stream` nesnesi** döndürüyor (`update`, `peek`, `advance`, `value`). Geçmişle
tohumlanıp `update()` ile her bar ilerletildiğinde batch sonuçla birebir eşit (bizim testimizde
500 bar boyunca 1e-9 toleransla doğrulandı). Eski örnek kodlar bu sürümde kırılır.

**Kullanım planı:** Zorunlu değil, **opsiyonel hızlandırıcı + parite referansı**. Çekirdek
indikatörler saf Python referansıyla (`prototypes/qax_proto/indicators.py`) hesaplanabilir;
TA-Lib kuruluysa sonuç eşitliği testle doğrulanır (SMA/EMA/RSI/ATR, n∈{2,14,50,200}: 1e-9 içinde eşit).
**Performans [ÇALIŞTIRILDI, x86]:** 175.000 bar — saf Python 12–57 ms/indikatör, TA-Lib 0.3–0.8 ms.
**Termux:** C kütüphanesi Termux deposunda `ta-lib 0.8.4` olarak mevcut [paket indeksi ile
doğrulandı]; Python sarmalayıcısının Termux'ta derlenmesi **[DOĞRULANMADI]**. **Lisans:** BSD-2.
**Öncelik:** 2 (test oracle).

---

## 7. Vibe-Trading — **İNCELENEMEDİ (arşiv yüklenmedi)**

Planlanan katkılar ve geçici çözüm:

| Planlanan alan | Geçici çözüm |
|---|---|
| `agent/backtest/engines/forex.py` (forex/metal motoru) | XAU/USD kontrat modeli, spread/swap/teminat ARCHITECTURE.md §6'da kendi tasarımımız |
| CSV/Parquet yükleyiciler | ATSA `read_ohlcv_file` mantığı + reddetme-tabanlı doğrulama |
| Maliyet / risk kısıtları | ai-hedge-fund `costs.py`, `limits.py` fikirleri |
| Profesyonel frontend | V0.9'da kendi bileşenlerimiz; grafik için Lightweight Charts (lisans V0.9'da teyit) |

---

## 8. Twelve Data (ana veri kaynağı) — canlı doğrulama [ÇALIŞTIRILDI]

`scripts/twelvedata_probe.py` çıktısı `reports/v0.1/twelvedata_probe.json`:

- XAU/USD en erken veri: **15min ve 1h: 2020-01-24 13:00 UTC**, 4h: 2020-01-24 11:00 UTC,
  5min: 2020-03-16. → **01.01.2020–23.01.2020 arası bu kaynakta yok**; uydurulmayacak.
- Plan: `basic` — dakikada 8, günde 800 istek. 15m tam geçmiş ≈ 35–40 istek (5000 bar/istek).
- **Son mum henüz kapanmamışken döndürülüyor** (17:15 mumu, sorgu 17:23) → tamamlanmamış mum
  filtresi zorunlu.
- **Hafta sonu yapay mumlar:** Son haftalarda Cumartesi/Pazar boyunca kesintisiz saatlik mum
  geliyor (son 200 saatlik mumda 63 hafta sonu mumu, 0 boşluk). Aralıkları ~0.22 $ (hafta içi
  ~19 $), açılışlar tekrar ediyor, Pazar öğlen anlamsız sıçramalar var. 2024-03-08/10 hafta sonunda
  ise beklenen boşluk vardı (Cuma 21:00 → Pazar 22:00 UTC). → **Piyasa takvimi filtresi ve
  "gösterge kotasyonu" sınıfı zorunlu**; aksi halde backtest ve volatilite istatistikleri bozulur.
- 27.11.2026 (ABD Şükran Günü ertesi) Cuma 21:00 mumu ~0.5 $ aralıkla → tatil/erken kapanış
  takvimi gerekli.
- Ondalık hassasiyeti tutarsız (3–5 hane; 2024 verisinde `2185.060059` gibi float32 izleri) →
  saklamada fiyatlar normalize edilmeli (örn. 0.01'e yuvarlama kararı V0.2'de).
- `start_date` + `outputsize` birlikte kullanıldığında en eski değil **en yeni** N bar dönüyor →
  sayfalama `end_date` ile geriye doğru yapılmalı.

---

## 9. EV Trading Labs XAUUSD geçmiş verisi (kullanıcı tarafından sağlandı, v0.1.1)

Ayrıntı: `reports/v0.2-pre/DATA_INTAKE_REPORT.md`. Özet: 2010-01-01 → 2026-12-01 M15/H1,
**bid ve ask OHLC ayrı**; 402.056 M15 barda 0 geçersiz OHLC, 0 tekrar, 0 negatif spread; H1
M15'ten birebir türetilmiş; Twelve Data ile 2022'de getiri korelasyonu 0.9992 (TD ≈ EV mid).
**Karar: geçmiş için ana kaynak EV Trading Labs, güncel/canlı için Twelve Data.**
