# KAT 13: THE MISSING FLOOR — Android-first, V0.3 "Anomaly Breadth + Night Scaling"

Psychological-horror game for **Android (Google Play)** made with **Godot 4.7 (GDScript)**.
You are the night guard of an old Turkish apartment block. Patrol, keep the building running and
report anything that does not belong. Sooner or later something appears that the building does not have.

> **Status:** V0.3 builds on the V0.1/V0.2 prototype (all of them unverified on a phone). It was built and automatically tested in a Linux
> container and **has not been run on a physical Android device** (see [docs/KNOWN_ISSUES.md](docs/KNOWN_ISSUES.md)).
> All art and audio are generated **placeholders** ([docs/ASSET_LICENSES.md](docs/ASSET_LICENSES.md)).
> Ads, purchases, Fear Director, CCTV, story nights etc. are **not** part of V0.1/V0.2 ([docs/ROADMAP.md](docs/ROADMAP.md)).

## What is new in V0.3
* **Nine anomalies** (was six): stray shoes in front of a door, the wall clock runs backwards, a motionless silhouette in the corridor. A **night difficulty curve** exists in the engine (only night 1 is reachable until the night structure is built).

## What is new in V0.2
* **Six anomalies** (was three): a corridor ceiling light dies, the fire extinguisher is missing from its bracket, someone knocks behind an apartment door.
* **Device test kit:** Settings → Graphics → *Performance overlay + log* shows fps / CPU ms / draw calls / memory on screen and writes `perf_log.csv` (with device info) to `user://`. How to pull it with `adb` and what it cannot measure (battery, temperature): [docs/PERFORMANCE.md](docs/PERFORMANCE.md).

## What is in V0.1
* Landscape first-person game with **touch controls**: floating/fixed virtual joystick, look by dragging the right side, buttons for
  Use / Flashlight / Report / Run / Crouch / Pause, multi-touch, sensitivity, button size/opacity, left-handed layout, safe-area (notch) aware, any aspect ratio.
* Security room, 26 m corridor, apartment doors, locked electrical room (key + breaker), a **working elevator** (doors, call button, cabin, dead "13" button).
* **Three anomalies** found by sight and reported with the Report button: wrong floor sign/indicator, an apartment door found ajar, the lift opening by itself (V0.2 adds three more, see above).
* Flashlight, light zones, ambient audio (placeholder), subtitles, TR/EN localisation, automatic saving (every 90 s, when the app goes to the background, on quit).
* **Graphics profiles Low/Medium/High** (shadows, MSAA, 3D render scale) and **30/60 FPS** cap; mobile defaults to Low + 30 FPS for battery and heat.
* Renderer: **Mobile** (Vulkan) with automatic OpenGL fallback (the Compatibility renderer) on devices without Vulkan.

## Build an Android package (Linux)
```bash
cd kat13
scripts/setup_godot_linux.sh        # Godot 4.7 editor (SHA-512 checked) -> .tools/
scripts/setup_android_linux.sh      # JDK 17, Android SDK 36 + NDK 29, export templates, editor settings (needs network)
scripts/build_android.sh apk        # build/android/kat13-debug.apk   (debug-signed; install with adb)
scripts/build_android.sh aab        # build/android/kat13-release.aab (needs your upload key, else a TEST key is used)
adb install -r build/android/kat13-debug.apk
```
Windows/macOS: open `project.godot` in Godot 4.7, install the Android export templates, configure
*Editor Settings → Export → Android* (JDK 17+, Android SDK), then *Project → Export*. Presets "Android Debug APK" and
"Android Release AAB" are already in `export_presets.cfg` (arm64-v8a only, Gradle build). Release signing: set
`GODOT_ANDROID_KEYSTORE_RELEASE_PATH`, `..._USER`, `..._PASSWORD` — **never commit keystores** (git-ignored).

`version.properties` holds the version name/code; `app.kat13.missingfloor` is a **placeholder package name** — change it before the first Play upload.

## Run on the desktop (development only)
```bash
scripts/run_game.sh            # needs a display + Vulkan
scripts/run_tests.sh           # headless automated tests, exit code 0 = all passed
scripts/run_tests.sh --filter=test_touch_controls
```
Desktop keyboard/mouse (WASD, mouse, E/F/R/C/Shift) still works for development; Settings → Touch → "Always on" shows the touch UI on a PC.

## Layout
```
project.godot  export_presets.cfg  version.properties
src/autoload/  Events, SettingsManager, AudioManager, SaveManager, LevelManager, GameManager
src/core/      layers, input defaults, TouchMode
src/world/     graybox kit, doors, lights, Elevator, level builder
src/player/    first-person controller + interaction
src/anomaly/   Dynamic Anomaly Engine (definitions, effects, anchors, manager)
src/ui/        HUD, TouchControls, menus, theme
data/i18n/     strings.json (EN/TR)      assets/  generated placeholders
tests/         custom test framework (15 files)    tools/  asset generator, screenshots, light-zone probe
scripts/       setup / build / test scripts          docs/   design, architecture, roadmap, reports, Play requirements
```

## Documents
[CLAUDE.md](CLAUDE.md) · [docs/ROADMAP.md](docs/ROADMAP.md) · [docs/TEST_REPORT.md](docs/TEST_REPORT.md) · [docs/KNOWN_ISSUES.md](docs/KNOWN_ISSUES.md) ·
[docs/GOOGLE_PLAY_REQUIREMENTS.md](docs/GOOGLE_PLAY_REQUIREMENTS.md) · [docs/PERFORMANCE.md](docs/PERFORMANCE.md) · [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) ·
[docs/GAME_DESIGN.md](docs/GAME_DESIGN.md) · [docs/TASKS.md](docs/TASKS.md) · [CHANGELOG.md](CHANGELOG.md) · [docs/ASSET_LICENSES.md](docs/ASSET_LICENSES.md)
