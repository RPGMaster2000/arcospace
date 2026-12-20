# Starfront combat engagement

Starfront contact now opens a battle-quality assessment in the same 3D board used for authorized combat. This supersedes the committed-contact panel and short handoff described in [Starfront contact assessment](starfront_assessment.md) and [Starfront combat handoff](starfront_combat_handoff.md). Remote inspection, the older 2D exploration fallback, the authored guided exercise and unrelated Warzone routes retain their established gameplay contracts.

## Encounter lifecycle

- The swept strategic contact records whether the contacted ship was the selected destination. A deliberate contact can be withdrawn from without spending strategic time or consuming the encounter. Punitive fleets and incidental contact remain mandatory. Withdrawal releases that contact and suppresses only its current overlapping encounter sphere until separation or a deliberate new approach.
- `EngagementFlow` owns the camera receipt, frozen-frame sweep, parked map, presentation-only deployment and assessment. The map and its camera remain mounted, but its viewport and processing are disabled while the arena is visible. The exact deployed board, ship instances, lighting, environment and camera become the active battle. There is no second battle-world allocation at authorization.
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

The full-screen comparison frames the player and hostile vessels above mirrored compact intelligence, segmented Hull meters and resource glyphs. It includes actual starting reserves, production, pending preparation and EMP information, enemy doctrine, Homeworld urgency and explicit hazard effects and schedules. The countermeasure row appears only for eligible forced contact. Settings are available during assessment.

Normal arrival uses roughly 0.6 seconds of contact acquisition, 0.8 seconds of strategic approach, a 0.8 second diagonal reveal, 1.2 seconds establishing the battle pair, and 0.55 seconds of staggered holographic activation. Authorization retracts the intelligence in about 0.5 seconds, then uses a 2.8 second approach-driven camera/ship maneuver with an engine accent, a 0.48 second systems-online beat, and the production 1.65 second HUD and opening-hand animation. The combat track crossfades during authorization. Cancellation takes about 1.9 seconds. Reduced Motion/Skip Cinematics use direct settlement and the existing reduced/instant HUD boot.

The frozen entry environment selects the existing asteroid, storm, solar, rift or deep-space arena. Normal contacts close to an existing planet use the authored orbital arena with the nearby planet name, type, seed, material, cloud and atmosphere composition. Gas giants use the existing high-quality ringed orbital asset. The local star tint softens the production light rig, and the light fill keeps ship identity readable. Contact appearance metadata is optional and validated in the saved environment, so old saves decode normally. Asteroid and storm mechanics retain the existing round scheduler.

The production shield restoration and engine components are reused as complete effects. Original publisher archive files for the imported VFX packs were not present in the checkout. The runtime provenance files and existing compositions are available under `third_party/combat_vfx`; no claim is made about unexamined archive layers. No light-shaft or external asset dependency is introduced.

## Approach-driven entrances

At the swept contact instant, DefenseState computes the signed XZ-plane angle from incoming player velocity to the contact's position relative to the player. The optional bearing lives in the existing defense snapshot, so the preview cannot reroll on camera movement, countermeasure selection or Continue. Its sign mirrors port/starboard; positive rotates +X toward +Z in the map plane, independent of the map camera. Absolute angles up to 45 degrees select front, from above 45 to below 135 degrees select flank, and 135 through 180 degrees select rear. Zero/near-zero velocity, coincident centers, and historical contacts without the field select a stable neutral profile.

`scripts/presentation/star_system/engagement_choreography.gd` holds the angle limits, four keyframe times, normalized ship translation/turn/bank tracks, camera distance/yaw/shoulder anchors and the fixed 2.8-second maneuver duration. The front track breaks past the other ship, both mirrored flank tracks sweep outward, and the rear track reverses pursuit. The forced rear player waits through the first 12% of the maneuver while the pursuer moves. Assessment uses each track's initial pose, with camera-only motion during arrival. The board owns the ship root pose until settlement; normal engine/idle presentation continues and normal combat idle resumes from the precise authored rest transforms. Hull-bound fitting and a separation guard support varying hull sizes. Reduced Motion and Skip Cinematics set the static assessment and directly settle to the combat pose. The existing card/HUD boot begins at the same authorization boundary.

### Angle comparison captures

All captures use the same seed, vessels, environment and 1280 × 720 landscape resolution with full motion and opening-hand animation enabled. Each row is captured from the actual contact and authorization route.

| Approach | Assessment | Mid-maneuver | Combat ready |
| --- | --- | --- | --- |
| Front | [Assessment](angle_entrances/front-assessment.webp) | [Maneuver](angle_entrances/front-maneuver.webp) | [Combat](angle_entrances/front-combat.webp) |
| Flank +90° | [Assessment](angle_entrances/flank-right-assessment.webp) | [Maneuver](angle_entrances/flank-right-maneuver.webp) | [Combat](angle_entrances/flank-right-combat.webp) |
| Flank -90° | [Assessment](angle_entrances/flank-left-assessment.webp) | [Maneuver](angle_entrances/flank-left-maneuver.webp) | [Combat](angle_entrances/flank-left-combat.webp) |
| Rear, forced | [Assessment](angle_entrances/rear-assessment.webp) | [Maneuver](angle_entrances/rear-maneuver.webp) | [Combat](angle_entrances/rear-combat.webp) |
| Neutral fallback | [Assessment](angle_entrances/fallback-assessment.webp) | [Maneuver](angle_entrances/fallback-maneuver.webp) | [Combat](angle_entrances/fallback-combat.webp) |

`tests/starfront_angle_entrance_test.gd` covers angle boundaries, handedness, real contact intent and save roundtrips, selection/pose stability, forced pursuit order, same-instance combat, exact settlement and accessibility. Its headless geometry cases sample all mirrored tracks on large and small hulls. The rendered runner exercises normal timing and produces the comparison screenshots. Physical OnePlus motion comfort, audio and practical hull readability remain manual checks.

## Desktop captures

Godot 4.7.2, Windows OpenGL Compatibility, 686 x 384 through 1280 x 720. Captures use the live contact and battle handoff regression paths with full cinematic/HUD motion enabled and the existing battle-quality fixtures.

- [Contact acquisition](combat_engagement/contact-acquired.webp) and [establishing shot](combat_engagement/establishing.webp)
- [Voluntary assessment](combat_engagement/voluntary.webp), [forced interception](combat_engagement/forced.webp) and [selected countermeasure](combat_engagement/countermeasure.webp)
- [Authorization maneuver](combat_engagement/maneuver.webp), [active combat](combat_engagement/combat.webp) and [return to Starfront](combat_engagement/return.webp)
- [Asteroid belt](combat_engagement/asteroid-belt.webp), [Ion storm](combat_engagement/ion-storm.webp) and [planetary orbit](combat_engagement/planetary-orbit.webp)

## Focused verification

Run `tools/run_regressions.py --script starfront_assessment_test --script starfront_combat_handoff_test` in an imported checkout. The same scripts are registered for Compatibility and Mobile in `tools/run_rendered_regressions.py`. To observe the full hand boot and choreography, set `ARCOSPACE_BATTLE_HUD_BOOT=1` and `ARCOSPACE_BATTLE_CINEMATICS=1` before the rendered runner. The tests drive real travel, cancellation, countermeasure selection, overlap protection, a restored forced assessment, entry checkpoint, same-instance handoff, results/return and opening modifier state in three arenas.

The native tests use dummy audio. Physical Android touch/Back, landscape safe areas, cinematic audio mix and performance remain device checks.
