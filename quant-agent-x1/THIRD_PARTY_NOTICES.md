# THIRD_PARTY_NOTICES

QUANT AGENT X1 PROFESSIONAL — sürüm 0.1.1

## Durum (V0.1)

V0.1 itibarıyla aşağıdaki projelerden **hiçbir kaynak kod satırı** bu depoya kopyalanmamıştır.
Bu depodaki kod (prototipler, scriptler, testler) sıfırdan yazılmıştır. Aşağıdaki projeler
**fikir ve tasarım referansı** olarak incelenmiştir; ayrıntılı eşleme `docs/SOURCE_MAP.md`'dedir.

| Proje | Lisans | Telif | Kullanım biçimi (V0.1) |
|---|---|---|---|
| ai-trading-strategy-agents | MIT | Copyright (c) 2026 roan-maverick | İnceleme + denetim scripti ile test (kod kopyalanmadı) |
| ai-hedge-fund | MIT | Copyright (c) 2024 Virat Singh | İnceleme + test çalıştırma |
| tradingview-indicator-for-ai-agents ("AI Agent Lens") | MIT | Copyright (c) 2026 roan-maverick | Pivot onay mantığı fikri → `prototypes/qax_proto/pivots.py` (yeniden yazım) |
| TradingAgents (TypeScript) | Apache License 2.0 | Copyright 2026 Tauric Research | Mimari fikir referansı |
| FinRobot | Apache License 2.0 (NOTICE dosyası ile) | Copyright © 2024-2026 AI4Finance Foundation. "FinRobot" ve "AI4Finance" AI4Finance Foundation'ın ticari markalarıdır. | Mimari fikir referansı |
| ta-lib-python | BSD 2-Clause | Copyright (C) 2012-2013 Silfur Capital, LLC | Opsiyonel çalışma zamanı bağımlılığı ve test referansı (kod kopyalanmadı) |
| TA-Lib (C) | BSD 3-Clause | TA-Lib contributors | ta-lib-python aracılığıyla, opsiyonel |

## Veri

- **Historical XAUUSD data: EV Trading Labs** (https://evtradelabs.com/data) — "Free use with
  attribution to EV Trading Labs". Ham veri bu depoyla dağıtılmaz.
- **Live/recent XAU/USD data: Twelve Data** — kullanıcının API planı ve kullanım şartları geçerlidir.
- **Faiz serisi (V0.5, yalnızca swap/finansman maliyeti):** Board of Governors of the Federal Reserve
  System (US), Federal Funds Effective Rate [DFF], retrieved from FRED, Federal Reserve Bank of
  St. Louis (https://fred.stlouisfed.org/series/DFF). Anahtarsız CSV uç noktası; ham veri depoyla
  dağıtılmaz (`main.py sync-fred` ile kullanıcı indirir).

## V0.5 notu

`qax/dsl` (beyaz listeli ifade dili) ATSA'nın (ai-trading-strategy-agents, MIT) "Python AST'sini
beyaz listeyle doğrula, eval kullanma" **fikrinden** esinlenerek sıfırdan yazıldı; kaynak kod satırı
kopyalanmadı (ATSA'nın değerlendiricisi yerine sütun bazlı, nedensel ve tip denetimli kendi
derleyicimiz). Bu yüzden lisans metni eklenmesi gerekmedi; `docs/SOURCE_MAP.md` satırı güncellendi.

## Çalışma zamanı bağımlılıkları (opsiyonel, kurulursa)

numpy (BSD-3), TA-Lib (BSD-2/BSD-3), starlette (BSD-3), uvicorn (BSD-3), h11 (MIT),
anyio (MIT), httpx (BSD-3), pytest (MIT), tzdata (Apache-2.0), psutil (BSD-3).
Bu paketler depoyla birlikte dağıtılmaz; kullanıcı tarafından `pip`/`pkg` ile kurulur.

## Gelecek sürümler için kural

Bir kaynak projeden kod uyarlandığında:
1. Uyarlanan dosyanın başına kaynak yol + telif + lisans adı yazılır.
2. Bu dosyaya ilgili projenin **tam lisans metni** eklenir (MIT için tam izin metni;
   Apache-2.0 için lisans + varsa NOTICE içeriği).
3. `docs/SOURCE_MAP.md` satırı "ADAPT ✔ (dosya yolu)" olarak güncellenir.
