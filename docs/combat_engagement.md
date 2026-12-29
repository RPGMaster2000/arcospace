# Starfront combat engagement

Starfront contact opens a hostile dossier while a separate prepared battle board waits for authorization. This supersedes the committed-contact panel and short handoff described in [Starfront contact assessment](starfront_assessment.md) and [Starfront combat handoff](starfront_combat_handoff.md). Remote inspection, the older 2D exploration fallback, the authored guided exercise and unrelated Warzone routes retain their established gameplay contracts.

## Encounter lifecycle

- The swept strategic contact records whether the contacted ship was the selected destination. A deliberate contact can be withdrawn from without spending strategic time or consuming the encounter. Punitive fleets and incidental contact remain mandatory. Withdrawal releases that contact and suppresses only its current overlapping encounter sphere until separation or a deliberate new approach.
- `EngagementFlow` owns the camera receipt, frozen-frame sweep, parked map, presentation-only deployment and assessment. The map and its camera remain mounted, but its viewport and processing are disabled during the dossier and battle. The dossier uses a separate miniature and a one-shot blur of the frozen map. The prepared board viewport remains parked until Engage. The exact deployed board, ship instances, lighting, environment and camera become the active battle. There is no second battle-world allocation at authorization.
- `ExpeditionState.preview_battle_setup` constructs the same detached starting values as entry. Preview never opens a battle or spends preparation, initializes hands, advances the modifier RNG or starts a turn. `ExpeditionPersistence.checkpoint_battle` still saves before `prepare_battle` consumes the existing ledgers and initializes the board. The tutorial uses its existing authored setup and predetermined hand.
- Explicit direct entry remains available for deterministic developer and regression calls. It disposes any uncommitted presentation before starting its authorized battle; the normal Engage action promotes the deployed board in place.
- `ExpeditionBattle` binds the normal result signals to the promoted deployment. Results, rewards, strategic encounter time, progression and return continue through existing rules. The reverse transition parks the battle renderer before restoring the original strategic scene.

## Recovered sublight countermeasures

The definitions originate in commit `2b08af77` and the existing [chasedown rules](chasedown_rewards.md). They remain editable in `ExpeditionRules.chasedown_responses`.

| Opening preparation | Player adjustment |
| --- | --- |
| Red Alert | +4 Shields, -3 Energy |
| Evasive Maneuvers | +3 EMP charge, -4 Shields |
| Overcharge Weapons | +5 Energy, -3 Hull, minimum 1 |
| Hold Course | No adjustment |

The interface projects one exclusive choice. The existing reserve penalty cap, zero shield floor and EMP cap below immediate activation apply. Values are opening battle values and normally consumed in play. The chosen index is recorded only at authorization in the pre-entry save checkpoint. Reloading an uncommitted assessment starts with no selection. Reloading an authorized battle carries the committed response and restores its combat checkpoint. The first scripted tutorial fight retains its authored starting conditions and guided hand. The historical random sublight-chasedown route and rewards retain their rules.

## Interface and choreography

The hostile dossier frames an independently animated enemy miniature above two equal-width responsive readouts. Shared strategic glyphs distinguish Hull, Shields, player EMP, starting reserves and production. Enemy EMP is not displayed; pending player adjustments and real enemy doctrine or Command Collapse remain visible when relevant. The arrival-only urgency line is separate from Homeworld integrity on the strategic chart. Tap the color-coded modifier name (the sole subtitle beneath the contact heading) to disclose hazard effects, event scheduling and local support without advancing strategic time. The countermeasure row appears only for eligible forced contact. Compact centered authorization and cancellation retain their touch targets; the same chart Settings cog sits at the lower right and opens the existing menu.

The hostile dossier parks the prepared battlefield until authorization. Authorization retracts the intelligence in about 0.5 seconds. Front and flank entrances take 6 seconds, neutral takes 2.8 seconds, enemy-led rear contact takes 6.23 seconds and player-led pursuit takes 6 seconds. The same 0.48 second systems-online beat and production HUD and opening-hand animation follow. The combat track crossfades during authorization. Cancellation returns to the parked chart through the frozen-frame transition. Reduced Motion/Skip Cinematics use direct settlement and the existing reduced/instant HUD boot.

The frozen entry environment selects the existing asteroid, storm, solar, rift or deep-space arena. Normal contacts close to an existing planet use the authored orbital arena with the nearby planet name, type, seed, material, cloud and atmosphere composition. Gas giants use the existing high-quality ringed orbital asset. The local star tint softens the production light rig, and the light fill keeps ship identity readable. Contact appearance metadata is optional and validated in the saved environment, so old saves decode normally. Asteroid and storm mechanics retain the existing round scheduler.

The production shield restoration and engine components are reused as complete effects. Original publisher archive files for the imported VFX packs were not present in the checkout. The runtime provenance files and existing compositions are available under `third_party/combat_vfx`; no claim is made about unexamined archive layers. No light-shaft or external asset dependency is introduced.

## Approach-driven entrances

At the swept contact instant, DefenseState computes the signed XZ-plane angle from incoming player velocity to the contact's position relative to the player. The optional bearing lives in the existing defense snapshot, so the preview cannot reroll on camera movement, countermeasure selection or Continue. Its sign mirrors port/starboard; positive rotates +X toward +Z in the map plane, independent of the map camera. Absolute angles up to 45 degrees select front, from above 45 to below 135 degrees select flank, and 135 through 180 degrees select rear. Zero/near-zero player velocity, coincident centers, and historical contacts without the field select a stable neutral profile.

At that same swept hit, the solver also checks the enemy's active leg velocity against the enemy-to-player vector. An absolute enemy-relative bearing of 135–180 degrees (within 45 degrees of the stern) and a negative radial relative-velocity dot product select the player-led rear profile. The optional signed `contact_pursuit_bearing` is persisted with the encounter. Without a usable hostile heading, a closing gap, or the aft angle, the existing player-relative classification applies. Older saves omit the new field and retain their previous entrance. The selection never changes travel speed, route planning, encounter authorization or combat mechanics.

`scripts/presentation/star_system/engagement_choreography.gd` holds the angle limits, ship tracks and hull-relative camera shot data. Head-on begins low against the player hull, then cuts to a separated opposing vessel; the mirrored flank tracks cross and turn through two tracking views. The final view eases into the authored combat camera. Rear selection delegates to `engagement_rear_pursuit.gd`, which defines its own three-dimensional flight and camera timing. The initial battlefield pose remains hidden behind the dossier until authorization. The board owns the ship root pose until settlement, when normal combat idle resumes from the precise authored transforms. Hull-bound fitting supports varying hull sizes. Reduced Motion and Skip Cinematics directly settle to combat, including a skip requested mid-maneuver. The hand and combat state initialize at the existing authorization boundary.

### Rear pursuit reversal

The rear trajectory is normalized to the actual authored combat separation. The pursuer closes on a separate decelerating course while the player builds thrust and pitches into the climb. A cubic three-dimensional boost passes over the hostile course with measured hull clearance. A horizontal semicircle reverses the player's heading, with the instantaneous tangent determining orientation and a gradual bank determining roll. The final braking curve matches the turn's entry and exit speeds and lands at the original combat transform. The camera moves through the player's wake, tracks its hull alone during the middle turn, then widens into the existing tactical shot. It retains the same World3D, lighting, local planet or storm and ship models.

| Flight stage | Duration |
| --- | --- |
| Engine buildup | 0.72 s |
| Climbing pass | 1.38 s |
| Broad banking turn | 3.05 s |
| Enemy reveal and braking settlement | 1.08 s |

The existing propulsion nozzles, exhaust, engine loop, departure cue and combat music are driven by the flight timeline. The normal systems-online and hand boot follow settlement. Engine-loop audio falls back to idle at the final pose; a skipped rear entry releases the cinematic thrust and audio immediately.

The rendered angle suite produces the detailed rear captures when `ARCOSPACE_REAR_CAPTURE=1` is set. Use `ARCOSPACE_REAR_CAPTURE_ONLY=1` alongside it to focus the capture run on rear contacts, retaining the accessibility cases. The default capture uses an actual Homeworld orbital contact. The large Titania/Sentinel Dreadnought and small Thunderbolt/Scrap Skiff captures exercise both signed mirrors in open space. Full-resolution stills are 1280 × 720; the silent video samples the complete rendered authorization through the usable hand at 8 fps.

- [Complete rendered authorization](angle_entrances/rear-reversal.webm)
- [Assessment](angle_entrances/rear-assessment.webp), [engine buildup](angle_entrances/rear-buildup.webp), [vertical pass](angle_entrances/rear-vertical-pass.webp), [begin turn](angle_entrances/rear-turn-begin.webp), [mid-turn](angle_entrances/rear-maneuver.webp), [enemy reveal](angle_entrances/rear-reveal.webp), [settled](angle_entrances/rear-settled.webp), [combat ready](angle_entrances/rear-combat.webp)
- [Large hull assessment](angle_entrances/rear-large-assessment.webp), [large hull pass](angle_entrances/rear-large-pass.webp), [large hull turn](angle_entrances/rear-large-turn.webp)
- [Small hull assessment](angle_entrances/rear-small-assessment.webp), [small hull pass](angle_entrances/rear-small-pass.webp), [small hull turn](angle_entrances/rear-small-turn.webp)

### Player-led rear pursuit

When the player overtakes a moving hostile, the hidden staging pose places the hostile ahead with both vessels facing along the incoming course. The player builds thrust and closes the separated gap while the hostile banks out and reverses into the tactical shot. The player-tracking camera cuts to a second angle for the turn; propulsion, signed mirroring and exact authored settlement reuse the rear presentation infrastructure. A real selected-target travel fixture on the original main reproduced an enemy-relative 180-degree approach incorrectly classified as front (player-relative bearing approximately zero). The same fixture now selects and restores the player-led profile through Continue; a 90-degree enemy-relative side approach retains front. The previous enemy-led rear reversal remains covered by the original angle test.

[Historical player-led pursuit](angle_entrances/player-led-rear.webm) predates the current timing and framing. Use `ARCOSPACE_PLAYER_PURSUIT_CAPTURE=1` with `starfront_player_pursuit_test` in the rendered runner to record the current sequence.

### Angle comparison captures

Current desktop Compatibility captures use the live contact fixture (seed 1042), with the board sampled at the indicated timeline positions and the last frame taken after the real combat handoff. The first seven frames omit the dossier and HUD so the shot can be inspected; the final frame shows the playable hand. The front/flank samples do not run the live tween's engine-boost cue. Their time labels account for the production sine easing; pursuit uses its linear clock. These are sampled stills, not proof of motion comfort or performance.

- [Head-on](angle_entrances/capital-pass/front.svg), [starboard flank](angle_entrances/capital-pass/flank-right.svg), [port flank](angle_entrances/capital-pass/flank-left.svg), [player-led pursuit](angle_entrances/capital-pass/player-rear.svg)
- [Initial and final transforms](angle_entrances/capital-pass/transforms.md), including the camera and FOV. [Mobile-renderer ultrawide flank sample](angle_entrances/capital-pass/mobile-ultrawide-flank.webp) is a desktop GPU capture at 1600 × 720, not a physical Android observation.

Reproduce the stills with `ARCOSPACE_SHOT_STUDY=1` and `starfront_angle_entrance_test`, and `ARCOSPACE_PLAYER_PURSUIT_CAPTURE=1` and `starfront_player_pursuit_test` in the Compatibility rendered runner; run `python tools/build_capital_contact_sheets.py` afterward. `ARCOSPACE_SHOT_ULTRAWIDE=1` switches the angle fixture to 1600 × 720. The sheet builder uses the named local runner logs and embeds the rendered frames in the SVGs.

The following captures are historical and predate the current front, flank and player-led pursuit shots.

| Approach | Assessment | Mid-maneuver | Combat ready |
| --- | --- | --- | --- |
| Front | [Assessment](angle_entrances/front-assessment.webp) | [Maneuver](angle_entrances/front-maneuver.webp) | [Combat](angle_entrances/front-combat.webp) |
| Flank +90° | [Assessment](angle_entrances/flank-right-assessment.webp) | [Maneuver](angle_entrances/flank-right-maneuver.webp) | [Combat](angle_entrances/flank-right-combat.webp) |
| Flank -90° | [Assessment](angle_entrances/flank-left-assessment.webp) | [Maneuver](angle_entrances/flank-left-maneuver.webp) | [Combat](angle_entrances/flank-left-combat.webp) |
| Rear, forced | [Assessment](angle_entrances/rear-assessment.webp) | [Maneuver](angle_entrances/rear-maneuver.webp) | [Combat](angle_entrances/rear-combat.webp) |
| Neutral fallback | [Assessment](angle_entrances/fallback-assessment.webp) | [Maneuver](angle_entrances/fallback-maneuver.webp) | [Combat](angle_entrances/fallback-combat.webp) |

`tests/starfront_angle_entrance_test.gd` covers angle boundaries, handedness, real contact intent and save roundtrips, selection/pose stability, forced pursuit order, same-instance combat, exact settlement and accessibility. Its headless geometry cases sample all mirrored tracks on large and small hulls, including rear tangent alignment and speed continuity. The rendered runner checks the actual assessment band, visible vertical pass, enemy exclusion and reveal, and exact settlement before the hand opens. Physical OnePlus motion comfort, audio and practical hull readability remain manual checks.

## Historical desktop captures

Godot 4.7.2, Windows OpenGL Compatibility, 686 x 384 through 1280 x 720. Captures use the live contact and battle handoff regression paths with full cinematic/HUD motion enabled and the existing battle-quality fixtures.

- [Contact acquisition](combat_engagement/contact-acquired.webp) and [establishing shot](combat_engagement/establishing.webp)
- [Voluntary assessment](combat_engagement/voluntary.webp), [forced interception](combat_engagement/forced.webp) and [selected countermeasure](combat_engagement/countermeasure.webp)
- [Authorization maneuver](combat_engagement/maneuver.webp), [active combat](combat_engagement/combat.webp) and [return to Starfront](combat_engagement/return.webp)
- [Asteroid belt](combat_engagement/asteroid-belt.webp), [Ion storm](combat_engagement/ion-storm.webp) and [planetary orbit](combat_engagement/planetary-orbit.webp)

## Historical verification

Run `tools/run_regressions.py --script starfront_assessment_test --script starfront_combat_handoff_test` in an imported checkout. The same scripts are registered for Compatibility and Mobile in `tools/run_rendered_regressions.py`. To observe the full hand boot and choreography, set `ARCOSPACE_BATTLE_HUD_BOOT=1` and `ARCOSPACE_BATTLE_CINEMATICS=1` before the rendered runner. The tests drive real travel, cancellation, countermeasure selection, overlap protection, a restored forced assessment, entry checkpoint, same-instance handoff, results/return and opening modifier state in three arenas.

The native tests use dummy audio. Physical Android touch/Back, landscape safe areas, cinematic audio mix and performance remain device checks.

## Hostile contact dossier foundation

Committed contact parks the prepared battlefield viewport and presents a hostile miniature from the detached enemy profile over the existing frozen chart texture. The miniature uses the PoI viewport budget and hull factory, with a single one-shot 384×216 bokeh pass. The dossier uses the shared panel frame and holographic reveal. Countermeasure projections remain detached from the encounter. Engage closes the dossier, calls the board's presentation-only `initialize_engagement_entrance`, and restores the prepared battlefield viewport before the existing angle-selected maneuver. The original transforms remain the settlement target. Retreat restores the parked chart. The board remains preconstructed during the dossier, with synchronous scene construction still covered by the frozen chart.

The previous assessment optical scan and pair-framing captures describe the retired presentation. Verify the replacement with `starfront_assessment_test`, `starfront_angle_entrance_test`, `starfront_player_pursuit_test`, `starfront_combat_handoff_test` and `poi_miniature_test`. The first test captures live contact under Compatibility. Set `ARCOSPACE_DOSSIER_DESKTOP=1` for the desktop-sized dossier capture. Actual Android touch, layout and performance remain separate checks.

The current software-rendered Compatibility captures show the [desktop dossier](contact_dossier/hostile-desktop.webp) at 1280×720 and the [ultrawide dossier](contact_dossier/hostile-ultrawide.webp) at 804×360. These are desktop captures and do not establish device performance.
