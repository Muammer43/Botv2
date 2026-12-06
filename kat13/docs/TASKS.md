# TASKS (V0.1)

## Done
- [x] Godot project structure and folder architecture
- [x] First-person controller (walk/sprint/crouch/look/flashlight/footsteps)
- [x] Security room, corridor, electrical room, lift (sealed)
- [x] Door interaction (hinged, locks, key)
- [x] Flashlight, light zones, breaker
- [x] Ambient audio (placeholder, synthetic)
- [x] Main menu, pause menu, settings (+ rebinding, TR/EN)
- [x] Anomaly engine + 2 anomalies, report mechanic
- [x] Save/Load
- [x] Automated tests (82) + screenshots

## Open (carry to later stages / Codex review)
- [ ] Run on a real GPU/display and a Windows machine; measure real FPS and frame times
- [ ] Verify gamepad on hardware; touch controls (Android) not started
- [ ] Native-speaker review of Turkish strings
- [ ] Replace placeholder art/audio; add footstep surface variety
- [ ] Apartment alcoves are visual only
- [ ] Exit-time RID/ObjectDB leak warnings (see TEST_REPORT)
- [ ] `test_player_cannot_leave_the_building_shell` takes ~40 s (walks many ticks); optimise
