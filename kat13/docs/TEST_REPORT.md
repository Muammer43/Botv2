# TEST_REPORT — V0.2 Device Test Kit + Anomaly Pack (includes V0.1)

Everything below was **actually executed** in a Linux container (no GPU, no display, no phone, no emulator — no KVM).
Anything not listed as run was not run.

## Environment
* Godot **4.7-stable** (official build, SHA-512 verified), Linux x86_64; JDK 17/21, Android SDK platform 36, build-tools 36.1.0, NDK 29.
* Automated suite: `--headless` (dummy renderer/audio, 0×0 window). Physics and scripts are real; rendering and real input coordinates are **not** exercised.
* Screenshots: Xvfb + Mesa lavapipe (software Vulkan), Mobile renderer. Light-zone probe: software Vulkan/GL.

## 1. Automated suite — last run
`scripts/run_tests.sh` → **121 passed, 0 failed, 0 skipped, 3034 assertions, 128.6 s** (V0.1 final run was 107 / 2924).

| File | Tests | Covers |
|---|---|---|
| test_localization | 4 | EN/TR completeness, format specifiers, used keys defined, locale switch |
| test_settings | 14 | defaults/clamping, persistence, corrupt file, presets, shadows reach lights, buses, bindings (rebind, conflict swap), reduce flashing, **30/60 FPS snapping + applied to `Engine.max_fps`, profiles set render scale (monotonic) and reach the viewport, touch setting defaults/clamping** |
| test_anomaly_definitions | 4 | shipped `.tres` validity (now 3 definitions), anchors valid, effect scripts |
| test_anomaly_engine | 15 | deterministic plan, cooldown, overlap/incompatibility, night range, sign/door effects, false report, expiry, concurrency, schedule, save/restore |
| test_player | 16 | walk/strafe/sprint/stamina/crouch (+ceiling), look limits, mouse sensitivity, flashlight, camera-motion option, input disabled, walls, save state |
| test_interaction | 10 | focus/prompt, doors (swing, collisions), locked+key, range/line of sight, key, breaker↔lights, report ray |
| **test_touch_controls** | 14 | touch visibility setting; **layout fits 6 aspect ratios (16:9 … 21:9, 16:10, 4:3) × 3 button scales × both handednesses, no overlaps**; safe-area inset math and layout inside insets; left-handed mirroring; stick moves player + releases + dead zone; look drag direction and sensitivity; **multi-touch (stick + look + flashlight button simultaneously)**; Run/Crouch latching, Run unlatches with the stick; buttons/stick zone never look; pause releases and ignores touches; pause button opens menu; **tap USE picks up the key**; prompts name the touch button (EN/TR) |
| **test_elevator** | 8 | lift/anchor exist; closed doors block, open doors admit; call button open/close + prompts; ride returns to same floor, player stays; "13" button dead; save round-trip; **anomaly opens/reports/reverts, saved as closed, refused if open, expires and closes** |
| test_save_load | 6 | round-trips, atomic overwrite, corrupt/future rejected, full game round-trip, ajar door saved closed |
| test_scene_flow | 9 | menu, game start (15 anchors), transitions, new game/continue, pause/resume, timers frozen while paused, settings UI (6 tabs) + rebinding, HUD events, subtitles |
| test_progression | 3 | scripted full playthrough with the real controller, locked end doors, player cannot leave the shell |
| **test_anomalies_v02** | 9 | 5 light anchors + extinguisher anchor exist; blackout independent of breaker; **light_dies** starts/reports through the report ray/reverts, refused when breaker off; **extinguisher_missing** hides the visual, empty spot still reportable, expiry restores + counts missed; **door_knock** one timer, removed on report, refused on open door; knock sound loads |
| **test_perf_logger** | 5 | overlay off by default; sample/device-info fields complete; CSV header + device lines + rows with correct column count; setting toggles logger and HUD overlay |
| test_performance | 4 | budget (772 nodes, 226 meshes, 10 lights, 142 colliders, 1 shadow light at default), per-frame callbacks (3 nodes), flat object count/static memory across reloads, physics tick 0.63 ms headless (informational) |

Event injection note: screen events are handed to `TouchControls._input()` directly (the headless viewport has a 0×0 window and rescales injected events ×20); the emitted `InputEventAction`s do go through `Input`.

## 2. Build verification (performed)
| Check | Result |
|---|---|
| Debug APK `scripts/build_android.sh apk` | rebuilt for V0.2 (contains `perf_logger`, the three new effects, `knock.wav`), `build/android/kat13-debug.apk` ≈ 86 MB |
| `aapt2 dump badging` (APK) | package `app.kat13.missingfloor`, versionCode 2 / name 0.2.0, **targetSdk 36**, compileSdk 36, `native-code: 'arm64-v8a'` only, landscape, Vulkan feature *not required* |
| ELF alignment (APK + AAB libs) | all `LOAD` segments of `libgodot_android.so`, `libc++_shared.so` = **0x4000 (16 KB)**; `zipalign -c -P 16` passes on the V0.2 APK (re-run) |
| Release AAB `scripts/build_android.sh aab` | rebuilt for V0.2: `kat13-release.aab` ≈ 28 MB, contains the new anomaly resources and `knock.wav`; `jarsigner -verify` → "jar verified"; signed with a generated **TEST key** |
| Renderer evaluation | `tools/light_zone_probe.gd` on software renderers: Forward+/Mobile/Compatibility all keep closed rooms dark with only corridor lights on (electrical room 0.0015 on all three) |
| Screenshots | 14 renders in `docs/screenshots/` (menu, rooms, corridor, anomalies, lift, touch HUD, settings incl. Touch tab) — Mobile renderer on lavapipe |

Both packages were built after the last code change (full suite run first; only docs changed afterwards). The V0.2 build was inspected with `aapt2`, `zipalign -P 16` and `jarsigner`; the ELF segment alignment was checked for V0.1 and the same Godot template/libraries are used (not re-checked with `readelf` for 0.2). `build/` is git-ignored: rebuild with `scripts/build_android.sh`.

## 3. Not run / cannot be verified here
| Check | Why |
|---|---|
| Install/launch on a phone, touch feel, safe areas on real notches, device rotation, back button, app-pause autosave | no device/emulator |
| FPS, frame time, battery, temperature (any profile, 30 vs 60) | no device; **no numbers claimed** |
| Mobile/Compatibility renderers on real GPUs; OpenGL fallback on non-Vulkan devices | software renderers only |
| 16 KB-page device run | static alignment only |
| AAB validation with Google `bundletool`; Play pre-launch report | download not permitted / no Play Console |
| Audio output, vibration, gamepad | dummy audio, no hardware |
| Windows script `run_tests.ps1` | no Windows |
| **PerfLogger on a phone**: real fps/draw-call numbers, where `user://` lives, `adb run-as` fetch | no device — the logger was only exercised headless (values such as draw calls read 0 under the dummy renderer) |
| Knock/light-buzz audibility, whether players can localise the knocking door | no audio hardware |
| Billing, ads, consent, store assets | not part of V0.1/V0.2 |

## 4. Defects found and fixed during this stage
* V0.2: no test failures on first full run after adding the anomalies/logger; the first knock test used the wrong return value of `AnomalyManager.report` (expects `RESULT_HIT`, not the anchor id) — fixed in the test.
* Touch tests initially failed: headless viewport rescales injected screen events → events now delivered to the node directly.
* Elevator: closing from the `OPENING` state was impossible (anomaly expiry during the opening animation left the doors open) → `close()` accepts `OPENING`, leaves continue from their current offset.
* Several tests updated for intended changes (9 anchors, 6 settings tabs, medium profile MSAA off).
