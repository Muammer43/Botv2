# ROADMAP (Android-first)

The target platform changed from Windows/Steam to **Android/Google Play**. Rule: a stage is not left until it is verified;
anything needing a physical device stays "unverified" until a device test is recorded in TEST_REPORT.md.

> **Decision (2026-12-06):** the project owner told me to move on to V0.2 although V0.1 was never run on a phone. That waives the "verify the prototype first" gate *for scheduling only* — the V0.1 items stay listed as **not verified on device** in KNOWN_ISSUES.md and nothing is claimed that was not run. No phone/emulator is available in the build container, so device verification itself cannot be done by me; V0.2 therefore ships the tools to do it (see below).

| Stage | Content | Status |
|---|---|---|
| **V0.1 Android Playable Foundation** | Godot 4.7 + Mobile renderer, touch controls, security room, corridor, working elevator, flashlight, lighting, audio, 3 anomalies, graphics profiles, 30/60 FPS, TR/EN, autosave, APK + AAB pipeline | **Built and tested in a container (APK/AAB produced). NOT yet verified on a physical device → this gate is still open** |
| **V0.2 Device test kit + anomaly pack** | Performance overlay and CSV log (`PerfLogger`) for measuring on real phones; three more anomalies (ceiling light dies, fire extinguisher missing, knocking behind a door), 6 anomalies in total | **Built and tested in a container (APK/AAB 0.2.0 produced). Not run on a device** |
| **V0.3 Anomaly breadth + night scaling** | Three more anomalies in new categories (NEW_OBJECT stray shoes, TIME backwards wall clock, CHARACTER silhouette), 9 anomalies / 21 anchors; difficulty curve over nights 1-7 (`AnomalyManager.options_for_night`) | **Built and tested in a container (APK/AAB 0.3.0 produced). Not run on a device. Only night 1 is reachable in play until the 7-night structure (V0.6) exists** |
| V0.3.1 device fixes | First phone feedback: settings layout fix, crash screen, OpenGL fallback, forced-activation tag fix | **Built and tested in a container; layout fix not yet re-checked on the phone; crash cause unknown** |
| V0.4 Device verification & tuning | Install on real phones (low/mid/high) with the V0.2 test kit, measure FPS/thermals/battery per profile, fix touch ergonomics, 16 KB-page device test | Not started — needs a device (moved from V0.3; the owner asked to continue with content) |
| V0.5 Fear Director | Adaptive pacing from player behaviour (stress, stamina, flashlight, reports) | Not started |
| V0.6 Security cameras | CCTV monitors, camera-only anomalies | Not started |
| V0.7 Story | 7 nights, evidence collection + task notebook, mimic entity, alternate endings | Not started |
| V0.8 Variable architecture | Procedurally varied apartment layout | Not started |
| V0.9 Monetisation | Google Play Billing (first 2 nights free, 5 more via one-time purchase, purchase verification + restore), AdMob test ads in free nights only (never in scary scenes, no gameplay banners, none for buyers), UMP consent | Not started — only after the prototype is device-verified |
| V0.95 Play readiness | Privacy policy draft, data-safety inventory, age rating, store texts, icon/graphics, signed AAB with real upload key, asset licence audit | Not started (partial groundwork in docs/GOOGLE_PLAY_REQUIREMENTS.md) |
| V1.0 | Native TR review, final art/audio, full QA | Not started |
