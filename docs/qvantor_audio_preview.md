# Qvantor experimental SFX profile

Enable **Settings → Developer Access → Experimental sound effects** (available only with Developer Tools unlocked). Off is the original sound bank. You can compare the same combat and map flow without altering saved game state, music, animation timing, or sound effects volume. Locking Developer Settings restores original cues. A currently running map engine loop swaps in place; old impact tails are stopped. The new bank is lazily loaded.

## Audit scope

Inventory checked 375 WAV filenames and recorded CC0 source metadata across all 14 packs. Decoded 66 candidate WAVs from the actual Drive copies and measured source length, peak/RMS, mono loss and processed length; 53 selected files cover the existing 42 cue IDs. This is a technical and semantic audio audit, not a listening-room or phone playback verdict. No added music, new event triggers, or every-pack import. Roughly 4.1 MB of selected 16-bit mono 32 kHz PCM before packaging. Transient clips are bounded to their role; some long designs use only their beginning with a short tail fade, and the engine loop preserves its length with a small crossfade. Headroom: processed peak at or below -3 dBFS, capped RMS about -15 dBFS, original SFX bus/limiter/voice pool stay intact.

| Pack | Inventory | Decoded | Used | Disposition |
| --- | ---: | ---: | ---: | --- |
| Spaceship & UFO SFX: Engines, Ambience Loops, Machine Hums | 30 | 5 | 3 | Engine and takeoff; reserve other ambience until a dedicated ambient mix. |
| Cinematic Booms & Trailer Hits | 26 | 6 | 6 | Heavy impacts and explosions, keep distant rumbles separate from minor hits. |
| Power Up & Power Down SFX, Energy Sword Sounds | 30 | 7 | 6 | Energy activation and shield power/down; omit sword-specific sustained sounds. |
| Sci-Fi Weapon SFX: Lasers, Blasters, Charge-Ups & Zaps | 30 | 13 | 13 | Distinct laser, plasma, rail, EMP, ion and electric cues. |
| Alarm & Siren SFX: Sirens, Alarm Clocks, Warnings | 27 | 2 | 1 | One restrained warning; leave real-world sirens and lengthy alarms out. |
| Computer, Radar & Sonar SFX: Robots, Morse Code, Pings | 32 | 6 | 3 | Short access and data cues; reserve longer scanning loops. |
| Glitch SFX: Digital Glitches, Stutters, Errors & Static | 30 | 5 | 4 | Trap, drain and failure textures, omit broadband static beds. |
| Notification Sounds & Chimes | 27 | 2 | 2 | Resource confirmation and soft digital feedback. |
| Success, Level Up & Reward Sounds | 28 | 6 | 3 | Reward and repair; avoid long fanfares for repeated gains. |
| Synthesized UI Sounds: Clicks, Hovers and Pop-ups | 20 | 8 | 8 | Primary short interaction sounds; no pointer-hover noise added. |
| Synthesized Whooshes, Transitions and Wind | 20 | 5 | 3 | Card movement and propulsion/ordnance whooshes; no weather loop added. |
| 8-Bit Retro Game Sounds: Coins, Jumps, Power-ups and Hits | 24 | 0 | 0 | Reserved: overt 8-bit style does not fit current premium UI. |
| Cartoon SFX: Pops, Bubbles, Boings & Slide Whistles | 30 | 0 | 0 | Reserved: obvious slapstick and vocal sounds clash with tone. |
| Magic SFX: Spells, Sparkles, Teleports & Portals | 21 | 1 | 1 | A shield shimmer variant; reserve portal or teleport effects for bespoke PoI art. |

## Event mapping

| Event | Selected source clip(s) | Processed seconds |
| --- | --- | --- |
| `map_departure` | [spaceship-engine-start](https://qvantor.itch.io/spaceship-ufo-machine-hum-sfx) | 1.90 |
| `map_engine` | [spaceship-engine-loop](https://qvantor.itch.io/spaceship-ufo-machine-hum-sfx) | 19.96 |
| `map_arrival` | [access-granted-beep](https://qvantor.itch.io/computer-radar-sonar-sfx) | 0.55 |
| `card_select` | [ui-hover-digital-blip](https://qvantor.itch.io/ui-sounds-clicks-hovers-popups) | 0.10 |
| `card_play` | [ui-button-press-deep](https://qvantor.itch.io/ui-sounds-clicks-hovers-popups), [ui-panel-slide-in](https://qvantor.itch.io/ui-sounds-clicks-hovers-popups) | 0.08, 0.16 |
| `card_discard` | [swish-swipe-short](https://qvantor.itch.io/whooshes-transitions-wind), [ui-panel-slide-out](https://qvantor.itch.io/ui-sounds-clicks-hovers-popups) | 0.28, 0.15 |
| `materials_gain` | [glass-ping-notification](https://qvantor.itch.io/notification-sounds-chimes) | 0.48 |
| `energy_gain` | [digital-notification-blips](https://qvantor.itch.io/notification-sounds-chimes) | 0.48 |
| `crew_gain` | [computer-beep-boop](https://qvantor.itch.io/computer-radar-sonar-sfx) | 0.37 |
| `resource_drain` | [ui-toggle-switch-off](https://qvantor.itch.io/ui-sounds-clicks-hovers-popups), [glitch-ui-blip](https://qvantor.itch.io/glitch-sfx-digital-glitches-stutters-errors-static) | 0.07, 0.31 |
| `production_gain` | [device-power-on](https://qvantor.itch.io/power-up-power-down-energy-sword-sfx) | 0.85 |
| `production_loss` | [computer-shut-down](https://qvantor.itch.io/computer-radar-sonar-sfx), [glitchy-power-down](https://qvantor.itch.io/glitch-sfx-digital-glitches-stutters-errors-static) | 0.80, 0.80 |
| `shield_hit` | [electric-zap](https://qvantor.itch.io/sci-fi-weapon-sfx-lasers-blasters-charge-ups-zaps), [energy-sword-clash](https://qvantor.itch.io/power-up-power-down-energy-sword-sfx) | 0.35, 0.65 |
| `shield_break` | [force-field-power-down](https://qvantor.itch.io/power-up-power-down-energy-sword-sfx) | 1.05 |
| `hull_hit` | [metal-impact](https://qvantor.itch.io/cinematic-booms-trailer-hits), [heavy-slam-impact](https://qvantor.itch.io/cinematic-booms-trailer-hits) | 0.72, 0.58 |
| `hull_repair` | [heal-restore](https://qvantor.itch.io/success-level-up-reward-sounds) | 0.85 |
| `destruction_burst` | [short-punchy-boom](https://qvantor.itch.io/cinematic-booms-trailer-hits), [distorted-impact](https://qvantor.itch.io/cinematic-booms-trailer-hits) | 0.73, 0.65 |
| `ship_destroyed` | [synthesized-explosion](https://qvantor.itch.io/cinematic-booms-trailer-hits), [boom-with-rumble](https://qvantor.itch.io/cinematic-booms-trailer-hits) | 3.30, 3.30 |
| `systems_failure_warning` | [spaceship-alarm](https://qvantor.itch.io/alarm-siren-sfx) | 1.05 |
| `systems_failure_defeat` | [ship-systems-power-down](https://qvantor.itch.io/power-up-power-down-energy-sword-sfx) | 2.20 |
| `emp_charge` | [weapon-charge-up](https://qvantor.itch.io/sci-fi-weapon-sfx-lasers-blasters-charge-ups-zaps) | 1.40 |
| `emp_ready` | [quick-charge-ready](https://qvantor.itch.io/sci-fi-weapon-sfx-lasers-blasters-charge-ups-zaps) | 0.55 |
| `emp_fire` | [emp-blast](https://qvantor.itch.io/sci-fi-weapon-sfx-lasers-blasters-charge-ups-zaps) | 1.25 |
| `ship_departure` | [spaceship-takeoff](https://qvantor.itch.io/spaceship-ufo-machine-hum-sfx) | 3.50 |
| `ui_select` | [ui-hover-digital-blip](https://qvantor.itch.io/ui-sounds-clicks-hovers-popups), [ui-hover-soft-tone](https://qvantor.itch.io/ui-sounds-clicks-hovers-popups) | 0.10, 0.12 |
| `ui_confirm` | [ui-click-crisp](https://qvantor.itch.io/ui-sounds-clicks-hovers-popups), [ui-click-soft-tap](https://qvantor.itch.io/ui-sounds-clicks-hovers-popups) | 0.03, 0.05 |
| `upgrade_acquired` | [level-up-synth](https://qvantor.itch.io/success-level-up-reward-sounds) | 1.38 |
| `result_reveal` | [success-chime](https://qvantor.itch.io/success-level-up-reward-sounds) | 0.92 |
| `weapon_charge` | [power-up-swoosh](https://qvantor.itch.io/power-up-power-down-energy-sword-sfx) | 1.00 |
| `weapon_discharge` | [blaster-shot](https://qvantor.itch.io/sci-fi-weapon-sfx-lasers-blasters-charge-ups-zaps), [alien-blaster](https://qvantor.itch.io/sci-fi-weapon-sfx-lasers-blasters-charge-ups-zaps) | 0.36, 0.61 |
| `shield_restore` | [force-field-power-up](https://qvantor.itch.io/power-up-power-down-energy-sword-sfx), [magic-shield](https://qvantor.itch.io/magic-sfx-spells-sparkles-teleports-portals) | 0.85, 0.85 |
| `trap_trigger` | [glitch-impact-hit](https://qvantor.itch.io/glitch-sfx-digital-glitches-stutters-errors-static), [glitch-noise-burst](https://qvantor.itch.io/glitch-sfx-digital-glitches-stutters-errors-static) | 0.92, 0.56 |
| `weapon_heavy` | [ion-cannon-blast](https://qvantor.itch.io/sci-fi-weapon-sfx-lasers-blasters-charge-ups-zaps) | 0.87 |
| `weapon_plasma` | [plasma-cannon-blast](https://qvantor.itch.io/sci-fi-weapon-sfx-lasers-blasters-charge-ups-zaps) | 0.87 |
| `weapon_missile` | [whoosh-fast-pass-by](https://qvantor.itch.io/whooshes-transitions-wind) | 0.60 |
| `weapon_kinetic` | [heavy-slam-impact](https://qvantor.itch.io/cinematic-booms-trailer-hits) | 0.58 |
| `weapon_electric` | [lightning-gun-shot](https://qvantor.itch.io/sci-fi-weapon-sfx-lasers-blasters-charge-ups-zaps), [tesla-coil-arc](https://qvantor.itch.io/sci-fi-weapon-sfx-lasers-blasters-charge-ups-zaps) | 0.57, 1.25 |
| `weapon_boarding` | [ui-button-press-deep](https://qvantor.itch.io/ui-sounds-clicks-hovers-popups), [metal-impact](https://qvantor.itch.io/cinematic-booms-trailer-hits) | 0.08, 0.72 |
| `weapon_torpedo` | [whoosh-deep-heavy](https://qvantor.itch.io/whooshes-transitions-wind) | 0.85 |
| `weapon_railgun` | [railgun-shot](https://qvantor.itch.io/sci-fi-weapon-sfx-lasers-blasters-charge-ups-zaps) | 0.78 |
| `ordnance_impact` | [short-punchy-boom](https://qvantor.itch.io/cinematic-booms-trailer-hits), [heavy-slam-impact](https://qvantor.itch.io/cinematic-booms-trailer-hits) | 0.73, 0.58 |
| `weapon_laser_pulse` | [laser-zing-shot](https://qvantor.itch.io/sci-fi-weapon-sfx-lasers-blasters-charge-ups-zaps), [sniper-laser-shot](https://qvantor.itch.io/sci-fi-weapon-sfx-lasers-blasters-charge-ups-zaps) | 0.42, 0.45 |

## Verification and further listening

`tests/qvantor_sfx_test.gd` covers the alternate event identity, every mapped stream, policy invariants, one-shot loop flags, shared weapon throttling, live map loop switching, mute, and the actual shared settings switch when running the full game. Keep both banks available for A/B phone testing. Check ear fatigue for repeated card/small resource events, the separation of shield vs hull, explosion tail overlap, engine loop seam, and sound effects/music balance. The unselected effects remain in the archive and are candidates for distinct future ambience, PoI transitions and storm/terrain audio. Do not remove the stock bank or add unreviewed full packs.
