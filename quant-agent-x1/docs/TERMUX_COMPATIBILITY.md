# TERMUX_COMPATIBILITY — Android ARM64 uyumluluk durumu

Sürüm 0.1.0 · 2026-12-05

> **Önemli:** V0.1 bir Android cihazda **çalıştırılmadı**. Geliştirme ortamı x86_64 Linux
> (Python 3.13.18). Aşağıdaki "Doğrulanmış" sütunu yalnızca iki tür kanıtı kabul eder:
> (a) bu container'da gerçek çalıştırma, (b) Termux resmi paket indeksinin
> (`packages.termux.dev/apt/termux-main`, aarch64, 2026-12-05 tarihinde indirildi) içeriği.
> Bir paketin indekste bulunması **cihazda çalıştığının kanıtı değildir**; o sütun "paket mevcut"
> anlamına gelir. Cihaz doğrulaması için `scripts/termux_compat_check.py` çalıştırılmalıdır.

## 1. Termux paket indeksinden doğrulanan gerçekler

| Paket (pkg) | Sürüm (indeks) | Not |
|---|---|---|
| python | **3.14.10** | Kodumuz 3.11–3.14 uyumlu yazılmalı; 3.14 ile test edilmeli |
| python-numpy | 2.5.5 | Derleme gerekmeden kurulabilir |
| python-pandas | 3.1.2 | Opsiyonel (araştırma raporları) |
| python-scipy | 1.18.1 | Opsiyonel |
| python-psutil | 7.2.2 | RAM/CPU izleme için |
| python-pyarrow | 26.0.1 | Opsiyonel Parquet |
| python-cryptography | 51.0.1 | Uzak erişim kimlik doğrulaması gerekirse |
| python-llvmlite | 0.50.0 | **numba paketi yok** — pip ile numba derlemesi doğrulanmadı |
| ta-lib (C kütüphanesi) | 0.8.4 | Python sarmalayıcı pip ile derlenmeli (clang) — doğrulanmadı |
| sqlite | 3.54.1 | Python `sqlite3` modülü libsqlite'a bağlı |
| rust / clang | 1.100.1 / 21.1.8 | pydantic-core gibi Rust uzantılarını derlemek için (yavaş, doğrulanmadı) |
| termux-services | 0.13 | runit tabanlı servis yönetimi (`sv`) |
| nodejs | 26.14.0 | **Kullanılmayacak** (frontend build masaüstünde yapılıp statik dosya olarak gelir) |

Termux paket indeksinde **bulunmayanlar:** `python-polars`, `python-numba`, `python-pydantic-core`,
`python-uvloop`, `python-httptools`, `python-orjson`.

## 2. PyPI Android wheel durumu (2026-12-05, PyPI JSON API ile kontrol edildi)

pydantic-core, numpy, polars, numba, TA-Lib, uvloop, httptools, orjson, psutil için PyPI'da
**android etiketli wheel yok** (yalnızca manylinux/musllinux). Termux'ta `pip install` bu
paketleri **kaynaktan derlemeye** çalışır. Sonuç:

- **pydantic v2 (dolayısıyla FastAPI)** → pydantic-core Rust ile derlenmeli. Mümkün olabilir
  (Termux'ta rust var) ama uzun sürer ve kırılgandır. **[DOĞRULANMADI]**
- **polars** → Rust, çok büyük derleme. Termux için **plan dışı**.
- **numba** → llvmlite sürüm eşleşmesi + C derlemesi. **Plan dışı (opsiyonel hızlandırıcı).**

## 3. Bileşen uyumluluk matrisi

| Bileşen | Çekirdek mi? | Container'da | Termux durumu | Karar |
|---|---|---|---|---|
| Python stdlib (sqlite3, zoneinfo, asyncio, http, json, hashlib, hmac) | Evet | ✅ Çalıştı | Python paketi mevcut; zoneinfo IANA verisi **doğrulanmadı** | Çekirdek |
| SQLite WAL + eşzamanlı okuyucu/yazıcı | Evet | ✅ Test geçti | sqlite 3.54 mevcut; WAL **doğrulanmadı** | Çekirdek |
| IANA saat dilimleri (Istanbul/London/New York, DST) | Evet | ✅ Test geçti | Android tzdata Python'un standart yolunda olmayabilir → `pip install tzdata` (saf Python) önerisi | Çekirdek + `tzdata` |
| Saf Python indikatörler (`qax_proto.indicators`) | Evet | ✅ Test geçti (TA-Lib ile 1e-9 eşit) | Saf Python → uyumlu olmalı **[DOĞRULANMADI]** | Çekirdek (fallback) |
| NumPy | Neredeyse | ✅ | `pkg install python-numpy` | Önerilen (araştırma hızı) |
| TA-Lib Python | Hayır | ✅ 2092 test geçti | C lib pkg'de; sarmalayıcı derlemesi **[DOĞRULANMADI]** | Opsiyonel |
| Starlette + uvicorn (h11) | Web | ✅ health testi geçti | Saf Python → uyumlu olmalı **[DOĞRULANMADI]** | **Birincil web aday** |
| FastAPI | Web | ✅ import | pydantic-core derlemesine bağlı **[DOĞRULANMADI]** | İkincil (derlenirse) |
| psutil | İzleme | ✅ | pkg mevcut | Opsiyonel (yoksa `/proc`) |
| pandas / scipy | Araştırma | – | pkg mevcut | Opsiyonel |
| Polars / Numba | – | – | Plan dışı | Kullanılmayacak |
| Node.js / Electron / Docker | – | – | – | Kullanılmayacak |

## 4. Android arka plan kısıtları (belgeleme; cihazda test edilmedi)

- Android "Doze" ve üretici pil optimizasyonları (Samsung, Xiaomi vb.) Termux'u arka planda
  durdurabilir. Gereken adımlar: Termux için pil optimizasyonunu kapatmak, `termux-wake-lock`
  (Termux bildiriminden de yapılabilir), Termux:Boot ile açılışta başlatma (opsiyonel).
- Wake-lock pili tüketir; bot yalnızca kritik süreç (trader) için wake-lock alacak, araştırma
  işlerini şarjda/ekran açıkken çalıştırma seçeneği olacak.
- Android 12+ "phantom process killer" alt süreçleri (özellikle 32'den fazla) öldürebilir →
  **süreç sayısı az tutulacak** (3 süreç: trader, web, research-worker) ve research worker
  çoklu işlem havuzu yerine tek süreçte, parça parça (iptal edilebilir) çalışacak.
- Ağ kesintisi / uyku sonrası: veri senkronizasyonu her uyanışta eksik mumları geriye dönük
  tamamlar; tamamlanamayan veri varken işlem açılmaz (Risk Guardian veto).
- **24 saat kesintisiz çalışma garantisi verilmez**; V1.0'da gerçek cihazda uzun süreli test
  yapılmadan hiçbir süreklilik iddiası yazılmayacaktır.

## 5. Kullanıcının cihazında yapılacak V0.1 doğrulaması

```bash
pkg update && pkg install -y python python-numpy git
pip install pytest tzdata              # saf Python paketler
git clone <repo> && cd <repo>/quant-agent-x1
python3 scripts/termux_compat_check.py --json reports/v0.1/env_probe_termux.json
python3 -m pytest                       # TA-Lib / starlette yoksa ilgili testler "skipped" olur
# isteğe bağlı, uzun sürebilir:
pkg install -y ta-lib clang && pip install TA-Lib
pip install starlette uvicorn httpx
```

Üretilen `env_probe_termux.json` ve pytest çıktısı geri gönderildiğinde bu belge
"Doğrulandı (cihaz)" sütunuyla güncellenecektir.

## 6. V0.2 durumu (0.2.0)

V0.2 veri katmanı yalnızca standart kütüphane + `tzdata` kullanır (sqlite3, zipfile, gzip, json,
urllib, tomllib, zoneinfo). Derleme gerektiren bağımlılık **yoktur**.

| Ölçüm (geliştirme konteyneri, x86-64 Linux, Python 3.13) | Değer |
|---|---|
| EV arşivi içe aktarma (402.056 M15 bar, zip'ten doğrudan) | 5,5 sn; tekrar içe aktarma 6,4 sn, tepe RSS ≈ 66 MB |
| `market.db` boyutu | 52 MB |
| H1 akışlı türetme (DB'den) | 2,1 sn, tepe RSS 21 MB |
| Tüm M15'i belleğe Bar nesnesi olarak yükleme | 2,0 sn, tepe RSS 364 MB (kaçınılmalı; akışlı API kullanılır) |
| Yedek / geri yükleme (52 MB) | 0,27 sn / 0,19 sn, integrity ok |

| V0.3 `research` (221 test, M15+H1+H4 geliştirme verisi) | 28,5 sn, tepe RSS 110 MB |
| V0.4 `backtest-ref` (49 backtest, H1 60k + H4 16k bar) | 13,5 sn, tepe RSS 41 MB |
| V0.5 `backtest-ref` FRED swap ile | 13,9 sn, tepe RSS 43 MB |
| V0.5 `discover` (163 aday × 1x + 2x maliyet, H1+H4) | 67,4 sn, tepe RSS 100 MB |
| V0.5 `sync-fred` (DFF, 26.454 gözlem, 425 KB, tekrar çalıştırma) | 0,6 sn ağ dahil, tepe RSS 39 MB (tek ölçüm) |

**Cihazda doğrulanmadı.** ARM telefonlarda sürelerin 3–10× uzun olması beklenebilir (tahmin,
ölçüm değil). Cihazda: `sh scripts/install_termux.sh` → çıktıyı ve `var/env_probe_termux.json`
dosyasını gönderin.
