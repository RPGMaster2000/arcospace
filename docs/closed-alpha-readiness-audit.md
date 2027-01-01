# Closed-alpha readiness audit

Audit baseline: main `94ef495c6b58a8f2095a037b40d58597eb292255`. The title-to-drydock music change in #413 merged afterward; the observations below do not verify its audible behavior.

## Observed locally

- A fresh-profile Compatibility session reached the title, ship selection, launch, guided Starfront interception, an interrupted-combat Continue, victory, a skill purchase and a card upgrade. At the outpost, full repair restored six Hull for six Salvage, and an Ion Pulse was purchased for eight Salvage and appeared in inventory. This was an interactive desktop inspection, not a complete manual expedition; pulse deployment was covered by the fixture rather than this manual session.
- The rendered guided expedition exercised the real tutorial through victory, a skill purchase and a card upgrade (280 checks). Rendered liberation covered the assault and receipt (6,266 checks); rendered strategic pulses and interrupted-battle Continue also passed. These are fixture-driven routes, not full manual playthroughs.
- The fresh-process persistence fixture uses Titania: it purchases skills and a card upgrade, forces termination during combat, resumes the checkpoint, records a victory and verifies permadeath cleanup. Public fallback tests also covered all six ship profiles, PoI resolution, invasion pressure, strategic pulses, progression, Command Center and deck ownership.
- All 82 Python tooling tests passed. The owner-installed private GDC space, ground, UI and Starfront banks passed their `--require-private` loading and toggle checks using the dummy audio driver. This does not verify how the audio sounds; the soundtrack preview was tested with fixtures, not the owner's recordings.
- The rendered guided and interrupted-battle fixtures exited successfully but reported 76 and 6 ObjectDB instances respectively at shutdown. The headless guided run did not reproduce that warning. Its cause and any impact on a running game remain unconfirmed.

The original guided enemy-briefing prompt requested a two-ship comparison while the tutorial restricted the comparison control. The lesson now describes the enemy values visible at that step. The victory lesson now names the actual Command Center button. `guided_expedition_test.gd` reproduces both mismatches on the baseline and verifies the corrected lessons on the actual guided route. Engineering's reward hero now keeps amounts such as `0 / 19` and `+2` on one line; `skill_grid_ui_test.gd` covers the compact layout.

[Before](readiness-review/briefing-before.webp) · [After](readiness-review/briefing-after.webp): actual 1280×720 Compatibility captures of the same guided encounter. The corrected lesson was also inspected at [804×360](readiness-review/briefing-after-804.webp) and [2560×1080](readiness-review/briefing-after-2560.webp).

[Skill summary before](readiness-review/skill-before.webp) · [after](readiness-review/skill-after.webp): the real Command Center at 1280×720. The screenshot run reported X11 shared-memory errors while multiple windows were active; the individual frames were inspected, and the focused UI regression passed separately.

## Follow-up verification on #414

On the public fallback build, the compact skill-grid regression also passed with Godot 4.7.2 Forward Mobile on Vulkan llvmpipe. The seed 19 short pinch profile at 1608×720 measured median map draw calls of 103 stationary, 100 while zooming and 105 during travel with zoom (652, 686 and 686 across all viewports). One checked save took 23 ms at dispatch. A 4.39 s worst travel frame on this shared software renderer warrants a device trace. The sample does not isolate a cause or predict phone frame times.

The equipment hints previously pointed to retired map buttons. They now follow Inventory → Kinetic Turret or Tactical Decoy → Deploy, with the same route in Game Reference. The occupied-planet lesson names Engage Liberation and explains when to claim victory. Compare the 804×360 Compatibility captures [before](readiness-review/planet-before.webp) and [after](readiness-review/planet-after.webp). The new checks failed on the previous copy and passed after the change in `strategic_pulses_test.gd` and `guided_context_test.gd`.

An offline diagnostic extended the existing `tools/combat_depth.gd` pilot past the mothership through surviving threats. It ran mixed, liberation and rush routes for all six ships on seeds 1, 5, 19 and 42. Of 72 simulations, 13 secured the system, 58 ended in losses and one combat drew. Each ship secured the system at least once. Titania on seed 5 cleared all three lanes on both planets and finished with 92 Homeworld integrity. Across routes, 28 liberation wins secured two lanes and six secured all three. Six used the early claim action on the player turn.

The probe checked 138 JSON save round trips for Hull, Salvage, pending choice, earned Skill Points and completion, and checked rejection of repeated victory transactions. It used the real expedition and lane models with simulated card play and result handoff. This was an ad hoc diagnostic, not a balance estimate, a UI playthrough or a substitute for restarting the game from disk.

## Still required before release sign-off

- Complete uninterrupted first-player expeditions with multiple seeds and ships, including Titania; exercise both two- and three-lane liberation, different services and rewards, strategic equipment, the mothership and surviving threats, defeat, and a new expedition. Check Save & Continue at combat and reward screens on the target device.
- Inspect all major screens and long content on a physical Android landscape phone, desktop and ultrawide. The local renderers used software rasterization. They cannot establish device performance, touch feel, thermals or memory behavior.
- Listen to all four private SFX toggles independently and the owner-only soundtrack preview on actual audio hardware. Verify #413's music continuity by listening; do not include private recordings in public packages.
- Follow [closed-alpha-release.md](closed-alpha-release.md) for signing, private bundle and platform gates. No signed Android/iOS device package or iOS simulator was built in this audit, and no tester distribution was authorized.
