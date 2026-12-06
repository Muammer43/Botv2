# CLAUDE.md — KAT 13 (Godot 4.3, GDScript)

* Scope discipline: only the stage listed as current in `docs/ROADMAP.md` may be implemented.
* Run `scripts/run_tests.sh` before every commit; it must end with `0 failed`. Never claim a
  test passed that was not run; list un-runnable checks with the reason in `docs/TEST_REPORT.md`.
* Never present unmeasured FPS/performance numbers as real. Placeholder assets must be labelled as such.
* Use only CC0/own-generated assets; record every asset in `docs/ASSET_LICENSES.md`. No paid external AI APIs.
* Renderer is **Forward+**. Do not "optimise" to Compatibility/Mobile without re-checking light zones (`light_cull_mask`).
* Gameplay logic lives in `src/`; cross-system communication goes through the `Events` autoload, not node paths.
* Anomalies are data (`AnomalyDefinition` .tres) + an `AnomalyEffect` script. Adding one must not need engine changes.
* No per-frame work unless needed (`_process` only when active; use Timers). `test_performance` guards this.
* Code style: tabs, typed GDScript, `class_name` for reusable types. Localise every player-visible string through `strings.json` (EN+TR; tests check both).
* Branching: develop on the assigned feature branch; no PR unless asked.
