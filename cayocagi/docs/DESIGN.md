# Design (v0.1)

**Loop:** tap the demlik (empty → brewing → ready with N glasses) → each tap takes a glass into your hand
(capacity limited) → tap the simit stand for a simit → tap a customer seat to serve everything in your hand that
they still want. The bin empties the hand. A day lasts 75 s; no new customers in the last 8 s; whoever remains at
the end leaves without counting as lost.

**Customers:** arrive every ~7 s (shorter on later days), order çay / simit / both; day ≥3 adds two teas, day ≥5
two teas + simit. Patience 22 s (+4 s per extra item); at 0 they leave (lost).
**Money:** çay 6 TL, simit 9 TL, tip up to 50 % of the price depending on remaining patience (none below 40 %).
**Stars:** happy/(happy+lost) ≥ 0.9 → 3, ≥ 0.7 → 2, ≥ 0.4 → 1.
**Upgrades:** seats 3→6, hand 2→4, pot 4→8 glasses, brew time 8→3 s, patience 22→34 s (`Game.UPGRADES`).
**Day-1 hints** guide the first brew/take/serve. Back button / app pause = pause screen.
**Screens:** main menu → shop (day) → day end (stars, upgrades) → next day. Save after every day and purchase.
Layout: 720×1280, `canvas_items`/`expand`. No audio. Art = placeholder shapes drawn in code.
