"""Minimal dependency-free SVG charts for research reports (static files, native <title> hover tips).

Palette: reference categorical slots 1-2 (blue, orange), light and dark steps; text uses text inks,
never series colour; one y-axis per chart; thin marks; legend only for >= 2 series.
"""

from __future__ import annotations

import math
from html import escape

W, H = 760, 340
ML, MR, MT, MB = 64, 20, 58, 56
STYLE = """<style>
.viz{--surface:#ffffff;--text:#191919;--text2:#666666;--grid:#e6e6e6;--s1:#257de0;--s2:#f47230;font-family:system-ui,-apple-system,Segoe UI,Roboto,sans-serif}
@media (prefers-color-scheme:dark){.viz{--surface:#191919;--text:#efefef;--text2:#9c9c9c;--grid:#333333;--s1:#338ced;--s2:#e76624}}
.bg{fill:var(--surface)} .t{fill:var(--text);font-size:14px;font-weight:600} .ax{fill:var(--text2);font-size:11px}
.g{stroke:var(--grid);stroke-width:1} .z{stroke:var(--text2);stroke-width:1}
.s1{fill:var(--s1);stroke:var(--s1)} .s2{fill:var(--s2);stroke:var(--s2)} .ci{stroke-width:2;fill:none}
.ln{fill:none;stroke-width:2} .band{fill:var(--text2);opacity:.12}
</style>"""


def _ticks(lo: float, hi: float, n: int = 5) -> list[float]:
    if hi <= lo:
        hi = lo + 1
    raw = (hi - lo) / n
    mag = 10 ** math.floor(math.log10(raw))
    step = min((m * mag for m in (1, 2, 2.5, 5, 10) if m * mag >= raw), default=raw)
    start = math.floor(lo / step) * step
    out, v = [], start
    while True:
        out.append(round(v, 10) + 0.0)  # + 0.0 turns -0.0 into 0.0 (no "-0" tick)
        if v >= hi - step * 1e-9:
            return out
        v += step


def _fmt(v: float) -> str:
    return f"{v:.3g}" if abs(v) < 1000 else f"{v:,.0f}"


class _Plot:
    def __init__(self, title: str, ylabel: str, ylo: float, yhi: float, note: str = ""):
        pad = (yhi - ylo) * 0.08 or 1
        self.ticks = _ticks(ylo - pad if ylo < 0 else min(0, ylo), yhi + pad)
        self.ylo, self.yhi = self.ticks[0], self.ticks[-1]
        self.parts = [f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {W} {H}" class="viz" role="img" '
                      f'aria-label="{escape(title)}">{STYLE}<rect class="bg" width="{W}" height="{H}"/>'
                      f'<text class="t" x="{ML}" y="22">{escape(title)}</text>']
        if note:
            self.parts.append(f'<text class="ax" x="{ML}" y="{H - 8}">{escape(note)}</text>')
        for t in self.ticks:
            y = self.y(t)
            self.parts.append(f'<line class="{"z" if t == 0 else "g"}" x1="{ML}" x2="{W - MR}" y1="{y:.1f}" y2="{y:.1f}"/>'
                              f'<text class="ax" x="{ML - 6}" y="{y + 4:.1f}" text-anchor="end">{_fmt(t)}</text>')
        self.parts.append(f'<text class="ax" transform="translate(14,{(MT + H - MB) / 2}) rotate(-90)" text-anchor="middle">{escape(ylabel)}</text>')

    def y(self, v: float) -> float:
        return MT + (self.yhi - v) / (self.yhi - self.ylo) * (H - MT - MB)

    def legend(self, names: list[str]) -> None:
        x = ML  # legend row under the title, never overlapping it
        for i, n in enumerate(names):
            self.parts.append(f'<rect class="s{i + 1}" x="{x}" y="32" width="10" height="10" rx="2"/>'
                              f'<text class="ax" x="{x + 14}" y="41">{escape(n)}</text>')
            x += 7 * len(n) + 34

    def svg(self) -> str:
        return "".join(self.parts) + "</svg>\n"


def bar_chart(title, labels, values, ylabel, band=None, note="", tips=None) -> str:
    lo, hi = min(values + [0] + ([-band] if band else [])), max(values + [0] + ([band] if band else []))
    p = _Plot(title, ylabel, lo, hi, note)
    n = len(labels)
    slot = (W - ML - MR) / n
    bw = max(2.0, slot - 2)
    if band:
        p.parts.append(f'<rect class="band" x="{ML}" y="{p.y(band):.1f}" width="{W - ML - MR}" height="{p.y(-band) - p.y(band):.1f}"/>')
    every = max(1, math.ceil(n / 24))
    for i, (lab, v) in enumerate(zip(labels, values)):
        x = ML + i * slot + 1
        y0, y1 = p.y(0), p.y(v)
        tip = escape(tips[i] if tips else f"{lab}: {v:.4g}")
        p.parts.append(f'<rect class="s1" x="{x:.1f}" y="{min(y0, y1):.1f}" width="{bw:.1f}" height="{max(1, abs(y1 - y0)):.1f}" rx="{min(4, bw / 2):.1f}"><title>{tip}</title></rect>')
        if i % every == 0:
            p.parts.append(f'<text class="ax" x="{x + bw / 2:.1f}" y="{H - MB + 16}" text-anchor="middle">{escape(str(lab))}</text>')
    return p.svg()


def line_chart(title, xs, ys, ylabel, xlabel="", note="", band=None) -> str:
    p = _Plot(title, ylabel, min(ys + [0]), max(ys), note)
    x0, x1 = min(xs), max(xs)
    X = lambda v: ML + (v - x0) / (x1 - x0 or 1) * (W - ML - MR)
    if band:
        p.parts.append(f'<rect class="band" x="{ML}" y="{p.y(band):.1f}" width="{W - ML - MR}" height="{p.y(-band) - p.y(band):.1f}"/>')
    pts = " ".join(f"{X(a):.1f},{p.y(b):.1f}" for a, b in zip(xs, ys))
    p.parts.append(f'<polyline class="s1 ln" points="{pts}"/>')
    for a, b in zip(xs, ys):
        p.parts.append(f'<circle cx="{X(a):.1f}" cy="{p.y(b):.1f}" r="6" fill="transparent"><title>{escape(f"{a}: {b:.4g}")}</title></circle>')
    for t in _ticks(x0, x1, 10):
        if x0 <= t <= x1:
            p.parts.append(f'<text class="ax" x="{X(t):.1f}" y="{H - MB + 16}" text-anchor="middle">{t:g}</text>')
    if xlabel:
        p.parts.append(f'<text class="ax" x="{(ML + W - MR) / 2}" y="{H - MB + 34}" text-anchor="middle">{escape(xlabel)}</text>')
    return p.svg()


def ci_chart(title, labels, series: dict, ylabel, note="") -> str:
    """series: name -> list of (mean, lo, hi). Dots with 95 % CI whiskers; <= 2 series."""
    if not labels:
        raise ValueError("ci_chart needs at least one category")
    vals = [v for s in series.values() for t in s for v in t if v is not None]
    p = _Plot(title, ylabel, min(vals + [0]), max(vals + [0]), note)
    names = list(series)
    if len(names) > 1:
        p.legend(names)
    slot = (W - ML - MR) / len(labels)
    for i, lab in enumerate(labels):
        cx = ML + slot * (i + 0.5)
        p.parts.append(f'<text class="ax" x="{cx:.1f}" y="{H - MB + 16}" text-anchor="middle">{escape(str(lab))}</text>')
        for j, name in enumerate(names):
            m, lo, hi = series[name][i]
            if m is None:
                continue
            x = cx + (j - (len(names) - 1) / 2) * 16
            cls = f"s{j + 1}"
            p.parts.append(f'<line class="{cls} ci" x1="{x:.1f}" x2="{x:.1f}" y1="{p.y(lo):.1f}" y2="{p.y(hi):.1f}"/>'
                           f'<circle class="{cls}" cx="{x:.1f}" cy="{p.y(m):.1f}" r="5" stroke="var(--surface)" stroke-width="2">'
                           f'<title>{escape(f"{name} · {lab}: {m:.3g} (95% GA {lo:.3g} … {hi:.3g})")}</title></circle>')
    return p.svg()
