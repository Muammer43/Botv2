# PERFORMANCE

> **No FPS has been measured.** The only environment available was a container without GPU. All numbers
> below are scene statistics or headless physics timings, not rendering performance.

## Measured (headless, `test_performance`)
* Scene: ~687 nodes, 215 meshes, 9 lights, 129 collision objects.
* Shadow-casting lights at the default preset: **1** (flashlight). All fixtures only cast shadows at preset "High".
* Idle per-frame (`_process`) scripts: Player, InteractionManager, GameManager only; anomalies/ambience use Timers.
* 4 scene reloads: object count flat (≈1681–1688), static memory flat (≈31.1 MB).
* Physics tick ≈4.7 ms/tick headless (dummy renderer, shared CPU) — informational only.

## Design measures
* Level is box-built; static geometry + triplanar materials from a small shared cache. No per-frame allocations in gameplay code.
* Fluorescent flicker via Timer, not `_process`. Flashlight pivot processes only while the light is on.
* Pooled audio players (4×2D, 12×3D). Anomaly planner is a pure function executed once; one plan Timer + one Timer per active anomaly.
* Quality presets (Low/Medium/High): shadows (off / flashlight / all lights) and MSAA (off / 2× / 4×). Android/mobile defaults to Low and FOV 80.

## Renderer findings (verified in Godot 4.3 on software GL/Vulkan)
| Renderer | `light_cull_mask` zones | Flashlight with shadows | Verdict |
|---|---|---|---|
| **Forward+** (default) | works | works | chosen |
| Compatibility | ignored (light leaks across rooms) | rendered black in our software-GL test | fallback only, visuals differ |
| Mobile | ignored | not tested | used for Android override; light zones must be re-designed (e.g. per-room light sets) in the Android stage |

## Android profile (plan, not implemented)
`mobile` renderer, Low preset, shadows only on the flashlight, 30/60 fps cap choice, touch UI emitting existing input actions,
lower texture sizes. Budget targets must be set from **measurements on devices** in V0.7.

## To do for real numbers
Run on target hardware with the F3 overlay and Godot's profiler/monitors; record FPS, 1 % lows, draw calls, VRAM per preset in this file.
