# QUANT AGENT X1 PROFESSIONAL

Otonom strateji araştırma ve paper trading sistemi (XAU/USD, Android/Termux hedefli).

**Mevcut sürüm: 0.5.0 — V0.5 Strategy Discovery.** Veri katmanı (V0.2), geliştirme verisinde piyasa
araştırması (V0.3), maliyetli ve risk kurallı backtest motoru (V0.4, V0.5'te FRED tarihsel faizli
swap) ve güvenli DSL + Strategy DNA + kalıcı deneme kaydıyla offline strateji keşfi (V0.5) çalışır
durumda. Bu sürümde hâlâ **doğrulanmış strateji, paper trading döngüsü veya web terminali yoktur.**
V0.5 keşfinde 163 adayın hiçbiri geliştirme taramasını geçmedi. Paper sermaye: 10.000 $.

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
| `reports/v0.2/V0.2_TEST_REPORT.md` | V0.2 test ve gerçek veri sonuçları |
| `reports/v0.3/V0.3_TEST_REPORT.md`, `MARKET_RESEARCH_DEV.md` | V0.3 testleri ve piyasa araştırması bulguları |
| `reports/v0.4/V0.4_TEST_REPORT.md`, `BACKTEST_REFERENCE_DEV.md` | V0.4 motor testleri ve referans backtestler |
| `reports/v0.5/V0.5_TEST_REPORT.md`, `DISCOVERY_DEV.md` | V0.5 DSL/DNA/keşif testleri, FRED swap etkisi, keşif sonuçları |

## V0.2 kullanım

```bash
cd quant-agent-x1
python3 -m pip install -r requirements.txt pytest
cp .env.example .env && chmod 600 .env          # TWELVEDATA_API_KEY ekleyin
python3 -m pytest tests/                        # ağ gerekmez
python3 main.py import-evtl evtradelabs-data-2026-12-05.zip
python3 main.py sync-td                          # 2026-12-02 → son kapanmış mum
python3 main.py fit-spread && python3 main.py quality-report
python3 main.py split-verify                     # config/data_split.lock.json ile karşılaştırır
python3 main.py backup && python3 main.py status
python3 main.py research                         # V0.3: yalnızca geliştirme verisi → reports/v0.3
python3 main.py sync-fred                        # V0.5: FRED DFF faiz geçmişi (swap modeli; anahtar gerekmez)
python3 main.py backtest-ref                     # V0.4: referans backtestler (geliştirme verisi) → reports/v0.4
python3 main.py discover --seed 0                # V0.5: offline strateji keşfi (yalnızca geliştirme verisi) → reports/v0.5
python3 main.py ledger                           # kalıcı deneme kaydı sayıları
```

Termux: `sh scripts/install_termux.sh` (önce okuyun; cihazda henüz doğrulanmadı).

## V0.1 kontrolleri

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
