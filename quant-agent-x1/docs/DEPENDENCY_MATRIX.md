# DEPENDENCY_MATRIX

Sürüm 0.1.0. İlke: **çekirdek (trader + risk + backtest + veri) yalnızca Python standart
kütüphanesiyle çalışabilmeli.** Her ek bağımlılık ya hızlandırıcıdır (yoksa saf Python yolu
devreye girer ve sonuç eşitliği testlerle korunur) ya da tek bir alt sistemle sınırlıdır.

## 1. QUANT AGENT X1 planlanan bağımlılıkları

| Paket | Rol | Katman | Zorunlu? | Lisans | Termux kurulumu | Risk | Fallback |
|---|---|---|---|---|---|---|---|
| Python 3.11–3.14 | Çalışma zamanı | Hepsi | Evet | PSF | `pkg install python` (3.14.10) | Düşük | – |
| sqlite3 (stdlib) | Kalıcı depolama | Hepsi | Evet | Public domain | python ile gelir | Düşük | – |
| zoneinfo + **tzdata** | Seans/DST | Veri, araştırma | Evet | Apache-2.0 (tzdata) | `pip install tzdata` (saf Python) | Düşük | – |
| numpy | Vektör hesap | Araştırma, backtest hızlandırma | Önerilen | BSD-3 | `pkg install python-numpy` | Düşük | Saf Python |
| TA-Lib (python) | İndikatör hızlandırıcı + test oracle | Features | Hayır | BSD-2 (+ C: BSD-3) | `pkg install ta-lib clang && pip install TA-Lib` (**doğrulanmadı**) | Orta (derleme) | Saf Python (parite testli) |
| starlette | Web backend (ASGI) | API | Web için evet | BSD-3 | `pip install starlette` (saf Python) | Düşük | – |
| uvicorn (h11 ile, `[standard]` olmadan) | ASGI sunucu | API | Web için evet | BSD-3 | `pip install uvicorn` | Düşük | – |
| fastapi + pydantic v2 | Alternatif web | API | Hayır | MIT | pydantic-core Rust derlemesi (**doğrulanmadı**) | **Yüksek** | Starlette |
| psutil | RAM/CPU metrikleri | Monitoring | Hayır | BSD-3 | `pkg install python-psutil` | Düşük | `/proc` okuma |
| httpx | Test istemcisi | Test | Test için | BSD-3 | pip (saf Python) | Düşük | – |
| pytest | Test | Test | Test için | MIT | pip | Düşük | – |
| pandas / scipy | Araştırma raporu, ek istatistik | Research | Hayır | BSD-3 | pkg mevcut | Orta (boyut) | NumPy/stdlib |
| LLM sağlayıcı SDK'ları | — | — | **Hayır** | – | – | – | Doğrudan HTTPS (`urllib`/httpx) ile OpenAI-uyumlu, Anthropic, Gemini istemcisi; SDK bağımlılığı yok |
| Grafik: TradingView Lightweight Charts | Mum grafiği | Frontend | Web için | Apache-2.0 (atıf koşulu — V0.9'da teyit) | Statik JS dosyası | Düşük | – |

**Bilinçli olarak dışlananlar:** polars, numba (Termux'ta paket yok, Rust/LLVM derlemesi),
LangChain / AutoGen / pydantic-ai / Vercel AI SDK (ağır, sık kırılan API'ler), BackTrader
(sıfır maliyet varsayımı, bakım durumu), Electron, Docker, Node.js çalışma zamanı, yfinance.

## 2. Kaynak projelerin bağımlılıkları (inceleme özeti)

| Proje | Doğrudan bağımlılık | Derleme gerektiren | Termux sorunu | Not |
|---|---|---|---|---|
| ATSA | numpy, polars, httpx, pydantic, typer, rich, pyyaml, numba | polars (Rust), numba/llvmlite, pydantic-core | polars, numba hazır yok | numba yoksa saf Python fallback var (yavaş) |
| ai-hedge-fund | langchain-* (5), pandas, numpy, scipy, pydantic, rich, textual, matplotlib, requests, x402 (ops.) | pydantic-core, pandas/scipy (pkg var) | LangChain zinciri ağır | Yalnızca fikir alınıyor |
| FinRobot desktop | pydantic-ai, fastapi, aiosqlite, yfinance, edgartools, keyring, matplotlib, jinja2, ddgs, rank-bm25 | pydantic-core | keyring Android'de backend yok | Yalnızca fikir |
| FinRobot autogen | pyautogen, langchain==0.1.20, aiohttp==3.8.5, marker-pdf, unstructured… | çok | Eski sabit sürümler, CVE riski | Reddedildi |
| TradingAgents | ai, @ai-sdk/*, zod, ink, react, pdfkit, yahoo-finance2… (Node ≥22, Bun) | – | Node ağırlığı | Yalnızca fikir |
| TA-Lib python | numpy, Cython (build), TA-Lib C | Evet | C lib pkg'de var | Opsiyonel |
| TV Lens | Yok (Pine + stdlib) | – | – | – |

## 3. Tedarik zinciri kuralları

1. `requirements.txt` yalnızca çekirdek + web için sabitlenmiş sürümler içerecek (V0.2'den itibaren
   hash'li `requirements.lock`).
2. Opsiyonel hızlandırıcılar ayrı dosyada (`requirements-optional.txt`); kurulmamaları hiçbir
   testi başarısız yapmaz, yalnızca `skipped` yapar.
3. Kurulum scripti hiçbir paketi `curl | sh` ile kurmaz; yalnızca `pkg` ve `pip`.
4. Kaynak arşivlerden kod kopyalandığında dosya başlığına lisans + kaynak yolu yazılır.
