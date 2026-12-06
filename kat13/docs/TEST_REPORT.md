# TEST_REPORT — V0.1 Android Playable Foundation

Everything below was **actually executed** in a Linux container (no GPU, no display, no phone, no emulator — no KVM).
Anything not listed as run was not run.

## Environment
* Godot **4.7-stable** (official build, SHA-512 verified), Linux x86_64; JDK 17/21, Android SDK platform 36, build-tools 36.1.0, NDK 29.
* Automated suite: `--headless` (dummy renderer/audio, 0×0 window). Physics and scripts are real; rendering and real input coordinates are **not** exercised.
* Screenshots: Xvfb + Mesa lavapipe (software Vulkan), Mobile renderer. Light-zone probe: software Vulkan/GL.

## 1. Automated suite — last run
`scripts/run_tests.sh` → **107 passed, 0 failed, 0 skipped, 2924 assertions, 126 s.**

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
| test_scene_flow | 9 | menu, game start (9 anchors), transitions, new game/continue, pause/resume, timers frozen while paused, settings UI (6 tabs) + rebinding, HUD events, subtitles |
| test_progression | 3 | scripted full playthrough with the real controller, locked end doors, player cannot leave the shell |
| test_performance | 4 | budget (753 nodes, 226 meshes, 10 lights, 137 colliders, 1 shadow light at default), per-frame callbacks (3 nodes), flat object count/static memory across reloads, physics tick 0.71 ms headless (informational) |

Event injection note: screen events are handed to `TouchControls._input()` directly (the headless viewport has a 0×0 window and rescales injected events ×20); the emitted `InputEventAction`s do go through `Input`.

## 2. Build verification (performed)
| Check | Result |
|---|---|
| Debug APK `scripts/build_android.sh apk` | built, `build/android/kat13-debug.apk` ≈ 86 MB (earlier build; re-run only after the lift/touch changes for the AAB — see below) |
| `aapt2 dump badging` (APK) | package `app.kat13.missingfloor`, versionCode 1 / name 0.1.0, **targetSdk 36**, compileSdk 36, `native-code: 'arm64-v8a'` only, landscape, Vulkan feature *not required* |
| ELF alignment (APK + AAB libs) | all `LOAD` segments of `libgodot_android.so`, `libc++_shared.so` = **0x4000 (16 KB)**; `zipalign -c -P 16` passes on the APK |
| Release AAB `scripts/build_android.sh aab` | built after all gameplay changes: `kat13-release.aab` ≈ 28 MB; `jarsigner -verify` → "jar verified"; signed with a generated **TEST key** |
| Renderer evaluation | `tools/light_zone_probe.gd` on software renderers: Forward+/Mobile/Compatibility all keep closed rooms dark with only corridor lights on (electrical room 0.0015 on all three) |
| Screenshots | 14 renders in `docs/screenshots/` (menu, rooms, corridor, anomalies, lift, touch HUD, settings incl. Touch tab) — Mobile renderer on lavapipe |

The debug APK was built **before** the lift/touch/settings work finished; only the AAB was rebuilt afterwards. The APK should be rebuilt (`scripts/build_android.sh apk`) before any device test.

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
| Billing, ads, consent, store assets | not part of V0.1 |

## 4. Defects found and fixed during this stage
* Touch tests initially failed: headless viewport rescales injected screen events → events now delivered to the node directly.
* Elevator: closing from the `OPENING` state was impossible (anomaly expiry during the opening animation left the doors open) → `close()` accepts `OPENING`, leaves continue from their current offset.
* Several tests updated for intended changes (9 anchors, 6 settings tabs, medium profile MSAA off).
