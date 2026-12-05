# SOURCE_MAP — Hangi kaynaktan hangi bileşen alınacak

Sürüm 0.1.0. Bu tablo **plan**dır; V0.1'de kaynaklardan production koduna hiçbir satır
kopyalanmamıştır. Bir satır gerçekten kopyalandığında/uyarlandığında ilgili dosyanın başına
kaynak + lisans başlığı eklenecek ve `THIRD_PARTY_NOTICES.md` güncellenecektir.

Eylem türleri:
- **ADAPT** — kod uyarlanarak alınır (lisans başlığı + notice zorunlu).
- **REWRITE** — fikir/algoritma alınır, kod sıfırdan yazılır (atıf belgede).
- **ORACLE** — çalışma zamanında opsiyonel bağımlılık veya test referansı olarak kullanılır.
- **REJECT** — alınmaz (gerekçe yazılı).

## ai-trading-strategy-agents (MIT)

| Kaynak dosya / fonksiyon | Hedef modül (QAX1) | Eylem | Değişiklik / gerekçe | Aşama |
|---|---|---|---|---|
| `src/atsa/dsl/expr.py` — `parse`, `_parse_cached`, `_ALLOWED_NODES`, `FUNCTIONS`, `Evaluator`, `max_lookback` | `qax/dsl/expr.py` | ADAPT → **REWRITE ✔ (v0.5.0)**: fikir alındı, kod sıfırdan (sütun bazlı nedensel derleyici) | Ekle: seans/zaman değişkenleri (UTC→seans), `htf(tf, expr)` yalnızca kapanmış üst mum, onaylı pivot olayları, `regime` kategorileri; `hour` için DST'li seans fonksiyonları. Numba yerine saf Python/NumPy | V0.5 |
| `src/atsa/dsl/strategy.py` — `Strategy`, `id` (içerik hash) | `qax/dsl/dna.py` | **REWRITE ✔ (v0.5.0)** | Pydantic yerine dataclass + doğrulayıcı (Termux); Strategy DNA alanları (hipotez, rejim, no-trade, veri parmak izi, sürüm) eklenecek; stop/target yüzde yerine ATR/yapısal/fiyat birimi | V0.5 |
| `src/atsa/dsl/indicators.py` — rolling_*, ewm, wilder_rsi, true_range, adx, rolling_linreg, rolling_pct_rank, fair_value, fv_gap | `features/indicators.py` | ADAPT (NumPy yolu) + REWRITE (saf Python yolu) | Numba `jit` opsiyonel; koşan toplam drift düzeltmesi; TA-Lib parite testleri | V0.3–V0.4 |
| `src/atsa/backtest/metrics.py` — `sharpe`, `sortino`, `max_drawdown`, `cagr`, `probabilistic_sharpe`, `expected_max_sharpe`, `deflated_sharpe`, `effective_trials` | `validation/stats.py` | ADAPT | Expectancy(R), PF(R), Calmar, drawdown süresi, MAE/MFE eklenecek; deneme sayısı kalıcı DB sayacından | V0.6 |
| `src/atsa/backtest/engine.py` — `simulate` | `backtest/engine.py` | REWRITE | Yürütme sırası (kapanışta sinyal → sonraki açılış, stop öncelik, gap dolumu) korunur; fiyat birimli spread, lot/oz, komisyon, swap, teminat, R-bazlı boyut, işlem listesi, MAE/MFE eklenir | V0.4 |
| `src/atsa/backtest/evaluate.py` — `evaluate_strategy` | `validation/evaluate.py` | REWRITE | Gerçek walk-forward (pencere başına yeniden seçim), purge/embargo, kilitli test erişimi yok | V0.6 |
| `src/atsa/backtest/gate.py` — `apply_gate`, `raw_score`, `trial_universe`, `distinct` | `validation/gate.py` | REWRITE | **OOS/validation metrikleri sıralamada kullanılmaz**; sıralama yalnızca geliştirme-içi walk-forward; `distinct` kümeleme fikri korunur | V0.6 |
| `src/atsa/pipeline.py` — `hunt_symbol` nesil döngüsü | `qax/discovery/loop.py` | **REWRITE ✔ (v0.5.0)** | Liderler yalnızca geliştirme verisi metrikleriyle; araştırma bütçesi; deneme kaydı; başarısız fikir hafızası | V0.5 |
| `src/atsa/agents/swarm.py` — `parse_strategies`, `Swarm.research` | `agents/strategy_discovery.py`, `llm/parse.py` | ADAPT | LLM çıktısı → DSL doğrulama → reddedilenler sebebiyle kayıt | V0.7 |
| `src/atsa/llm/offline.py` | `qax/discovery/generator.py` + `families.py` | **REWRITE ✔ (v0.5.0)** | Rastgele indikatör kombinasyonu değil, araştırma ailesi (A–L) şablonları; parametre ızgarası bütçeli | V0.5 |
| `src/atsa/research/analyst.py` — `hurst_exponent`, `half_life`, `variance_ratio` | `research/stats.py` | ADAPT | Anlamlılık testleri (Lo–MacKinlay z), örneklem büyüklüğü, maliyet sonrası değer eklenir | V0.3 |
| `src/atsa/store.py` | `database/` | REWRITE | Migration sistemli şema; ayrı tablolar (ARCHITECTURE §8) | V0.2 |
| `src/atsa/data/base.py::clean_frame` | — | REJECT | Hatalı OHLC'yi sessizce onarıyor (F2). Bizde reddet + kaydet | – |
| `src/atsa/data/sources.py` (Yahoo/Binance) | — | REJECT | XAU için gereksiz; CSV okuma fikri `data/providers/csv.py`'de yeniden yazılacak | – |
| `tui.py`, `dashboard/`, `cli.py` | — | REJECT | Kendi web terminalimiz | – |

## ai-hedge-fund (MIT)

| Kaynak | Hedef | Eylem | Not | Aşama |
|---|---|---|---|---|
| `hedge_fund/risk/limits.py` — `RiskLimits`, `ClampEvent`, `apply_limits` (yalnızca küçülten kademeler) | `risk/guardian.py` | REWRITE | Hisse/sektör/beta yerine: işlem başı risk, toplam açık risk, günlük/haftalık zarar, sert DD, efektif kaldıraç, veri gecikmesi, spread genişlemesi | V0.4/V0.8 |
| `hedge_fund/paper/ledger.py` — hash zinciri, `replay`, `control.json` kill switch | `paper/ledger.py`, `risk/kill_switch.py` | REWRITE | JSON dosyaları yerine SQLite tablosu + `prev_hash`; kill switch DB + dosya bayrağı | V0.8 |
| `hedge_fund/paper/tick.py` — idempotent seans | `execution/scheduler.py` | REWRITE | `(strategy_version, bar_ts, side)` benzersiz anahtarıyla yinelenen emir engeli | V0.8 |
| `hedge_fund/pipeline/clock.py` — `is_complete`, `PinnedQuotes` | `data/clock.py` | REWRITE | Mum kapanış zamanı + sağlayıcı gecikmesi + piyasa takvimi | V0.2 |
| `hedge_fund/brokers/costs.py` — yarım spread, komisyon, no-trade band | `backtest/costs.py` | REWRITE | XAU için fiyat birimli spread (seansa göre), lot başı komisyon, swap; karekök etki opsiyonel | V0.4 |
| `hedge_fund/brokers/sim.py` | `paper/broker_sim.py` | REWRITE | Teminat ve negatif nakit engeli eklenecek | V0.8 |
| `signals/*` (Buffett, Graham…), `llm/`, `tui/`, `data/wallet.py` (x402) | — | REJECT | Hisse temel analizi; LangChain; kripto cüzdan anahtarı | – |

## FinRobot (Apache-2.0, NOTICE)

| Kaynak | Hedef | Eylem | Not | Aşama |
|---|---|---|---|---|
| `finrobot_desktop/.../engine/compute/operators/*` "leaf layer" kuralı | `core/` mimari kuralı + `tests/test_layering.py` | REWRITE | Hesaplama/risk/backtest modülleri LLM paketi import edemez (AST import testi) | V0.4 |
| `.../operators/audit/narrative_numeric_grounding.py` | `agents/evidence.py` | REWRITE | LLM yorumundaki her sayı DB'deki hesaplanmış değerle eşleşmeli, aksi halde yorum "doğrulanmamış" işaretlenir | V0.7 |
| `.../engine/backtest/strategy_agent.py` — IS ayar / OOS tek koşu, uyarı taşıma | `validation/protocol.py` | REWRITE | + embargo, + warm-up önceden yükleme, + LLM'e tarih/sembol anonimleştirme | V0.6 |
| `.../finrobot/secret_store.py` | `core/secrets.py` | REWRITE | `.env` + dosya izni 0600; hata mesajında değer yok | V0.2 |
| `finrobot_autogen/*` (yerel kod çalıştırma) | — | REJECT | `use_docker=False`, `human_input_mode="NEVER"` | – |
| `backtrader_adapter.py`, raporlama, DCF/valuation | — | REJECT | Sıfır maliyet; hisse değerleme | – |

## TradingAgents TS (Apache-2.0)

| Kaynak | Hedef | Eylem | Not | Aşama |
|---|---|---|---|---|
| `src/agents/loop.ts` — `Caps` (adım/token/süre/rezerv), limitte araçsız final adımı | `llm/gateway.py` | REWRITE | + para bütçesi (günlük $ limiti) — orijinalde yok | V0.7 |
| `src/agents/recovery.ts` — `recover`, `underPolicy` | `llm/recovery.py` | REWRITE | + circuit breaker (ardışık hata → sağlayıcı N dk devre dışı) | V0.7 |
| `src/agents/budget.ts` — bağlam penceresi tahmini ve eski sonuçları kanıt ID'sine indirgeme | `llm/context.py` | REWRITE | Basitleştirilmiş | V0.7 |
| `src/engine/settlement.ts` — kararın sabit N seans sonra yalnızca final kapanışlarla ölçülmesi | `memory/settlement.py` | REWRITE | Ajan kararlarının ölçülebilir performansı (Ajan Merkezi) | V0.7 |
| `src/contracts/limits.ts` — tüm sınırlar tek yerde | `config/limits.py` | REWRITE | | V0.2 |
| `src/models/scrub.ts` — anahtar maskeleme | `core/logging.py` redaction filtresi | REWRITE | | V0.2 |
| Geri kalan (Ink TUI, Tauric/Yahoo veri, PDF, hisse araçları) | — | REJECT | | – |

## TradingView AI Agent Lens (MIT)

| Kaynak | Hedef | Eylem | Not | Aşama |
|---|---|---|---|---|
| `ai-agent-lens.pine` — `ta.pivothigh/low(L,R)` + swing güncelleme | `features/structure.py` | REWRITE (prototip: `prototypes/qax_proto/pivots.py`) | `pivot_index` ve `confirmed_index` ayrı; kurallar yalnızca `confirmed_index` | V0.3 |
| `request.security(..., x[1], lookahead_on)` HTF + PDH/PDL | `features/mtf.py` | REWRITE | Üst zaman dilimi değeri yalnızca kapanış zamanından sonra eşlenir; test: gelecek mum değişince geçmiş değişmez | V0.3 |
| Rejim / confluence / mum anatomisi | `agents/regime.py` (kıyas) | IDEA | Sabit eşik yerine ölçülebilir, "belirsiz" sınıflı rejim | V0.3 |
| `examples/webhook_receiver.py` | `api/webhook.py` | REWRITE | Header token, `hmac.compare_digest`, ts penceresi, nonce, boyut limiti, localhost, atomik yazım | V0.9 (opsiyonel) |

## ta-lib-python (BSD-2)

| Kaynak | Hedef | Eylem | Not | Aşama |
|---|---|---|---|---|
| `talib` paketi (PyPI wheel / Termux'ta derleme) | `features/backends/talib_backend.py` | ORACLE (opsiyonel bağımlılık) | Kod kopyalanmaz; kuruluysa kullanılır, yoksa saf Python | V0.3 |
| `tests/test_stream.py` batch=stream eşitlik yaklaşımı | `tests/` | REWRITE | Kendi indikatörlerimiz için aynı test deseni (yapıldı: `tests/v01/test_indicators.py`) | V0.1 ✔ |

## Vibe-Trading

Arşiv yüklenmediği için eşleme yapılamadı. Bkz. SOURCE_AUDIT.md §7.
