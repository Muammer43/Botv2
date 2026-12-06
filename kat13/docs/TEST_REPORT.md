# TEST_REPORT — V0.1

Everything below was **actually executed** in a Linux container (no GPU, no physical display, no gamepad,
no Windows, no Android). Anything not listed as run was not run.

## Environment
* Godot 4.3-stable (official build, SHA-512 verified), Linux x86_64.
* Automated suite: `--headless` (dummy renderer, dummy audio). Physics and scripts are real; rendering is **not** exercised.
* Screenshots: Xvfb + Mesa lavapipe (software **Vulkan**), Forward+ renderer.

## Automated suite — last run
`scripts/run_tests.sh` → **82 passed, 0 failed, 0 skipped, 1707 assertions, 103 s.**

| File | Tests | Covers |
|---|---|---|
| test_localization | 4 | EN/TR completeness, format specifiers, all used keys defined, locale switch |
| test_settings | 11 | defaults + clamping, persistence round-trip, corrupt settings file → defaults, quality presets, shadow setting reaches lights, audio buses follow settings, default actions, rebind + persist, conflict swap, non-rebindable refused, reduce-flashing |
| test_anomaly_definitions | 4 | shipped `.tres` validity and invariants |
| test_anomaly_engine | 15 | deterministic plan (same seed ⇒ same plan, different seed/night differ), plan validity, cooldown, no overlap on one anchor / incompatible defs, night range + min time, sign and door anomalies apply and revert, lift indicator override, door refused if already opened by player, false report counted, expiry never blocks progress, duplicate anchor + concurrency limit, schedule runs to completion, state save/restore |
| test_player | 16 | floor/landing, walk, strafe/back, sprint + stamina drain, exhaustion + regeneration, crouch (+ceiling block, toggle option), look limits + invert-Y, mouse sensitivity, flashlight toggle + follows camera, camera-motion option, input disabled, walls block, save-state round-trip |
| test_interaction | 10 | focus/prompt, doors (open/close, swing direction, collision when closed vs. open), locked+key, range/line of sight, key, breaker↔lights, info, report ray |
| test_save_load | 6 | roundtrip, atomic overwrite, corrupt/future version rejected, full game roundtrip, ajar door saved as closed |
| test_scene_flow | 9 | menu build/continue, game scene start, level transition, new game/continue, pause/resume, timers frozen while paused, settings UI + rebinding, HUD events, subtitles setting |
| test_progression | 3 | **scripted full playthrough with the real controller** (key → door → corridor → unlock → breaker → anomaly → report); locked end doors; player cannot leave the building shell |
| test_performance | 4 | scene budget (nodes 687, meshes 215, lights 9, collision objects 129, 1 shadow-casting light at the default preset), no idle per-frame callbacks beyond Player/Interaction/GameManager, no object/memory growth across 4 scene reloads (static ≈31.1 MB constant), physics tick ≈4.7 ms (headless, informational) |

### Failures found and fixed during development (honest history)
First full run was 75 pass / 7 fail. Causes were: (1) real bug — door collider did not follow a rotated *parent*
pivot (`AnimatableBody3D` syncs only its own transform) → leaf rotated directly; (2) test used the same self-incompatible
anomaly twice; (3) headless has no mouse capture → controller gained `require_captured_mouse` test hook;
(4) freed-object comparison to `null` → `assert_null`; (5) default shadow preset enabled all fixtures' shadows
(7 shadow-casting lights) → default is now "flashlight only" (1); (6) 8 ms "frame time" assertion under the dummy
renderer was meaningless → replaced by an informational physics-tick check; (7) playthrough waypoint walked into the open
door leaf tip → waypoint moved. Items 2–4, 6–7 were test defects; 1 and 5 were product defects.

## Not applicable in V0.1 (feature not built, so no test exists)
Fear Director, camera/CCTV system, story/night progression, additional anomaly categories, Android build/touch input.

## Not run / cannot be verified here
| Check | Why not |
|---|---|
| Real FPS / frame time / GPU load | No GPU. **No FPS figure is claimed anywhere.** Software-Vulkan timings are meaningless |
| Windows run & the `.ps1` script | No Windows. `run_tests.ps1` is **untested** |
| Audio output / mix / loudness | Dummy audio driver; sounds never reached a device |
| Gamepad | No hardware |
| Real mouse capture, fullscreen, vsync, resolution change | No real display |
| Android export | Not in scope for V0.1 and no SDK |
| Compatibility/Mobile renderer visuals | Only probed ad hoc (light-zone leak, black shadowed flashlight); not part of the suite |
| Visual quality judgement | Screenshots reviewed by the author only (placeholder art) |

## Open issues
1. Light zones need **Forward+** (documented); Compatibility/Mobile will show light leaking between rooms.
2. Exit-time warnings after the headless run: leaked RIDs (dummy texture storage, text server) and "ObjectDB instances leaked / 1 resource in use". They occur at process exit (static material caches); object counts across reloads are flat, so no runtime leak was observed — not investigated further.
3. `test_player_cannot_leave_the_building_shell` takes ~40 s of the 103 s.
4. Dark vertical strips beside some apartment doors in screenshots (alcove sides un-lit) — cosmetic, not fixed.
5. Turkish text has not been reviewed by a native speaker.
6. The open security-door leaf can catch a player walking diagonally out of the room (found by the playthrough test; the player slides but may stall at the leaf tip). Design fix (smaller open angle / hinge side) is pending.
7. No real-hardware verification of any kind (see above).
