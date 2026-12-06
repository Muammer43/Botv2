#!/usr/bin/env python3
"""Generate KAT 13 placeholder textures and sounds (deterministic, original, CC0).

Everything produced here is synthesized from noise and sine waves by this script,
so there is no third-party material and no licensing risk. These are PLACEHOLDERS:
they are meant to be replaced by authored art/audio (see ASSET_LICENSES.md).

Requirements: python3, numpy, Pillow.   Usage:  python3 tools/generate_placeholder_assets.py
"""
import wave
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
TEX = ROOT / "assets" / "textures"
SFX = ROOT / "assets" / "audio" / "sfx"
AMB = ROOT / "assets" / "audio" / "ambience"
for d in (TEX, SFX, AMB):
    d.mkdir(parents=True, exist_ok=True)

SR = 22050
rng = np.random.default_rng(1313)  # fixed seed -> reproducible files


# --------------------------------------------------------------------------- helpers
def periodic_noise(shape, cutoff=None, power=0.0):
    """Tileable noise: filter white noise in the Fourier domain (inherently periodic)."""
    white = rng.standard_normal(shape)
    spec = np.fft.fft2(white)
    fy = np.fft.fftfreq(shape[0])[:, None]
    fx = np.fft.fftfreq(shape[1])[None, :]
    r = np.sqrt(fx * fx + fy * fy) + 1e-6
    filt = r ** (-power)
    if cutoff:
        filt = filt * (r < cutoff)
    out = np.real(np.fft.ifft2(spec * filt))
    out -= out.mean()
    return out / (np.abs(out).max() + 1e-9)


def save_png(name, arr):
    arr = np.clip(arr, 0.0, 1.0)
    Image.fromarray((arr * 255).astype(np.uint8)).save(TEX / name, optimize=True)


def make_textures():
    n = 256
    # Dirty plaster wall: warm grey-green paint with stains.
    low = periodic_noise((n, n), cutoff=0.04, power=1.0)
    fine = periodic_noise((n, n), power=0.3)
    base = np.array([0.52, 0.50, 0.42])
    img = base[None, None, :] + 0.10 * low[..., None] + 0.035 * fine[..., None]
    save_png("plaster_wall.png", img)

    # Floor tiles: 4x4 tiles, checker tint + grout + per-tile variation.
    t = 4
    tile = n // t
    img = np.zeros((n, n, 3))
    for ty in range(t):
        for tx in range(t):
            tint = 0.34 if (tx + ty) % 2 == 0 else 0.28
            v = tint + rng.normal(0, 0.012)
            img[ty * tile:(ty + 1) * tile, tx * tile:(tx + 1) * tile] = [v * 1.05, v, v * 0.85]
    img += 0.045 * periodic_noise((n, n), power=0.5)[..., None]
    g = 3
    for k in range(t):
        img[k * tile:k * tile + g, :] = 0.12
        img[:, k * tile:k * tile + g] = 0.12
    save_png("floor_tiles.png", img)

    # Ceiling: off-white panels with seams.
    img = 0.62 + 0.04 * periodic_noise((n, n), power=0.6)[..., None] * np.ones(3)
    half = n // 2
    for k in (0, half):
        img[k:k + 2, :] = 0.35
        img[:, k:k + 2] = 0.35
    img[..., 2] -= 0.03
    save_png("ceiling_panel.png", img)

    # Dark wood with long grain.
    grain = periodic_noise((n, n), power=0.4)
    stretch = np.repeat(grain[:, ::16], 16, axis=1)[:, :n]
    img = np.array([0.30, 0.19, 0.11])[None, None, :] + 0.07 * stretch[..., None] + 0.02 * grain[..., None]
    save_png("wood_dark.png", img)

    # Brushed dark metal.
    m = periodic_noise((n, n), power=0.2)
    streak = np.repeat(m[:, ::24], 24, axis=1)[:, :n]
    img = 0.30 + 0.05 * streak[..., None] * np.ones(3) + 0.02 * m[..., None]
    save_png("metal_dark.png", img)

    # Monitor static (placeholder for camera feeds, V0.3).
    st = rng.random((128, 128))
    save_png("screen_static.png", np.stack([st * 0.6, st * 0.7, st * 0.65], axis=-1))


def write_wav(path, x, sr=SR):
    x = np.asarray(x, dtype=np.float64)
    peak = np.abs(x).max()
    if peak > 0:
        x = x / peak * 0.89
    data = (np.clip(x, -1, 1) * 32767).astype("<i2")
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(sr)
        w.writeframes(data.tobytes())


def tvec(dur):
    return np.arange(int(SR * dur)) / SR


def band(x, lo, hi):
    """Circular FFT band-pass (keeps loops seamless)."""
    spec = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1 / SR)
    mask = np.ones_like(f)
    mask[f < lo] = 0
    if hi:
        mask[f > hi] = 0
    return np.fft.irfft(spec * mask, len(x))


def env_exp(n, tau):
    return np.exp(-np.arange(n) / (SR * tau))


def fade(x, ms=4):
    k = int(SR * ms / 1000)
    x = x.copy()
    x[:k] *= np.linspace(0, 1, k)
    x[-k:] *= np.linspace(1, 0, k)
    return x


def make_audio():
    # --- loops (integer cycles over the duration => seamless)
    t = tvec(10.0)
    rumble = band(rng.standard_normal(len(t)), 20, 180)
    rumble /= np.abs(rumble).max()
    hum50 = np.sin(2 * np.pi * 50 * t) + 0.5 * np.sin(2 * np.pi * 100 * t) + 0.2 * np.sin(2 * np.pi * 150 * t)
    air = band(rng.standard_normal(len(t)), 300, 900) * 0.08
    write_wav(AMB / "room_tone.wav", 0.7 * rumble + 0.18 * hum50 + air)

    t = tvec(4.0)
    buzz = sum(a * np.sin(2 * np.pi * f * t) for f, a in ((100, 1.0), (200, 0.45), (300, 0.3), (500, 0.12), (700, 0.08)))
    buzz += 0.05 * band(rng.standard_normal(len(t)), 2000, 6000)
    write_wav(AMB / "fluorescent_hum.wav", buzz)

    t = tvec(6.0)
    motor = band(rng.standard_normal(len(t)), 25, 140)
    motor = motor / np.abs(motor).max() + 0.6 * np.sin(2 * np.pi * 45 * t) + 0.25 * np.sin(2 * np.pi * 90 * t)
    motor *= 1 + 0.15 * np.sin(2 * np.pi * 2 * t)
    write_wav(AMB / "elevator_motor.wav", motor)

    # Muffled "syllabic" murmur: synthetic noise formants, NOT speech.
    t = tvec(5.0)
    voice = band(rng.standard_normal(len(t)), 250, 1400)
    envn = band(rng.standard_normal(len(t)), 2, 7)
    envn = np.abs(envn)
    envn /= envn.max()
    write_wav(AMB / "distant_murmur.wav", voice * envn ** 1.5)

    # --- one-shots
    for i in range(4):
        n = int(SR * 0.32)
        th = band(rng.standard_normal(n), 60, 320 + 60 * i) * env_exp(n, 0.05)
        thud = np.sin(2 * np.pi * (95 + 14 * i) * np.arange(n) / SR) * env_exp(n, 0.04)
        click = band(rng.standard_normal(n), 1800, 5000) * env_exp(n, 0.006) * 0.35
        write_wav(SFX / f"footstep_{i + 1}.wav", fade(th * 1.0 + thud * 0.8 + click))

    # door open: creak = swept saw + vibrato, band-passed, plus latch click
    n = int(SR * 1.1)
    tt = np.arange(n) / SR
    freq = 150 + 90 * (tt / 1.1) ** 0.8 + 6 * np.sin(2 * np.pi * 9 * tt)
    phase = 2 * np.pi * np.cumsum(freq) / SR
    saw = 2 * ((phase / (2 * np.pi)) % 1.0) - 1
    creak = band(saw, 300, 2500) * np.sin(np.pi * tt / 1.1) ** 0.7
    latch = np.zeros(n)
    k = int(SR * 0.03)
    latch[:k] = band(rng.standard_normal(k), 800, 6000) * env_exp(k, 0.006)
    write_wav(SFX / "door_open.wav", fade(creak * 0.5 + latch * 0.7))

    n = int(SR * 0.55)
    slam = band(rng.standard_normal(n), 50, 400) * env_exp(n, 0.07)
    body = np.sin(2 * np.pi * 70 * np.arange(n) / SR) * env_exp(n, 0.09)
    latch = np.zeros(n)
    k = int(SR * 0.04)
    latch[int(SR * 0.05):int(SR * 0.05) + k] = band(rng.standard_normal(k), 900, 5000) * env_exp(k, 0.008)
    write_wav(SFX / "door_close.wav", fade(slam + body * 0.9 + latch * 0.4))

    n = int(SR * 0.5)
    rattle = np.zeros(n)
    for off in (0.0, 0.11, 0.2, 0.34):
        s = int(SR * off)
        k = int(SR * 0.05)
        rattle[s:s + k] += band(rng.standard_normal(k), 700, 4500) * env_exp(k, 0.012)
    write_wav(SFX / "door_locked.wav", fade(rattle))

    n = int(SR * 0.45)
    un = np.zeros(n)
    for off, f in ((0.0, 1700), (0.17, 1300)):
        s = int(SR * off)
        k = int(SR * 0.1)
        tk = np.arange(k) / SR
        un[s:s + k] += (np.sin(2 * np.pi * f * tk) + 0.4 * band(rng.standard_normal(k), 1500, 6000)) * env_exp(k, 0.02)
    write_wav(SFX / "door_unlock.wav", fade(un))

    n = int(SR * 0.9)
    tk = np.arange(n) / SR
    key = sum(np.sin(2 * np.pi * f * tk) * env_exp(n, d) for f, d in ((2300, 0.12), (3100, 0.09), (4200, 0.05), (1700, 0.2)))
    write_wav(SFX / "key_pickup.wav", fade(key))

    n = int(SR * 0.07)
    clk = band(rng.standard_normal(n), 900, 7000) * env_exp(n, 0.008)
    write_wav(SFX / "flashlight_click.wav", fade(clk, 1))
    write_wav(SFX / "ui_click.wav", fade(clk * 0.8, 1))
    n = int(SR * 0.05)
    write_wav(SFX / "ui_hover.wav", fade(band(rng.standard_normal(n), 2000, 8000) * env_exp(n, 0.006), 1))

    n = int(SR * 0.5)
    tk = np.arange(n) / SR
    ok = (np.sin(2 * np.pi * 660 * tk) * (tk < 0.12) + np.sin(2 * np.pi * 880 * tk) * (tk >= 0.12)) * env_exp(n, 0.18)
    write_wav(SFX / "report_ok.wav", fade(ok))
    bad = (np.sin(2 * np.pi * 150 * tk) + 0.5 * np.sign(np.sin(2 * np.pi * 75 * tk))) * env_exp(n, 0.2)
    write_wav(SFX / "report_fail.wav", fade(bad * 0.6))

    n = int(SR * 0.9)
    tk = np.arange(n) / SR
    clack = band(rng.standard_normal(n), 100, 3000) * env_exp(n, 0.02) * (tk < 0.15)
    down = np.sin(2 * np.pi * np.cumsum(100 * np.exp(-tk * 4)) / SR) * env_exp(n, 0.35)
    write_wav(SFX / "power_off.wav", fade(clack + 0.8 * down))
    up = np.sin(2 * np.pi * np.cumsum(40 + 60 * (1 - np.exp(-tk * 5))) / SR) * (1 - np.exp(-tk * 6)) * env_exp(n, 0.6)
    write_wav(SFX / "power_on.wav", fade(clack + 0.7 * up))

    n = int(SR * 1.2)
    th = band(rng.standard_normal(n), 30, 200) * env_exp(n, 0.25)
    write_wav(SFX / "distant_thud.wav", fade(th + np.sin(2 * np.pi * 55 * np.arange(n) / SR) * env_exp(n, 0.3)))

    # --- V0.1 Android: lift sounds (appended last so earlier assets stay byte-identical)
    n = int(SR * 1.6)
    tk = np.arange(n) / SR
    ding = sum(np.sin(2 * np.pi * f * tk) * env_exp(n, d) for f, d in ((880, 0.5), (1320, 0.35), (2640, 0.12)))
    write_wav(SFX / "lift_ding.wav", fade(ding * 0.7))
    n = int(SR * 1.4)
    tk = np.arange(n) / SR
    slide = band(rng.standard_normal(n), 60, 900) * (0.4 + 0.6 * np.sin(np.pi * np.clip(tk / 1.4, 0, 1))) * 0.9
    slide += np.sin(2 * np.pi * 48 * tk) * 0.25
    write_wav(SFX / "lift_doors.wav", fade(slide))
    # --- V0.2: three muffled knocks behind a door
    n = int(SR * 1.3)
    kn = np.zeros(n)
    for off in (0.0, 0.32, 0.64):
        st = int(SR * off)
        k = int(SR * 0.16)
        tk2 = np.arange(k) / SR
        kn[st:st + k] += (band(rng.standard_normal(k), 80, 700) * 1.2 + np.sin(2 * np.pi * 140 * tk2)) * env_exp(k, 0.03)
    write_wav(SFX / "knock.wav", fade(kn * 0.8))


if __name__ == "__main__":
    make_textures()
    make_audio()
    print("placeholder assets written to", ROOT / "assets")
