"""Research families A-L as hypothesis templates (offline mode: no LLM).

A template is ONE research idea: a written market behaviour, a hypothesis, an economic or
statistical rationale and rule templates in the DSL. Its parameter grid is small and explicit;
parameter variants of one template are counted as trials of the SAME idea, never as independent
discoveries. Families whose data does not exist are disabled with the reason (K, I, L).

Rule templates are filled with numbers only (validated) and then parsed by the whitelisted DSL;
no text is ever executed.
"""

from __future__ import annotations

from dataclasses import dataclass, field


@dataclass(frozen=True)
class Template:
    id: str
    family: str
    title: str
    behaviour: str
    hypothesis: str
    rationale: str
    long_entry: str | None
    short_entry: str | None
    grid: dict                       # param -> list of values; reserved: tf, stop, target, hold
    long_exit: str | None = None
    short_exit: str | None = None
    regime: str | None = None
    source: str = "offline template (V0.5)"
    dev_observed: bool = False       # idea came from looking at development data (V0.3/V0.4)
    refs: tuple = field(default_factory=tuple)


FAMILIES = {
    "A": "Failed Auction", "B": "Volatility Compression", "C": "Liquidity Sweep", "D": "Regime Transition",
    "E": "Return Persistence", "F": "Statistical Dislocation", "G": "Session Intelligence",
    "H": "Conditional Probability", "I": "Intermarket Divergence", "J": "Adaptive Holding Period",
    "K": "Market Microstructure", "L": "Meta-Strategy",
}

DISABLED = {
    "I": "Gümüş, dolar endeksi ve reel faiz serileri veri deposunda yok; FRED DFF yalnızca finansman "
         "maliyeti için kullanılıyor. Etkinleştirmek için yayın tarihli (point-in-time) veri ve revizyon "
         "takibi gerekir.",
    "K": "Tick, işlem akışı veya emir defteri verisi yok (EV yalnızca bid/ask OHLC mumları sağlıyor). "
         "Kural gereği devre dışı.",
    "L": "Doğrulanmış temel strateji yok (doğrulama V0.6). Meta-strateji ancak doğrulanmış stratejilerin "
         "doğrulama sonuçlarıyla, final teste sızmadan kurulabilir.",
}

T = Template
TEMPLATES: list[Template] = [
    # ---------------- A. Failed Auction ----------------
    T("A1", "A", "Başarısız kırılım (fitil) dönüşü",
      "Fiyat son {n} mumun dibini/tepesini fitille aşar, sonraki mum aralığın içine geri kapanır.",
      "Aralık dışına çıkışın kabul görmemesi (fiyatın aralığa dönmesi) ters yönde {hold} mumluk pozitif beklenti üretir.",
      "Aralık uçlarında stop emirleri tetiklenir; devam eden alıcı/satıcı yoksa fiyat aralık ortasına döner "
      "(auction market theory). OHLC'den emir miktarı bilinmez; yalnızca fiyat davranışı test edilir.",
      "lag(low, 1) < lag(lowest(low, {n}), 2) and close > lag(lowest(low, {n}), 2) and close > open",
      "lag(high, 1) > lag(highest(high, {n}), 2) and close < lag(highest(high, {n}), 2) and close < open",
      {"tf": ["H1", "H4"], "n": [20, 50], "stop": [1.5, 2.5], "target": [2.0, None], "hold": [10]}),
    T("A2", "A", "Aralık dışı kapanış sonrası aralığa dönüş",
      "Bir mum {n} mumluk aralığın dışında kapanır, bir sonraki mum aralığın içinde kapanır.",
      "Kapanış bazında başarısız kırılım, aralığın diğer ucuna doğru hareketle devam eder.",
      "Kapanış bazlı kabul/ret, fitil bazlı olandan daha güçlü bir 'kabul edilmedi' sinyalidir.",
      "lag(close, 1) < lag(lowest(low, {n}), 2) and close > lag(lowest(low, {n}), 2)",
      "lag(close, 1) > lag(highest(high, {n}), 2) and close < lag(highest(high, {n}), 2)",
      {"tf": ["H1", "H4"], "n": [20, 50], "stop": [2.0], "target": [3.0, None], "hold": [10]}),
    # ---------------- B. Volatility Compression ----------------
    T("B1", "B", "Sıkışma sonrası kırılım",
      "ATR(14), {m} mumluk ortalamasının {q} katının altına iner; ardından fiyat {n} mumluk aralığı kırar.",
      "Düşük volatiliteden çıkış kırılım yönünde devam eder (volatilite genişlemesi yönlüdür).",
      "V0.3: volatilite kümelenmesi güçlü ve kalıcı; sıkışma sonrası genişleme beklenir. Yön bilgisinin "
      "olup olmadığı açık soru.",
      "lag(atr / sma(atr, {m}), 1) < {q} and close > lag(highest(high, {n}), 1)",
      "lag(atr / sma(atr, {m}), 1) < {q} and close < lag(lowest(low, {n}), 1)",
      {"tf": ["H1", "H4"], "m": [100], "q": [0.7, 0.8], "n": [10, 20], "stop": [2.0], "target": [None, 4.0], "hold": [10, 30]},
      refs=("V0.3 bulgu 2: volatilite kümelenmesi",)),
    T("B2", "B", "Sıkışma kırılımı, trend filtresiyle",
      "B1 ile aynı sıkışma; yalnızca {t} mumluk ortalamanın yönünde kırılım.",
      "Sıkışma kırılımı yalnızca üst ölçek trendle aynı yöndeyse pozitif beklenti taşır.",
      "Trend yönündeki kırılımlar daha az ters emir akışıyla karşılaşır (hipotez).",
      "lag(atr / sma(atr, 100), 1) < {q} and close > lag(highest(high, 20), 1) and close > sma(close, {t})",
      "lag(atr / sma(atr, 100), 1) < {q} and close < lag(lowest(low, 20), 1) and close < sma(close, {t})",
      {"tf": ["H1", "H4"], "q": [0.8], "t": [100, 200], "stop": [2.0], "target": [None], "hold": [10, 30]}),
    # ---------------- C. Liquidity Sweep ----------------
    T("C1", "C", "Önceki gün seviyesinin süpürülüp geri alınması",
      "Mum önceki işlem gününün dibinin (tepesinin) altına iner ama üzerinde (altında) kapanır.",
      "Önceki gün uç seviyelerinin kısa süreli aşılması ve geri alınması ters yönde kısa vadeli hareket başlatır.",
      "Önceki gün uçları yaygın izlenen seviyelerdir; aşılıp kabul görmemesi zayıf devam talebini gösterir. "
      "Gerçek emir defteri likiditesi bilinmez.",
      "low < prev_day_low and close > prev_day_low",
      "high > prev_day_high and close < prev_day_high",
      {"tf": ["H1"], "stop": [1.0, 2.0], "target": [1.5, 3.0], "hold": [6, 12]}),
    T("C2", "C", "Onaylı swing seviyesinin süpürülmesi",
      "Mum son onaylı swing dibinin (tepesinin) altına iner ve üzerinde (altında) kapanır.",
      "Onaylı pivot seviyelerinin süpürülüp geri alınması ters yönde pozitif beklenti üretir.",
      "Pivotlar 5 mum sonra onaylanır (gecikmeli, look-ahead yok); seviye karar anında biliniyor.",
      "low < swing_low and close > swing_low",
      "high > swing_high and close < swing_high",
      {"tf": ["H1", "H4"], "stop": [1.5], "target": [2.0, None], "hold": [5, 15]}),
    # ---------------- D. Regime Transition ----------------
    T("D1", "D", "Yataydan trende geçiş",
      "Verimlilik oranı ER({n}) son 10 mumda ortalama {lo} altında iken {hi} üstüne çıkar ve fiyat {n} mumluk tepeyi kırar.",
      "Yatay rejimden trend rejimine geçiş anındaki kırılım devam eder.",
      "V0.3'te trend rejimi kalıcı bulunmadı; geçiş anının farklı davranıp davranmadığı test edilir.",
      "lag(sma(er({n}), 10), 1) < {lo} and er({n}) > {hi} and close > lag(highest(high, {n}), 1)",
      "lag(sma(er({n}), 10), 1) < {lo} and er({n}) > {hi} and close < lag(lowest(low, {n}), 1)",
      {"tf": ["H1", "H4"], "n": [20], "lo": [0.2], "hi": [0.35, 0.5], "stop": [2.0], "target": [None], "hold": [10, 30]},
      refs=("V0.3 bulgu 7: trend rejimi kalıcı değil",)),
    T("D2", "D", "Trend yönü değişimi (hızlı/yavaş EMA)",
      "EMA({f}) EMA({s})'yi keser ve ER(20) > {e}.",
      "Verimli bir hareketle gelen trend yönü değişimi {hold} mum devam eder.",
      "Düşük gürültülü (yüksek ER) dönüşler gerçek rejim değişimini temsil eder (hipotez).",
      "cross_above(ema(close, {f}), ema(close, {s})) and er(20) > {e}",
      "cross_below(ema(close, {f}), ema(close, {s})) and er(20) > {e}",
      {"tf": ["H1", "H4"], "f": [10], "s": [50], "e": [0.3, 0.45], "stop": [2.5], "target": [None], "hold": [20, 60]}),
    # ---------------- E. Return Persistence ----------------
    T("E1", "E", "Ardışık kapanış serisi sonrası dönüş",
      "{n} ardışık mum aynı yönde kapanır.",
      "Uzun tek yönlü seriler sonrası kısa vadede ters yönde hareket gelir.",
      "V0.3: M15'te çok kısa vadeli ortalamaya dönüş maliyet altında; H1/H4 seri koşulunda büyüklüğün "
      "maliyeti aşıp aşmadığı test edilir.",
      "count(ret < 0, {n}) >= {n}", "count(ret > 0, {n}) >= {n}",
      {"tf": ["H1", "H4"], "n": [4, 6], "stop": [2.0], "target": [None, 2.0], "hold": [3, 10]},
      refs=("V0.3 bulgu 3",)),
    T("E2", "E", "Büyük hareket sonrası devam",
      "{n} mumluk getiri, 250 mumluk dağılımında z > {z}.",
      "Olağandışı büyük getiriler aynı yönde {hold} mum devam eder (bilginin yavaş fiyatlanması).",
      "Haber/akış kaynaklı büyük hareketlerin kademeli emir icrasıyla sürmesi (hipotez).",
      "zscore(roc(close, {n}), 250) > {z}", "zscore(roc(close, {n}), 250) < -{z}",
      {"tf": ["H1", "H4"], "n": [1, 4], "z": [2.0, 3.0], "stop": [2.0], "target": [None], "hold": [5, 20]}),
    # ---------------- F. Statistical Dislocation ----------------
    T("F1", "F", "Z-skor sapması, yatay rejimde ortalamaya dönüş",
      "Fiyatın {n} mumluk ortalamadan sapması z < -{z} (z > {z}) ve ER(20) < {e}.",
      "Düşük verimlilikli (yatay) rejimde normalize sapmalar ortalamaya döner; z sıfıra gelince çıkılır.",
      "Yatay rejimde fiyat bir denge etrafında dalgalanır; trend rejimi ER filtresiyle dışlanır.",
      "zscore(close, {n}) < -{z} and er(20) < {e}", "zscore(close, {n}) > {z} and er(20) < {e}",
      {"tf": ["H1", "H4"], "n": [20, 50], "z": [2.0, 2.5], "e": [0.3], "stop": [2.0], "target": [None], "hold": [30]},
      long_exit="zscore(close, {n}) > 0", short_exit="zscore(close, {n}) < 0"),
    T("F2", "F", "Kısa RSI uç değeri",
      "RSI({n}) < {lo} (> 100-{lo}).",
      "Kısa vadeli aşırı hareketler RSI 50'ye dönene kadar geri alınır.",
      "Aşırı tek yönlü emir akışının geçici olması (likidite sağlayıcı dönüşü).",
      "rsi(close, {n}) < {lo}", "rsi(close, {n}) > 100 - {lo}",
      {"tf": ["H1", "H4"], "n": [2, 14], "lo": [10, 25], "stop": [2.0], "target": [None], "hold": [10]},
      long_exit="rsi(close, {n}) > 50", short_exit="rsi(close, {n}) < 50"),
    # ---------------- G. Session Intelligence ----------------
    T("G1", "G", "Asya aralığının Londra'da kırılması",
      "Asya seansı aralığı tamamlandıktan sonra Londra seansında fiyat aralığın dışında kapanır.",
      "Londra açılışındaki Asya aralığı kırılımı gün içi devam eder.",
      "Likiditenin Londra'da artması yön keşfini başlatır; DST ayrı ayrı (ABD/İngiltere) ele alınır.",
      "sess_london and close > asia_high and lag(close, 1) <= asia_high",
      "sess_london and close < asia_low and lag(close, 1) >= asia_low",
      {"tf": ["H1"], "stop": [1.0, 2.0], "target": [None, 2.0], "hold": [4, 8]},
      refs=("V0.3 bulgu 5: seanslar",)),
    T("G2", "G", "Asya aralığı süpürmesi Londra'da",
      "Londra seansında fiyat Asya dibinin (tepesinin) altına iner, aralığa geri kapanır.",
      "Londra açılışında Asya uçlarının süpürülmesi ters yönde hareket başlatır.",
      "Seans açılışında stop avı ve aralığa dönüş (hipotez, OHLC'den emir bilgisi yok).",
      "sess_london and low < asia_low and close > asia_low",
      "sess_london and high > asia_high and close < asia_high",
      {"tf": ["H1"], "stop": [1.0, 2.0], "target": [1.5, None], "hold": [4, 8]}),
    T("G3", "G", "New York sabahı gün yönünde devam",
      "NY saati {h}:00 mumu kapanışında fiyat gün açılışının {k}×ATR üzerinde (altında).",
      "Gün içi yerleşik yön NY sabah seansında (volatilitenin ~%40'ı) devam eder.",
      "V0.3: volatilitenin %39,6'sı NY sabahında; yön devamının maliyeti aşıp aşmadığı test edilir.",
      "hour == {h} and close > day_open + {k} * atr", "hour == {h} and close < day_open - {k} * atr",
      {"tf": ["H1"], "h": [8, 9], "k": [0.5, 1.0], "stop": [2.0], "target": [None], "hold": [4, 8]},
      refs=("V0.3 bulgu 5",)),
    T("G4", "G", "Cuma long (V0.3 gözlemi)",
      "Cuma NY {h}:00'da long, gün içinde çıkış.",
      "Cuma günü long brüt getiri pozitiftir (V0.3: +12,2 bps, q = 0,16).",
      "Hafta sonu öncesi pozisyon ayarlaması (hipotez). Fikir geliştirme verisinden geldiği için bağımsız kanıt değildir.",
      "dow == 4 and hour == {h}", None,
      {"tf": ["H1"], "h": [1, 3], "stop": [3.0], "target": [None], "hold": [12, 14]},
      dev_observed=True, refs=("V0.3 bulgu 6 (q=0,16)",)),
    # ---------------- H. Conditional Probability ----------------
    T("H1", "H", "Güçlü mum sonrası koşullu getiri",
      "Gövdesi > {k}×ATR olan ve kapanışı aralığının üst %20'sinde (alt) olan mum.",
      "Güçlü kapanışlı büyük mumlardan sonraki {hold} mumluk getiri dağılımı aynı yönde kaymıştır.",
      "Kapanışa kadar süren tek yönlü baskı, sonraki mumlarda devam eden akışa işaret edebilir.",
      "close - open > {k} * atr and close - low > 0.8 * range",
      "open - close > {k} * atr and high - close > 0.8 * range",
      {"tf": ["H1"], "k": [1.0, 1.5], "stop": [2.0], "target": [None], "hold": [1, 3, 5, 10, 20]}),
    T("H2", "H", "H4 onaylı pivot yukarı kırılımı (V0.3 ön-kayıtlı hipotez)",
      "H4 kapanışı, önceki mumda bilinen son onaylı swing tepesini yukarı keser.",
      "H4 yukarı kırılımından sonraki 5 mum pozitif fazla getiri taşır (V0.3: +7,5 bps, q = 0,17).",
      "V0.3 tek pozitif net GA'lı test; geliştirme verisinden geldiği için burada bağımsız kanıt değildir, "
      "asıl test doğrulama verisinde (V0.6).",
      "close > lag(swing_high, 1) and lag(close, 1) <= lag(swing_high, 1)", None,
      {"tf": ["H4"], "stop": [2.0], "target": [None], "hold": [5]},
      dev_observed=True, refs=("V0.3 bulgu 8", "V0.4 pivot_breakout H4 long")),
    # ---------------- J. Adaptive Holding Period ----------------
    T("J1", "J", "Koşul sürdükçe tut (ortalama üstü trend)",
      "Fiyat {n} mumluk ortalamayı ER(20) > {e} iken yukarı keser; ortalamanın altına kapanınca çıkılır.",
      "Sabit süre yerine 'giriş koşulu geçerli olduğu sürece' tutmak trend getirisini yakalar.",
      "Çıkış, hipotezin geçersizleştiği an (ölçülebilir kural) olarak tanımlanır; sabit tutma süresi yok.",
      "cross_above(close, sma(close, {n})) and er(20) > {e}",
      "cross_below(close, sma(close, {n})) and er(20) > {e}",
      {"tf": ["H1", "H4"], "n": [50, 100], "e": [0.3], "stop": [3.0], "target": [None], "hold": [200]},
      long_exit="close < sma(close, {n})", short_exit="close > sma(close, {n})"),
    T("J2", "J", "Kanal kırılımı, iz süren kanal çıkışı",
      "Fiyat {n} mumluk tepeyi kırar; {x} mumluk dip kırılınca çıkılır.",
      "Kırılım sonrası tutma süresi piyasaya göre uyarlanırsa (iz süren seviye) pozitif beklenti oluşur.",
      "Tutma süresi sabit değil, fiyatın ters yönde {x} mumluk uç seviyeyi kırmasıyla belirlenir.",
      "close > lag(highest(high, {n}), 1)", "close < lag(lowest(low, {n}), 1)",
      {"tf": ["H1", "H4"], "n": [20, 55], "x": [10, 20], "stop": [3.0], "target": [None], "hold": [300]},
      long_exit="close < lag(lowest(low, {x}), 1)", short_exit="close > lag(highest(high, {x}), 1)"),
]
