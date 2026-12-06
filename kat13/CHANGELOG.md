# Changelog

## 0.1.0 (Android) — Android Playable Foundation (in review, not device-verified)
- **Platform change:** Android/Google Play first (was Windows/Steam). Godot 4.3 -> 4.7, renderer Forward+ -> Mobile (+OpenGL fallback), landscape.
- Touch controls: joystick (floating/fixed), look drag, Use/Light/Report/Run/Crouch/Pause buttons, multi-touch, sensitivity, scale/opacity, left-handed, safe area.
- Graphics profiles Low/Medium/High (shadows, MSAA, render scale), 30/60 FPS cap, mobile defaults Low + 30 FPS.
- Working elevator (doors, call button, cabin, ride, dead 13 button) + third anomaly "lift opens by itself".
- Autosave: periodic, on app pause, on quit/shift end; Android back button pauses.
- Android export presets (arm64-v8a, API 36), build scripts, version management, release signing via env vars.
- Tests: 82 -> see docs/TEST_REPORT.md (touch, elevator, settings additions).

## 0.1.0 (desktop) — Playable Foundation
- Godot 4.3 project, autoload architecture, code-registered input with rebinding.
- First-person controller, flashlight, stamina, crouch.
- Graybox building slice: security room, corridor, electrical room, doors, breaker, lights, zones.
- Dynamic Anomaly Engine v1: data-driven definitions, deterministic planner, 2 anomalies, reporting, save/restore.
- Main menu, pause menu, settings, HUD, TR/EN localisation.
- JSON save system, placeholder asset generator, 82 automated tests, screenshot tool.
