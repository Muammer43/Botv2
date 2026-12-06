# TASKS — V0.3 Anomaly Breadth + Night Scaling

## V0.3 (container-verified)
- [x] Anomalies: stray shoes (NEW_OBJECT), backwards clock (TIME), silhouette (CHARACTER) + tests, EN/TR, screenshots
- [x] Night difficulty curve `options_for_night` (1-7) + tests
- [x] Version 0.3.0 / code 3, APK + AAB rebuilt and re-inspected
- [ ] Make the night reachable (7-night structure, story stage), playtest the curve

## V0.2 (container-verified)
- [x] Performance overlay + CSV `PerfLogger` (Settings → Graphics)
- [x] Anomalies: ceiling light dies, fire extinguisher missing, door knock (+ tests, EN/TR, placeholder sound)
- [x] Version 0.2.0 / code 2, APK + AAB rebuilt and re-inspected

## V0.1 (container-verified unless noted)

## Done (container-verified unless noted)
- [x] Godot 4.7 migration, Mobile renderer + OpenGL fallback, landscape, aspect-ratio-safe layout
- [x] Touch controls (stick, look, buttons, multi-touch, sensitivity, left-handed, safe area) + tests
- [x] Graphics profiles Low/Med/High, 30/60 FPS
- [x] Security room, corridor, electrical room, working elevator
- [x] Flashlight, lighting zones, ambient audio, subtitles, TR/EN
- [x] Three anomalies + reporting; autosave (periodic / background / quit)
- [x] APK (debug) and AAB (release, TEST key) builds; arm64, API 36, 16 KB alignment checked statically
- [x] Automated tests, screenshots, docs, Google Play requirement check (official sources, dated)

## Open — needs a device or a later stage
- [ ] Install and play on real phones; tune touch layout/sensitivity; measure FPS/thermal/battery per profile (V0.3, with the V0.2 test kit)
- [ ] 16 KB-page device/emulator test; OpenGL-fallback device test
- [ ] Validate AAB with bundletool; real upload key; real package name
- [ ] Billing, AdMob (test ads), UMP consent, privacy policy, data-safety inventory, age rating, store listing (V0.8/V0.9)
- [ ] Native-speaker TR review; replace placeholder art/audio; icon artwork
