# QUANT AGENT X1 PROFESSIONAL

Otonom strateji araştırma ve paper trading sistemi (XAU/USD, Android/Termux hedefli).

**Mevcut sürüm: 0.1.1 — V0.1 Source Code Intelligence + geçmiş veri denetimi.** Bu sürümde çalışan bir işlem botu,
strateji, backtest motoru veya web terminali **yoktur**. V0.1 teslimatı: kaynak inceleme
belgeleri, mimari, yol haritası, uyumluluk probları ve testli teknik prototipler.

## Belgeler

| Belge | İçerik |
|---|---|
| `docs/SOURCE_AUDIT.md` | 6 arşivin kod düzeyinde incelemesi, çalıştırılmış kanıtlar, Twelve Data veri bulguları |
| `docs/SOURCE_MAP.md` | Dosya/fonksiyon düzeyinde ne alınacak / yeniden yazılacak / reddedilecek |
| `docs/ARCHITECTURE.md` | Süreç modeli, DB, zaman/takvim, maliyet modeli, doğrulama protokolü, ajanlar |
| `docs/DEVELOPMENT_ROADMAP.md` | V0.2–V1.0 kapsam ve ölçülebilir çıkış kriterleri |
| `docs/TERMUX_COMPATIBILITY.md` | Doğrulanmış / doğrulanmamış uyumluluk |
| `docs/DEPENDENCY_MATRIX.md`, `docs/LICENSE_REVIEW.md`, `THIRD_PARTY_NOTICES.md` | Bağımlılık ve lisans |
| `reports/v0.1/V0.1_TEST_REPORT.md` | Gerçek test sonuçları |
| `reports/v0.2-pre/DATA_INTAKE_REPORT.md` | EV Trading Labs geçmiş veri denetimi ve kaynak kararı |

## Hızlı kontrol

```bash
cd quant-agent-x1
python3 -m pip install pytest tzdata          # Termux: önce `pkg install python`
sh scripts/run_v01_checks.sh                   # probe + testler + benchmark (ağ gerekmez)
python3 scripts/twelvedata_probe.py            # TWELVEDATA_API_KEY gerekir (~6 kredi)
```

Termux'ta eksik opsiyonel paketler (TA-Lib, starlette, httpx) ilgili testleri **atlar**, başarısız
yapmaz. Termux cihaz sonucu için: `python3 scripts/termux_compat_check.py --json reports/v0.1/env_probe_termux.json`.

## Yasal not

Paper trading amaçlıdır; gerçek emir gönderen broker entegrasyonu kapsam dışıdır. Kârlılık
garanti edilmez; doğrulanmış avantaj yoksa sistem işlem açmadan bekleyecek şekilde tasarlanır.

## Veri kaynakları

- Geçmiş (2010-01-01 → 2026-12-01): **EV Trading Labs** XAUUSD M15 bid/ask — "Free use with attribution to EV Trading Labs".
- Güncel/canlı (2026-12-02 →): **Twelve Data**.

Ham veri depoya konmaz. Denetimi yeniden çalıştırmak için arşivi bir klasöre açıp:
`python3 -I tools/data_audit/evtradelabs_audit.py <klasör> --json reports/v0.2-pre/evtradelabs_audit.json`
