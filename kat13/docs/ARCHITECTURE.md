# ARCHITECTURE

## Principles
* Composition over inheritance; small scripts with one job.
* Systems talk through the **`Events`** signal bus (autoload) — no hard node paths between systems.
* Data over code where it pays off (anomaly definitions, strings, settings schema).
* No per-frame polling: Timers for schedules, `_process` only while needed.
* Input is code-registered (`InputDefaults`); touch UI must emit the same actions later (Android).

## Autoloads (load order)
| Singleton | Responsibility |
|---|---|
| `Events` | Signal bus (settings, interaction focus, stamina, flashlight, keys, power, anomalies, reports, pause, state) |
| `SettingsManager` | Validated/clamped settings persisted to `user://settings.cfg`; presets; key rebinding (swap on conflict); runtime i18n from `strings.json` |
| `AudioManager` | Bus layout (Master/Music/SFX/Ambience/Voice), pooled players (4×2D, 12×3D), caption support, ambience loops |
| `SaveManager` | `user://savegame.json`, atomic write (tmp+rename), rejects corrupt/non-dict/newer-version files |
| `LevelManager` | Threaded scene change with fade; `is_transitioning` |
| `GameManager` | State machine (MENU/LOADING/PLAYING/PAUSED), session data (seed, night, flags, keys, stats) |

## Scene composition
`main_menu.tscn` → `LevelManager.change_scene` → `game_root.tscn` (**GameRoot**, composition root):
`Level` (code-built `BuildingSlice`) + `Player` + `AnomalyManager` + `AmbientEvents` + `HUD` + `PauseMenu`.
`GameRoot.collect_save/apply_save` gathers/restores state from all parts.

## World kit
`Blockout` builds walls/floors/ceilings/door frames from boxes with triplanar placeholder materials.
`BuildingSlice` assembles the level, 8 `AnomalyAnchor`s and spawn. Physics layers: world(1), player(2), interactable(4).
Light zones: geometry carries a `VisualInstance3D.layers` bit per zone; lights use `light_cull_mask`
(**Forward+ only**, see PERFORMANCE.md).

## Doors
`Door` (hinge node → `AnimatableBody3D` leaf rotated directly; a parent pivot would NOT sync the collider —
learned the hard way, covered by `test_closed_door_blocks_open_door_lets_player_through`).
States CLOSED/OPENING/OPEN/CLOSING, locked+key, `set_ajar(angle)` for the anomaly, snap/save state.

## Dynamic Anomaly Engine
```
AnomalyDefinition (.tres)  ─┐
AnomalyAnchor (nodes, tags) ─┼─ AnomalyManager.build_plan(seed, night, defs, anchors, opts)  [pure, static, deterministic]
options                     ─┘            │ schedule (time, def, anchor)
                                           ▼
                one one-shot plan Timer ─► activate() ─► AnomalyEffect.apply(anchor, params)
                                           │              + lifetime Timer per active anomaly
          player report (R) ─► Events.report_requested ─► report() ─► success/false alarm
          lifetime end ─► missed ─► AnomalyEffect.revert()  (world always restored)
```
Constraints evaluated: night range, min shift time, per-definition cooldown, concurrency limit,
anchor tags, mutual incompatibility (incl. self), required/forbidden flags. `get_state/restore_state` for saves.
Adding an anomaly = new `.tres` (+ an effect script if the behaviour is new). No engine change.

## Testing
`tests/test_runner.tscn` discovers `tests/cases/test_*.gd` (extends `TestCase`), runs `test_*` methods
(coroutine friendly), isolates settings/save paths, prints PASS/FAIL, writes `user://test_report.json`.
Headless run uses the dummy renderer (no rendering is exercised); screenshots via `tools/capture_screens.tscn`.

## Extension points for later stages
* Fear Director: subscribe to `Events.anomaly_*`, `report_result`, `power_changed`, stamina etc.; drive intensity of
  `AmbientEvents`/lights without touching the anomaly engine.
* Camera system: new scene + `AnomalyDefinition.detection` modes (the field already exists).
* Android: `mobile` renderer override, low preset default (already in `SettingsManager._reset_values`), touch → input actions.
