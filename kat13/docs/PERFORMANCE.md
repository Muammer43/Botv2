# PERFORMANCE

> **No FPS, frame-time, battery or temperature has been measured on any device.** The only environments available were a
> headless container and software renderers (llvmpipe/lavapipe) whose speed says nothing about phones.

## Measured (headless, `test_performance`, informational)
* Scene statistics at the default preset: 753 nodes, 226 meshes, 10 lights, 137 collision objects; **1 shadow-casting light** (flashlight).
* Only 3 scripts run per-frame callbacks while idle (Player, InteractionManager, GameManager); anomalies, ambience, lights flicker, lift and autosave use Timers/Tweens. The touch UI redraws only when state changes.
* 4 scene reloads: object count (1883→1886) and static memory (56.6 MB, headless) flat; note static memory is higher than the 31 MB seen under Godot 4.3 (different engine version; not investigated) — no runtime leak observed.

## Design measures for mobile
* **Renderer:** Mobile (Vulkan) with automatic OpenGL fallback. Evaluation (software renderers, Godot 4.7): `tools/light_zone_probe.gd` — mean luminance inside rooms with only corridor lights on: Forward+ / Mobile / Compatibility all stayed dark (electrical room 0.0015 on all three), corridor control lit (0.34 / 0.31 / 0.37) → light zones work in all three; Mobile chosen as the default for Android (cheaper than Forward+, supports Vulkan features), Compatibility kept as fallback. Must be re-checked on real GPUs.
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

## To do (needs devices)
Profile on low/mid/high phones with Godot's monitors + Android GPU profiler: FPS and 1 % lows per profile, draw calls, memory, 20-minute thermal run, battery % per 10 minutes at 30 vs 60 FPS. Record the numbers here only when measured.
