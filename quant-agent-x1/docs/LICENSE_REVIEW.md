# LICENSE_REVIEW

Sürüm 0.1.0. Hukuki danışmanlık değildir; lisans dosyalarının okunmasıyla yapılmış teknik
değerlendirmedir. Proje lisansı henüz seçilmedi (kullanıcı kararı; öneri: MIT veya Apache-2.0 —
ikisi de aşağıdaki tüm kaynaklarla uyumlu).

| Kaynak | Lisans (dosyadan) | Telif | Kod alırsak yükümlülük | Ek koşul | Uyum |
|---|---|---|---|---|---|
| ai-trading-strategy-agents | MIT | © 2026 roan-maverick | Telif + izin metnini kopyalanan kodla birlikte dağıtmak | – | ✅ |
| ai-hedge-fund | MIT | © 2024 Virat Singh | Aynı (MIT) | – | ✅ (yalnızca fikir planlanıyor) |
| tradingview-indicator-for-ai-agents | MIT | © 2026 roan-maverick | Aynı (MIT) | TradingView platform şartları Pine scripti için geçerli; biz Pine kodunu dağıtmıyoruz | ✅ |
| TradingAgents (TS) | Apache-2.0 | Tauric Research (SPDX başlıkları) | Kod kopyalanırsa: lisans metni, değişiklik bildirimi, varsa NOTICE | Arşivde ayrıca `licenses/OFL-*.txt` (fontlar — kullanmayacağız) | ✅ (yalnızca fikir/yeniden yazım) |
| FinRobot | Apache-2.0 + **NOTICE** + **TRADEMARK_POLICY** | © 2024-2026 AI4Finance Foundation | Kod alınırsa NOTICE korunmalı; değişiklik bildirimi | "FinRobot" ve "AI4Finance" ticari markaları ürün adında/pazarlamada **kullanılamaz** | ✅ (yalnızca fikir) |
| ta-lib-python | BSD-2-Clause | © 2012-2013 Silfur Capital / J. Benediktsson | Dağıtırsak telif ve şartlar | TA-Lib C kütüphanesi BSD-3 (ayrı) | ✅ (opsiyonel bağımlılık, kod kopyalanmıyor) |
| Vibe-Trading | — | — | — | Arşiv yüklenmedi | ⚠️ İncelenemedi |

## Yeniden yazım ve atıf politikası

- **REWRITE** olarak işaretlenen bileşenler fikir/algoritma düzeyinde alınır; kod sıfırdan yazılır.
  Telif hakkı fikirleri korumaz, yine de iyi uygulama gereği kaynak `THIRD_PARTY_NOTICES.md`'de
  atıflanır.
- **ADAPT** olarak işaretlenen bileşenler (ATSA DSL, metrikler, indikatörler — hepsi MIT)
  kopyalandığında: dosya başına `# Portions adapted from ai-trading-strategy-agents
  (c) 2026 roan-maverick, MIT License` başlığı + `THIRD_PARTY_NOTICES.md`'de tam MIT metni.
- Apache-2.0 kaynaklardan (FinRobot, TradingAgents) doğrudan kod kopyalanması **planlanmıyor**;
  planlanırsa önce bu belge güncellenir.

## Veri ve servis koşulları (lisans dışı ama bağlayıcı)

- **EV Trading Labs XAUUSD verisi** (manifest: `"Free use with attribution to EV Trading Labs"`,
  kaynak evtradelabs.com/data): kullanım serbest, **atıf zorunlu** → `THIRD_PARTY_NOTICES.md` ve
  web terminalinin veri kaynağı alanında "Geçmiş veri: EV Trading Labs" gösterilecek. Ham veri
  repo'ya konmaz (yeniden dağıtım koşulu manifestte açık değil).

- **Twelve Data:** API kullanım koşulları veri yeniden dağıtımını kısıtlayabilir. Bot verileri
  yalnızca yerelde saklar; repo'ya veya yedek paketine ham piyasa verisi **konmayacak**
  (V0.2'de `.gitignore` ve yedekleme kapsamı buna göre).
- **FRED:** Kamu verisi; seri bazında atıf önerilir.
- **TradingView:** Webhook entegrasyonu isteğe bağlı; TradingView aboneliği/şartları kullanıcının
  sorumluluğunda. Lightweight Charts kütüphanesinin atıf koşulu V0.9'da teyit edilecek.
- **LLM sağlayıcıları:** Kullanıcının kendi anahtarı; çıktıların kullanım şartları sağlayıcıya göre değişir.
