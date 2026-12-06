# PERFORMANCE

> **No FPS, frame-time, battery or temperature has been measured on any device.** The only environments available were a
> headless container and software renderers (llvmpipe/lavapipe) whose speed says nothing about phones.

## Measured (headless, `test_performance`, informational)
* Scene statistics at the default preset: 789 nodes, 227 meshes, 10 lights, 143 collision objects; **1 shadow-casting light** (flashlight).
* Only 3 scripts run per-frame callbacks while idle (Player, InteractionManager, GameManager); anomalies, ambience, lights flicker, lift and autosave use Timers/Tweens. The touch UI redraws only when state changes.
* 4 scene reloads: object count (1923→1926) roughly flat; static memory 59.2→59.7 MB headless in the last run (was flat in earlier runs — not investigated); note static memory is higher than the 31 MB seen under Godot 4.3 (different engine version; not investigated) — no runtime leak observed.

## Design measures for mobile
* **Renderer (changed in 0.3.3):** phones default to the Compatibility renderer (OpenGL ES 3) because the Mobile/Vulkan path closed the game on one Mali-G720 phone; Mobile stays the desktop/dev renderer and an opt-in on phones. Earlier text follows. Mobile (Vulkan) with automatic OpenGL fallback. Evaluation (software renderers, Godot 4.7): `tools/light_zone_probe.gd` — mean luminance inside rooms with only corridor lights on: Forward+ / Mobile / Compatibility all stayed dark (electrical room 0.0015 on all three), corridor control lit (0.34 / 0.31 / 0.37) → light zones work in all three; Mobile chosen as the default for Android (cheaper than Forward+, supports Vulkan features), Compatibility kept as fallback. Must be re-checked on real GPUs.
* **Graphics profiles** (Settings → Graphics):

| Profile | Shadows | MSAA | 3D render scale |
|---|---|---|---|
| Low (Android default) | off | off | 0.67 |
| Medium (desktop default) | flashlight only | off | 0.85 |
| High | all fixtures | 2× | 1.00 |

* **FPS cap:** 30 or 60 (`Engine.max_fps`), Android default 30 (battery/heat). UI is rendered at full resolution; only the 3D viewport is scaled.
* Level geometry is boxes with a handful of shared triplanar materials; fixture shadows are off except on High; lights use `light_cull_mask` zones instead of shadow maps to stop light leaking.
* Pooled audio players (4×2D, 12×3D); WAV placeholders are short loops.
* Export: arm64-v8a only; release template (file sizes: debug APK ≈ 86 MB built from the debug template, release AAB ≈ 28 MB; sizes are facts of these builds, not a store-size estimate).

## Device test kit (V0.2)
Settings → Graphics → **Performance overlay + log**. On: the HUD shows fps, CPU (process) ms, physics ms, draw calls, primitives, objects, static/video memory; and `PerfLogger` writes `user://perf_log.csv` (rewritten each session; one row per second, flushed every 5 rows, max 4 h). Header lines `# key=value` carry model, OS, GPU, renderer/driver, preset, render scale, FPS cap, shadows, MSAA, window size, `user_dir`.

Fetch the log from a USB-debugging phone with the **debug APK** (debuggable, so `run-as` works):
```bash
adb install -r build/android/kat13-debug.apk
adb shell run-as app.kat13.missingfloor cat files/perf_log.csv > perf_log.csv     # if user:// is the internal dir
adb pull /sdcard/Android/data/app.kat13.missingfloor/files/perf_log.csv            # if user:// is the external app dir
```
(The log header's `# user_dir=` shows which one; this was **not** checked on a device.) Battery/thermals are not available from GDScript, so record them next to a run:
```bash
adb shell dumpsys battery | grep -E "level|temperature"     # tenths of °C
adb shell dumpsys thermalservice | head -40
adb shell dumpsys gfxinfo app.kat13.missingfloor framestats   # frame-time distribution (1 % lows)
```
Suggested run: each profile (Low/Med/High) × 30/60 FPS, 10 minutes walking the corridor, then paste the min/avg fps and the battery/temperature delta into TEST_REPORT.md.

## To do (needs devices)
Profile on low/mid/high phones with Godot's monitors + Android GPU profiler: FPS and 1 % lows per profile, draw calls, memory, 20-minute thermal run, battery % per 10 minutes at 30 vs 60 FPS. Record the numbers here only when measured.
