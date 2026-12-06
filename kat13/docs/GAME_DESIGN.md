# GAME_DESIGN — KAT 13: THE MISSING FLOOR (Android-first)

## Premise
A night guard in an old (1990s) Turkish apartment block (apartman). The building has 12 floors. One night a
13th appears. Tone: slow-burn dread, mundane spaces made wrong. No jump-scare spam, no combat.

## Core loop (target design)
Patrol → notice something wrong → report it correctly → the building tolerates you a little longer.
Missing or misreporting has consequences that grow with the night. **V0.1 implements the loop
skeleton only**: patrol, notice, report (hit/false alarm), expiry of missed anomalies, shift-complete event.

## What V0.1 contains
| Area | Implemented in V0.1 |
|---|---|
| Player | First person, walk/sprint (stamina, exhaustion)/crouch (ceiling check), mouse+gamepad look, flashlight, head bob (optional), footsteps |
| Space | Security room, 26 m corridor, 6 apartment doors (decorative alcoves, not enterable), locked electrical room, sealed lift, locked entrance/stairs doors |
| Interaction | Doors (hinged, collide while swinging, open away from the player), locked door + key, breaker switch, notices |
| Lighting | Fluorescent fixtures (one flickers), light "zones" so the corridor does not light rooms, breaker kills the corridor zone, flashlight with lag + shadows |
| Audio | Placeholder ambience loops, 3D one-shots, random distant events (seeded), subtitles/captions for sounds |
| Anomalies | 9 definitions (V0.1: 3, V0.2: +3, V0.3: +3 — see below); first two: **floor_sign_13** (sign text → "FLOOR 13"), **apartment_door_ajar** (a door found slightly open) |
| Menus | Main menu (Continue/New Game+seed/Settings/Quit), pause menu, settings (graphics, audio, controls+rebinding, accessibility, language) |
| Persistence | Versioned JSON save: player, doors, active anomalies, flags, keys, stats |
| Languages | English and Turkish |

## Anomaly design rules (engine-enforced)
* Data-driven (`AnomalyDefinition` resource); the effect is a small script (`apply` / `revert`).
* Deterministic from `(seed, night)`; a bad session is reproducible.
* Every anomaly has a **lifetime**; unreported ones expire and the world is restored → never a soft-lock.
* Detectable by sight only in V0.1 (report with **R**, range 5 m, must have line of sight).

## Deferred (not in V0.1)
Fear Director (tension pacing), camera/CCTV system, story/night structure and endings, the 8 other
anomaly categories already reserved in the enum, voice acting, real art/audio, Android touch UI.
See [ROADMAP.md](ROADMAP.md).


## V0.2 anomaly pack
* **light_dies** (LIGHT): one of five corridor ceiling lights goes dark with a buzz while the others keep burning; the player has to notice and report it. Refused if the breaker is already off.
* **extinguisher_missing** (MISSING_OBJECT): the red extinguisher on the corridor wall vanishes (only the visual; the empty bracket can still be targeted).
* **door_knock** (SOUND): muffled knocks every ~3.5 s behind one closed apartment door; find the door and report it. Subtitle `[knocking]`.

## V0.3 anomaly pack and night curve
* **stray_shoes** (NEW_OBJECT): a pair of shoes appears in front of an apartment door (3 possible spots).
* **clock_backwards** (TIME): the corridor wall clock (HH:MM:SS) starts counting down.
* **figure_in_corridor** (CHARACTER): a motionless dark silhouette stands in the corridor; when the player gets within 7 m a low thud plays once. It never moves — the dread is the report-or-ignore decision.
* **Night curve (`options_for_night`)**: night 1 = 4 anomalies, gaps 45-80 s, 2 at once, full lifetimes; night 7 = 10 anomalies, gaps 21-38 s, 3 at once from night 4, lifetimes ×0.7.

## Android V0.1 additions
* Controls: touch joystick (left), look drag (right), buttons Use / Light / Report / Run (latch) / Crouch (latch) / Pause.
* Third anomaly: the lift doors open by themselves with a bell and a stuttering cabin light — report it from where you see it.
* The lift is a playable space; its "13" button never responds (foreshadowing, not a puzzle).
* Defaults favour battery and heat on phones: Low profile, 30 FPS, FOV 80.
* Planned (see ROADMAP): 7 nights (first two free, five via one-time purchase), Fear Director, CCTV, evidence + notebook, mimic entity, alternate endings, variable apartment layout.
