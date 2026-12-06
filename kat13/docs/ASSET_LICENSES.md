# ASSET_LICENSES

**All assets in V0.1 are synthetic placeholders created by this project** with
`tools/generate_placeholder_assets.py` (numpy + Pillow, seeded, fully reproducible). They are
dedicated to the public domain under **CC0 1.0**. No third-party assets, fonts (Godot's built-in default font is used),
samples, models or AI-service outputs are included.

| Asset | Files | Origin | License |
|---|---|---|---|
| Textures (6): plaster_wall, floor_tiles, ceiling_panel, wood_dark, metal_dark, screen_static | `assets/textures/*.png` | procedural noise/pattern | CC0 (own) |
| Ambience loops (4): room_tone, fluorescent_hum, elevator_motor, distant_murmur | `assets/audio/ambience/*.wav` | synthesised noise/tones (the "murmur" is filtered noise, not speech) | CC0 (own) |
| SFX (20): doors, footsteps ×4, key, flashlight click, power on/off, report ok/fail, distant thud, lift bell (`lift_ding`), lift doors (`lift_doors`), door knocks (`knock`, V0.2), … | `assets/audio/sfx/*.wav` | synthesised | CC0 (own) |
| Icon | `icon.svg` | hand-written SVG | CC0 (own) |
| Geometry | — | built in code from boxes (`Blockout`); on-screen "monitors" are labelled PLACEHOLDER | n/a |

**Quality note:** these are stand-ins to make the game testable. They are not representative of final art or audio.
Before any release every placeholder is to be replaced and this file updated (Godot Engine itself is MIT-licensed).
