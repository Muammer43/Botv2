# Changelog

## 0.3.5 (Android) — 3D audio narrowed down (2026-12-06)
Phone report: with the diagnosis ladder at stage 1 (all positional 3D audio off) **the game no longer closes** (>30 s). So the early crash (~2 s into play, OpenGL and Vulkan alike) comes from positional audio. Not yet known which part: the 5 looping light hums (started with a random offset), the lift-motor loop, or one-shots.
- The 3D-audio group is split: stage 1 = hums off, 2 = + lift motor, 3 = + one-shots/ambient events (the old stage 1), 4 labels, 5 lights, 6 fog, 7 touch. A phone that stored stage 1 therefore now tests "hums off".
- Tests 150 -> 152 (also made the log-tail test independent of the real log folder). Version 0.3.5 / code 8.

## 0.3.4 (Android) — diagnosis ladder (2026-12-06)
Third phone report (0.3.3, **Compatibility/OpenGL ES 3.2, Mali-G720**): still closes — **so it is not the Vulkan renderer.** Crash screen: phase in game, 6 s uptime (2 s of play), fps 30, 59 MB memory (not a memory kill), events only `state 1`, `state 2` (no anomaly, flashlight or input yet).
- Container tests never ran real audio, real touch or a real GPU, so the cause is unknown. New **diagnosis ladder** (`CrashGuard.DIAG_GROUPS`): when a run dies within 30 s of play, the next start switches one more suspect group off, cumulatively: 1 positional audio + ambient events, 2 all Label3D, 3 all lights, 4 fog + tonemapper, 5 on-screen controls. An orange "DIAGNOSIS n (off: …)" banner shows the level; Settings → Graphics resets it. The first level at which the game survives names the culprit group.
- Verified on the desktop: each stage really removes its nodes (test), top stage runs 45 s without script errors. Tests 145 -> 150. Version 0.3.4 / code 7.

## 0.3.3 (Android) — OpenGL by default on phones (2026-12-06)
Phone report: on a Mali-G720 phone (2407FPN8EG) the game closes **a few seconds after "New game"** on the Mobile (Vulkan) renderer; the menu draws fine. No crash cause could be found without the device, so phones now start with the **Compatibility renderer (OpenGL ES 3)**: `rendering_method.mobile="gl_compatibility"` in `project.godot` (desktop development keeps `mobile`). The game runs 40 s on the desktop in Compatibility mode and looks the same in a screenshot.
- Settings → Graphics: "Vulkan renderer (experimental)" opt-in (override file), replaces the OpenGL checkbox.
- Not verified on the phone: that the new default works there, and that the Android export honours the platform override.
- Tests 144 -> 145. Version 0.3.3 / code 6.

## 0.3.2 (Android) — crash breadcrumbs (2026-12-06)
Second phone report: the crash screen showed phase "in game", renderer **mobile (Vulkan 1.3.247, ARM Mali-G720-Immortalis MC12)**, device 2407FPN8EG, version 0.3.1 and a log with only the two start-up lines (no error text → sudden native crash or kill; cause still unknown).
- `CrashGuard` now also stores the last 8 events (anomaly started/resolved, flashlight, power, key, report, state, pause) and, every 3 s, uptime / play time / fps / memory / video memory; the crash screen shows them, so the next report says how long the game ran and what it was doing.
- Tests 141 -> 144. Version 0.3.2 / code 5.

## 0.3.1 (Android) — fixes from the first phone test (2026-12-06)
First real-device feedback (owner's phone, 20:9 landscape, screenshots): the settings panel sat in the top-left corner, cut off; the game closes by itself (when/where not yet known).
- **Fix:** UI roots created in code used `set_anchors_preset(FULL_RECT)`, which leaves the size at 0 → the settings screen was 0×0 and its centred panel landed on the corner. Now `set_anchors_and_offsets_preset` everywhere (settings, main menu, pause menu, HUD, touch pad, scene-fade overlay — the fade overlay had the same bug and was likely invisible). Regression test reproduces the phone bug.
- **Crash diagnosis:** new `CrashGuard` autoload. A flag file records the phase (boot/menu/loading_game/in_game) while the app is in the foreground; after an unexpected exit the main menu shows where it died, the device, the renderer and the last 40 lines of the previous run's log (file logging now enabled on Android too).
- **Renderer fallback:** Settings → Graphics → "Compatibility renderer (OpenGL)" (also offered on the crash screen) writes `user://renderer_override.cfg`, read through `application/config/project_settings_override` at the next start. Verified on desktop (switches to `gl_compatibility`); not verified on Android.
- **Fix:** `AnomalyManager.activate(force=true)` ignored anchor tags (found in a soak run: the silhouette was placed on a door). Tags are now always checked.
- Main-menu footer no longer says "V0.1". `tools/menu_probe` and `tools/soak_probe` reproduce phone layouts / long runs on the desktop. Tests 132 -> 141.

## 0.3.0 (Android) — Anomaly Breadth + Night Scaling (not device-verified)
- Three more anomalies in new categories: **stray shoes** (NEW_OBJECT, 3 floor spots), **wall clock runs backwards** (TIME, new `WallClock` prop with HH:MM:SS display), **silhouette in the corridor** (CHARACTER, motionless placeholder figure, a thud when the player comes within 7 m). 9 anomalies, 21 anchors.
- **Night scaling:** `AnomalyManager.options_for_night(1..7)` (night 1 == old defaults; more anomalies, shorter gaps, 3 concurrent from night 4, lifetimes down to 70 %). `lifetime_scale` option. Wired into `GameRoot`, but only night 1 is reachable until the night structure exists.
- Fix: the notice board was embedded inside the south wall (wall inner face is at `HALF_W - 0.1`); moved to `HALF_W - 0.14` so it is visible.
- 3 new screenshots (clock, shoes, silhouette). Version 0.3.0 / code 3. Tests 121 -> 132.

## 0.2.0 (Android) — Device Test Kit + Anomaly Pack (not device-verified)
- **Device test kit:** Settings → Graphics → "Performance overlay + log". Shows fps, CPU/physics ms, draw calls, primitives, objects, memory, VRAM on screen and appends the same numbers once a second to `user://perf_log.csv` (header = model, GPU, renderer, preset, FPS cap, window size). No per-frame work (one Timer).
- Three new anomalies: **ceiling light dies** (LIGHT), **fire extinguisher missing** (MISSING_OBJECT), **knocking behind an apartment door** (SOUND, new placeholder `knock.wav`). Anomaly catalogue: 6 definitions, 15 anchors (5 ceiling lights, extinguisher).
- `FluorescentLight`: `blackout` state (independent of the breaker) and an opt-in report collider.
- Version 0.2.0 / code 2. Tests: 107 -> 121.

## 0.1.0 (Android) — Android Playable Foundation (in review, not device-verified)
- **Platform change:** Android/Google Play first (was Windows/Steam). Godot 4.3 -> 4.7, renderer Forward+ -> Mobile (+OpenGL fallback), landscape.
- Touch controls: joystick (floating/fixed), look drag, Use/Light/Report/Run/Crouch/Pause buttons, multi-touch, sensitivity, scale/opacity, left-handed, safe area.
- Graphics profiles Low/Medium/High (shadows, MSAA, render scale), 30/60 FPS cap, mobile defaults Low + 30 FPS.
- Working elevator (doors, call button, cabin, ride, dead 13 button) + third anomaly "lift opens by itself".
- Autosave: periodic, on app pause, on quit/shift end; Android back button pauses.
- Android export presets (arm64-v8a, API 36), build scripts, version management, release signing via env vars.
- Tests: 82 -> see docs/TEST_REPORT.md (touch, elevator, settings additions).

## 0.1.0 (desktop) — Playable Foundation
- Godot 4.3 project, autoload architecture, code-registered input with rebinding.
- First-person controller, flashlight, stamina, crouch.
- Graybox building slice: security room, corridor, electrical room, doors, breaker, lights, zones.
- Dynamic Anomaly Engine v1: data-driven definitions, deterministic planner, 2 anomalies, reporting, save/restore.
- Main menu, pause menu, settings, HUD, TR/EN localisation.
- JSON save system, placeholder asset generator, 82 automated tests, screenshot tool.
