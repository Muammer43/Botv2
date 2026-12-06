# Test report (v0.1.0)
`scripts/run_tests.sh` → **43 passed, 0 failed, 479 assertions** (headless dummy renderer, Godot 4.7-stable).
Suites: localization (4), shop sim (14), game state (10), scenes (11), project config (4). Desktop screenshots of menu / shop / day end looked right.
APK: `app.cayocagi.game` 0.1.0 (1), targetSdk 36, arm64-v8a only, 16 KB aligned (`zipalign -c -P 16 4`), `screenOrientation=1` (portrait).
**Not tested on a device.**
