# CLAUDE.md — Çay Ocağı (Godot 4.7, GDScript, Android-first, 2D)

Claude Code is the only developer. Target: **Android phones, portrait, touch**. Desktop runs exist only for
development and tests. The user chats in Turkish: **explain in Turkish**, keep code/identifiers in English.
Sister project `../kat13` (3D horror) is **stopped** by the owner; do not touch it unless asked.

## Rules
* **Honesty:** never claim something works unless it was run. Nothing here has been run on a physical phone
  until the owner says so; keep that in `docs/KNOWN_ISSUES.md`. No invented FPS/battery numbers.
* Run `scripts/run_tests.sh` before every commit; it must end with `0 failed` (a `SCRIPT ERROR` also fails it,
  because a GDScript runtime error aborts a test method silently).
* Keep `docs/*.md` and this file current in the same commit as the change that affects them.
* Assets: only project-generated shapes/CC0, listed in `docs/ASSET_LICENSES.md`. No secrets in git.
* No pull request unless asked. Develop on the assigned branch.
* **Lessons from KAT 13 (all hit on the owner's phone):**
  * `set_anchors_preset(FULL_RECT)` on a code-built Control leaves size 0 → use `set_anchors_and_offsets_preset`.
  * A misspelled project-setting key is silently ignored (`handheld/orientation` instead of
    `window/handheld/orientation` shipped a landscape APK) → `test_project_config` guards the important ones;
    always check the built APK with `aapt2 dump xmltree --file AndroidManifest.xml`.
  * The container has no real GPU/audio/touch, so crashes in those areas cannot be reproduced here. Stay 2D;
    **no audio yet** (add 2D `AudioStreamPlayer` later, behind a setting, one feature per release).

## Architecture
* `ShopSim` (`src/shop/shop_sim.gd`): pure logic, no nodes, deterministic per seed, `tick(dt)`; fully unit-tested.
* Autoloads: `Game` (money, day, upgrades, save `user://save.json`, scene paths) and `Loc` (TR/EN from `data/strings.json`).
* Views are built in code (`src/ui/*`). `navigate` var on each scene is false in tests. Refresh runs at 10 Hz + after taps.
* Every player-visible string goes through `Loc.t`; tests check both languages and format specifiers.
* New test files must be added to `CASES` in `tests/test_runner.gd`.

## Commands
`scripts/setup_godot_linux.sh` · `scripts/setup_android_linux.sh` · `scripts/run_tests.sh [--filter=x]` ·
`scripts/build_android.sh apk|aab` (verify: `aapt2 dump badging`, `zipalign -c -P 16 4`, `jarsigner -verify` for the AAB).
