# CLAUDE.md — KAT 13 MOBILE (Godot 4.7, GDScript, Android-first)

Claude Code is the only developer of this project. Target platform: **Android / Google Play**
(landscape, touch). Windows/Steam are NOT targets; the desktop build exists only for development and tests.

## Rules
* **Scope discipline:** implement only the stage marked current in `docs/ROADMAP.md`. Do not start the next stage before the current one is verified (on a device where it matters).
* **Honesty:** never claim something works unless it was run. Anything not run on a physical Android device is "not verified on device" in `docs/KNOWN_ISSUES.md`/`TEST_REPORT.md`. No unmeasured FPS/battery/thermal numbers. Placeholder assets are labelled as placeholders.
* Run `scripts/run_tests.sh` before every commit — it must end with `0 failed`. Update `docs/TEST_REPORT.md` with the real numbers.
* Keep `CLAUDE.md`, `docs/ROADMAP.md`, `docs/TEST_REPORT.md`, `docs/KNOWN_ISSUES.md` current in the same commit as the change that affects them.
* Assets: only CC0 / project-generated; every asset recorded in `docs/ASSET_LICENSES.md`. No paid external AI APIs. No secrets, keystores or credentials in git (`secrets/`, `*.keystore`, `android/` are git-ignored).
* Verify Google Play requirements from official sources before release work (`docs/GOOGLE_PLAY_REQUIREMENTS.md` has dated checks). Ads/billing come only after the playable prototype is verified, test ads only during development, never ads in scary scenes or as gameplay banners, none for purchasers.

## Technical decisions (with evidence)
* **Godot 4.7-stable.** 4.3 was dropped because its Android export is not 16 KB-page aligned and it targets API 34; 4.7 targets API 36 and exports 16 KB-aligned libs (verified with `readelf`/`zipalign -P 16`).
* **Renderer: Compatibility (OpenGL) on phones since 0.3.3** (`rendering_method.mobile`), Mobile on desktop (`rendering_method`). Reason: the Mobile/Vulkan renderer closed the game seconds after New Game on a Mali-G720 phone (unverified fix). Vulkan is an opt-in in Settings → Graphics. `tools/light_zone_probe.gd` showed in 4.7 that Forward+, Mobile and Compatibility all honour the light zones (`light_cull_mask`) — the old "Forward+ only" finding was a 4.3 problem.
* Touch UI emits normal input actions (`InputEventAction`), so game code never knows about touch. Layout is in viewport units (stretch `canvas_items`/`expand`) + safe-area insets.
* Cross-system communication goes through the `Events` autoload. Anomalies = data (`AnomalyDefinition` .tres) + `AnomalyEffect` script, listed in `AnomalyCatalog`.
* Performance: no per-frame work unless needed (Timers/Tweens; `test_performance` guards callbacks). Defaults on Android: Low profile, 30 FPS, FOV 80.
* Code style: tabs, typed GDScript, `class_name` for reusable types; every player-visible string via `data/i18n/strings.json` (EN + TR, tests check both). New test files must be added to `CASES` in `tests/test_runner.gd`.
* Headless tests cannot inject screen events through the viewport (0×0 window) — touch tests call `TouchControls._input()` directly.

## Current stage: V0.3 (Anomaly Breadth + Night Scaling; V0.2 = device test kit)
* The owner waived the V0.1 device gate (2026-12-06); V0.1/V0.2 remain **unverified on a device** — never write otherwise. Next: V0.4 = run on real phones with the V0.2 test kit (needs a device).
* `PerfLogger` (`src/core/perf_logger.gd`, setting `debug/perf_overlay`) = on-screen stats + `user://perf_log.csv`; battery/temperature need `adb` (docs/PERFORMANCE.md).
* Anomalies now (9, 21 anchors): floor_sign_13, apartment_door_ajar, elevator_opens_empty, light_dies, extinguisher_missing, door_knock, stray_shoes, clock_backwards, figure_in_corridor. Night curve: `AnomalyManager.options_for_night(n)`; only night 1 reachable in play yet. Wall inner face is at `HALF_W - 0.1` — props on walls must sit at `HALF_W - 0.14` or closer to the corridor centre. `FluorescentLight.set_blackout()` is separate from the breaker (`set_powered`).

## Device feedback (2026-12-06, v0.3.0 on the owner's phone)
* Settings panel was off-screen: **never use `set_anchors_preset(FULL_RECT)` on a code-built Control — use `set_anchors_and_offsets_preset`** (the former leaves size 0).
* "Game closes by itself" — unknown cause, not reproducible on desktop. `CrashGuard` autoload (phase flag + previous log tail on the menu) and the OpenGL fallback (`user://renderer_override.cfg`) exist to diagnose it. Ask the owner for the crash-screen screenshot before guessing.
* `AnomalyManager.activate()` always checks anchor tags, even with `force`.
* **Owner reported: with all positional 3D audio off the game does not crash** → the crash is in AudioStreamPlayer3D usage (loops first: 5 hums with random start offset, lift motor). Ladder 0.3.5: 1 hum, 2 motor, 3 one-shots/ambient, 4 labels, 5 lights, 6 fog, 7 touch.
* The crash is **not** renderer-specific (OpenGL ES 3.2 on Mali-G720 also dies ~2 s into play, 59 MB memory). 0.3.4 `CrashGuard.DIAG_GROUPS` ladder switches suspects off after each early crash — read the stage from the owner's crash screenshot / banner; the first surviving stage names the group.

## Commands
`scripts/setup_godot_linux.sh` · `scripts/setup_android_linux.sh` · `scripts/run_tests.sh [--filter=x]` · `scripts/build_android.sh apk|aab` · `scripts/run_game.sh`
Branching: develop on the assigned feature branch; no PR unless asked.
