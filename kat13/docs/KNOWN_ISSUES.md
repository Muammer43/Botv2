# KNOWN_ISSUES (V0.3; V0.1/V0.2 items still open)

## A0. First phone test (2026-12-06, owner's phone, 20:9 landscape)
* **Finding (2026-12-06, owner): with 3D audio switched off (ladder stage 1 of 0.3.4) the game survives. The crash is in positional audio (AudioStreamPlayer3D loops/one-shots) on the Mali-G720 phone; exact emitter not yet identified (0.3.5 splits hums / motor / one-shots).**
* **0.3.3 on the same phone with OpenGL (gl_compatibility) also closes ~2 s after play starts, 59 MB memory, no events → not renderer-specific, not memory. 0.3.4 adds a diagnosis ladder to bisect on the phone.**
* **Reported 2026-12-06: closes a few seconds after "New game" (Mobile/Vulkan, Mali-G720). 0.3.3 defaults phones to OpenGL — not yet confirmed on the phone. Real cause of the Vulkan crash is unknown (suspects: fog, 10 omni lights with cull masks, 3D render scale 0.67, many Label3D) — not bisected.**
* **Device data (2026-12-06):** 2407FPN8EG, ARM Mali-G720-Immortalis MC12, Vulkan 1.3.247, Mobile renderer (0.3.1): died in phase "in_game", log tail only 2 start-up lines → no engine error before the exit (native driver crash or process kill). Not tried yet on that phone: OpenGL fallback, 0.3.2 breadcrumbs.
* **The game closes by itself — cause unknown.** Not reproduced on the desktop: the game ran 117 s on the Mobile renderer and ~290 s on Forward+ (Vulkan, software lavapipe, Low/30 FPS/touch UI) without a crash, so it is most likely device-specific (GPU driver, memory) — unproven. 0.3.1 adds the crash screen (phase + log tail) and the OpenGL fallback to find out.
* Settings panel in the top-left corner, cut off — **fixed in 0.3.1** (0×0 root control); fixed layout verified on the desktop at 1900×760 only, not yet on the phone.
* Whether `project_settings_override` (OpenGL fallback) is honoured on Android, where `user://logs` is written there, and whether a native crash leaves useful lines in the log is unverified.
* A flag file also stays behind if Android kills the app while it is in the foreground (e.g. low memory) or a debugger stops it; that is reported as "closed unexpectedly" too, which is intended.

## A. Not verified on a physical device (the build container has no phone, no emulator, no KVM)
1. **Only one device contact so far** (0.3.0 on the owner's phone: launched, menu and settings shown, then closed by itself — see A0). Nothing else (gameplay, touch, performance) has been confirmed on a device. The project owner asked to continue to V0.2 without a device test, so the V0.1 gate is open, not passed. The APK/AAB were produced and inspected statically (manifest, ABIs, ELF alignment, signature), never installed or launched.
2. **Touch ergonomics are unproven:** button sizes/positions, thumb reach, look sensitivity defaults, dead zone, latching sprint/crouch, safe-area handling on real notches/gesture bars. Only logic was tested with injected events.
3. **Real performance is unknown:** no FPS, frame-time, battery or thermal measurement exists. The Low/30 FPS mobile defaults are a design choice, not a measured result.
4. **Mobile renderer on real GPUs** (Adreno/Mali/PowerVR) and the **OpenGL fallback path** were not exercised; only software Vulkan/GL (llvmpipe/lavapipe) renders were seen. Light-zone behaviour (`light_cull_mask`) was probed on those software renderers only.
5. **16 KB page-size devices:** the APK/AAB libraries are 16 KB-aligned (verified statically); never run on a 16 KB device/emulator image.
6. Audio output, vibration, device rotation/lifecycle (home button, call interruptions, back gesture), low-memory kills and the autosave-on-background behaviour were not tested on a device. Android back button handling is implemented but unverified.
7. Real gamepad support (Bluetooth controllers) untested.

## B. Release blockers that are intentionally not done yet
* `app.kat13.missingfloor` is a **placeholder package name** (permanent once uploaded).
* The release AAB in `build/` is signed with a throw-away **TEST key** unless real upload-key env vars are provided; not uploadable as a real release.
* The AAB was inspected with `jarsigner` and by listing its contents, but **not validated with Google's `bundletool`** (the download was not permitted in this session).
* Billing, AdMob, UMP consent, privacy policy, data-safety inventory, age rating, store listing, icon/promo graphics: not started (see ROADMAP).
* All textures/audio are generated placeholders; no real app icon artwork beyond the placeholder SVG.

## A2. V0.2 specifics
* The performance log can only be trusted from a real phone; its numbers in the container are meaningless. **Battery level and temperature are not recorded** (GDScript has no API for them) — read them with `adb shell dumpsys battery` / `dumpsys thermalservice` (see docs/PERFORMANCE.md).
* Where `user://` lives on Android (internal app dir vs `Android/data/<pkg>/files`) was not checked on a device; the exact path is written in the log header (`# user_dir=`) and the doc lists both `adb` ways to fetch it.
* `Performance.TIME_PROCESS` / `RENDERING_INFO_*` draw-call numbers come back as 0 under the headless dummy renderer; real values are untested.
* The knock sound is a synthesised placeholder; whether it is audible/localisable ("which door?") on phone speakers is untested. The `door_knock` anomaly only starts on a closed door.
* `light_dies` is refused when the corridor breaker is off; there is no "light comes back on its own" variant yet.

## A3. V0.3 specifics
* **Night scaling is not reachable in play:** `GameManager.night` is always 1 until the 7-night structure (story stage). The curve is unit-tested only; its balance (counts, gaps, lifetimes) is a guess, not playtested.
* The figure, shoes and clock are **placeholder box art**; whether the silhouette is readable/scary on a phone screen at Low profile (render scale 0.67) is unknown. The figure never moves or reacts (only a thud when near).
* Only the CHARACTER anomaly with `min_night 1`: it can already appear on night 1 (after 60 s of shift). Tune once real players test it.
* The clock shows a fixed start time (02:47:05) that restarts at each scene load (not saved); a backwards-running clock mid-anomaly is not part of a save either (anomalies are restored by the save system with their effect `apply`, but the clock's displayed time is not).
* Screenshots used software GL (llvmpipe), so colours/lighting differ from a phone.
* Static memory in the headless performance test rose by ~0.5 MB across scene reloads in the last run (59.2→59.7 MB); not investigated.

## C. Gameplay / content limits of V0.1
* Only the corridor level exists (9 anomalies now) (security room, corridor, electrical room, lift); apartments are closed doors with alcoves. No nights, evidence, notebook, CCTV, mimic entity, Fear Director.
* Turkish strings are first drafts, not reviewed by a native speaker.
* The lift "ride" is a short fake ride that returns to the same floor; the "13" button is intentionally dead.
* The open security-door leaf can catch a player walking diagonally out of the room (found by the playthrough test; the player slides but may stall at the leaf tip).
* Dark vertical strips beside some apartment doors in screenshots (alcove sides un-lit) — cosmetic.
* The settings menu keeps a single column of rows; on small phones with the largest button scale some rows may need scrolling (untested on devices).
* Changing "Touch controls" in settings while the main menu is open does not re-theme already-built menus until the next launch (menu theme sizes are cached).

## D. Test/tooling limits
* Headless runs use the dummy renderer and a 0×0 window: rendering and real input-event coordinates are not exercised; touch tests feed events straight to `TouchControls._input()`.
* Exit-time warnings after headless runs (leaked RIDs/ObjectDB instances, static caches) — object counts are flat across scene reloads, so no runtime leak was seen.
* `test_player_cannot_leave_the_building_shell` is slow (~40 s).
* `scripts/run_tests.ps1` (Windows) is untested.
