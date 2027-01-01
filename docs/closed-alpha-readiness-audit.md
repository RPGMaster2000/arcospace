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

## Still required before release sign-off

- Complete uninterrupted first-player expeditions with multiple seeds and ships, including Titania; exercise both two- and three-lane liberation, different services and rewards, strategic equipment, the mothership and surviving threats, defeat, and a new expedition. Check Save & Continue at combat and reward screens on the target device.
- Inspect all major screens and long content on a physical Android landscape phone, desktop and ultrawide. The local rendered checks used software Compatibility; they do not establish Mobile renderer or physical-device performance, touch feel, thermals or memory behavior.
- Listen to all four private SFX toggles independently and the owner-only soundtrack preview on actual audio hardware. Verify #413's music continuity by listening; do not include private recordings in public packages.
- Follow [closed-alpha-release.md](closed-alpha-release.md) for signing, private bundle and platform gates. No signed Android/iOS device package or iOS simulator was built in this audit, and no tester distribution was authorized.
