# Instant starting points

Baseline main: `d60065cc93e2940ab96bef22e39491f6860f05f5` (recorded 2026-12-17). Includes [#251](https://github.com/RPGMaster2000/arcospace/pull/251), [#245](https://github.com/RPGMaster2000/arcospace/pull/245) and [#252](https://github.com/RPGMaster2000/arcospace/pull/252).

Use this map for the three small tasks below. Read any applicable repository instructions first. The baseline has no root AGENTS.md, README.md, CONTRIBUTING.md or previous CODEMAP.md. Start with the linked feature guidance and the named files. Search within the relevant code and tests for the requested wording or symbol. Expand only if a dependency requires it.

## 1. Rename a card · [PR #251](https://github.com/RPGMaster2000/arcospace/pull/251)

- The example is [cards/03_hull_patch.tres](cards/03_hull_patch.tres), whose `card_name` is now Emergency Repairs. Check [tutorial_lessons.gd](scripts/tutorial/tutorial_lessons.gd) (`BATTLE`, Repair Hull lesson) and [semantic_audition.gd](scripts/ui/semantic_audition.gd) (`Repair`, `CASES`, repair-block label) for matching current copy.
- [ai_forecast_decisions.json](docs/refactoring/ai_forecast_decisions.json) is a live expected report. [ai_modifier_forecast_test.gd](tests/ai_modifier_forecast_test.gd) (`REPORT`, `_initialize`) records `card.card_name` and compares the entire report. Update only the intended display strings, preserving decisions, order and RNG values.
- [deck_ownership_baseline.json](tests/deck_ownership_baseline.json) contains historical `last_outcome` text and resource identities. [deck_determinism_test.gd](tests/deck_determinism_test.gd) and [deck_ownership_test.gd](tests/deck_ownership_test.gd) exercise those historical saves. Preserve Hull Patch wording in historical receipts and archived balance records.
- Preserve the resource path, identity ([card_data.gd](scripts/cards/card_data.gd), `identity_key`, `with_upgrade`), costs, effects, tier, upgrades, ownership, deck order and save compatibility. Avoid a global replacement.
- Focused regression from an imported checkout: `godot --headless --path . --script res://tests/ai_modifier_forecast_test.gd`. For tutorial copy, also check `tests/guided_expedition_test.gd`. Manually inspect the card, upgraded face, tutorial prompt and Combat Bench repair-block entry. A real landscape phone is needed to judge wrapping, text legibility and tap/hold inspection.

## 2. Public Starfront tutorial or ending copy · [PR #245](https://github.com/RPGMaster2000/arcospace/pull/245)

- Copy lives in [tutorial_lessons.gd](scripts/tutorial/tutorial_lessons.gd) (`OPENING`, `BATTLE`, `CONTEXT`, especially pressure, mothership and homeworld), [game_reference.gd](scripts/ui/game_reference.gd) (`sections`, system topic) and [playtest_milestone.gd](scripts/ui/playtest_milestone.gd) (`present_starfront`, Return to Title). The tutorial controller [expedition_tutorial.gd](scripts/tutorial/expedition_tutorial.gd) consumes lesson IDs, sequencing and anchors.
- Behavior guardrails in [expedition.gd](scripts/expedition.gd) are `_starfront_slice`, `_jump`, `_finish_starfront_slice`, `_present_starfront_ending`, `_offer_playtest_milestone` and `_acknowledge_milestone`. Preserve the system 1 FTL cutoff, real secured objective, completion stats, save-before-ending and Continue restoring the ending. Preserve `starfront_playtest_complete` in [expedition_state.gd](scripts/expedition_state.gd) and [expedition_save.gd](scripts/persistence/expedition_save.gd).
- Warzone continues for developer-unlocked campaigns and eligible older saves. Keep the separate `present` System 2 milestone, `playtest_milestone_acknowledged`, Warzone help and campaign progression intact. Preserve developer access, pending Overdrive entitlement, reward rules, FTL transition and Back behavior.
- Focused regression: `godot --headless --path . --script res://tests/playtest_readiness_ii_test.gd` (`verify_first_battle_help`, `verify_starfront_ending`, `verify_milestone`). If editing lesson copy, also run the guided expedition regression. The ending assertion checks the literal “Thanks for testing Arcospace”.
- Follow [docs/playtest.md](docs/playtest.md) for internal access, public cutoff and distribution checks. Use locked source via `godot --path . -- --playtest`; complete Starfront, use FTL, inspect the three stats, Return to Title, then Continue. Check reduced motion and developer continuation to Warzone separately. Do not advance the frozen browser release for a copy edit. Verify layout, scrolling, touch targets, system Back and safe areas on a real phone.

## 3. Developer-only Planetary Assault UI · [PR #252](https://github.com/RPGMaster2000/arcospace/pull/252)

- Start with [docs/planetary_assault_prototype.md](docs/planetary_assault_prototype.md). Launch via Title → Settings → Developer Testing → Planetary assault prototype after unlocking developer access; or use the unsaved developer expedition's Planetary prototype · exit test run. Read [developer_test_menu.gd](scripts/ui/developer_test_menu.gd) (`planetary_assault_requested`), [battle_setup.gd](scripts/battle_setup.gd) (`_open_planetary_assault`), and [expedition.gd](scripts/expedition.gd) (`_developer_planetary_assault`) only if launch behavior is relevant. The scene is [planetary_assault.tscn](scenes/prototypes/planetary_assault.tscn).
- [planetary_assault.gd](scripts/prototypes/planetary_assault.gd) owns the HUD and lifecycle (`_ready`, `_fit_hand`, `_update_overlay_bounds`, `_set_hand_retracted`, `_refresh`, `_select_lane`, `_present_order`). [planetary_tactical_view.gd](scripts/prototypes/planetary_tactical_view.gd) owns the stationary minimap, combat camera and input (`mount_minimap`, `sync`, `focus_lane`, `direct_lane`, `finish_direction`, `lane_at`, `handle_input`, `_update_pair`).
- For world instruments see [planetary_formation_instrument.gd](scripts/prototypes/planetary_formation_instrument.gd) (`configure`, `orient`, `sync`, `reveal_trap`). For feedback/reveal bounds see [planetary_feedback.gd](scripts/prototypes/planetary_feedback.gd) (`set_reveal_area`, `_layout`, `show_order`). [planetary_battlefield.gd](scripts/prototypes/planetary_battlefield.gd) (`lane_at`, `sync_lane`, `engagement_distance`) owns road/checkpoint geometry.
- Treat [planetary_lanes.gd](scripts/prototypes/planetary_lanes.gd) (`lane_views`, `play`, `_settle_lanes`, `autonomous_round`) and [planetary_checkpoints.gd](scripts/prototypes/planetary_checkpoints.gd) (`deploy`) as authoritative. Preserve three checkpoints per road, two-lane win/loss, simultaneous volleys, local effects/traps, shared resources, card resolver, RNG, hand actions and existing presentation timing. Since #254, `finish_turn` retries genuinely empty slots only at outgoing boundaries. `has_local_effects` and `target_lane` separate global orders from local effects while retaining traps. `_settle_lanes` and `_redistribute` own capped reinforcement distribution. [planetary_pool_editor.gd](scripts/prototypes/planetary_pool_editor.gd) owns temporary custom pool selection. Keep the prototype gated and temporary. Do not change public Starfront, Warzone, normal saves or shared camera gestures for local UI polish.
- Normal Planetary Assault uses the persisted environment biome and encounter seed for procedural terrain. Developer entries 0–5 retain the stock maps, 6 retains Copper Canyon, and 7–12 retain the six procedural variants. Use [planetary_valley_preview.gd](scripts/prototypes/planetary_valley_preview.gd) for seeded routes/terrain, [planetary_valley_surface.gd](scripts/prototypes/planetary_valley_surface.gd) for exact grid-conforming roads, [planetary_valley_grounding.gd](scripts/prototypes/planetary_valley_grounding.gd) for footprint contact, [planetary_valley_themes.gd](scripts/prototypes/planetary_valley_themes.gd) for biome materials and [planetary_valley_atmosphere.gd](scripts/prototypes/planetary_valley_atmosphere.gd) for daylight and mobile-specific color. Keep existing indices, expedition outcomes, and model RNG intact. All additions use licensed existing or CC0 assets; weather is presentation-only.
- Planetary Assault uses the regular combat reserve-tile layout, a top-anchored responsive three-lane strip with presentation-only capture-progress fill synchronized to arc-length troop movement, reduced-motion-safe travelling wave and mirrored defender health rails, shared non-diegetic red health rails and blue full/half armor pips above the selected or acting formations, and a matching lower command rail. Valleys cap playable and visual road elevation and grade before terrain sculpting; footprints and the actual road curves remain authoritative. Card actions reuse the regular CardMotion activation, discard scanner and enemy presentation; concealed traps retain their existing private behavior. Checkpoint destruction holds advancing formations for one second before their normal movement; presentation waits preserve completion before the next lane. Manual camera pan bounds follow generated route extents, while directed framing uses the actual engagement midpoint.
- New focused suites: `planetary_valley_preview_test`, `planetary_valley_biomes_test`, `planetary_valley_grounding_test`, `planetary_valley_materials_test`, `planetary_valley_atmosphere_test` and `planetary_valley_render_test`. The latter runs through both hosted renderers; actual device performance is separate.
- Focused regression: `godot --headless --path . --script res://tests/planetary_prototype_test.gd`. For rendered checks run the same script with `--rendering-method gl_compatibility` or `--rendering-method mobile --rendering-driver vulkan` in place of `--headless`. Follow the manual launch above, select each lane, play/discard, observe conquest, hand retraction, instruments and exit. On a real phone test target accuracy, pan, pinch, twist, tilt, input over HUD, minimap and instruments at zoom extremes and performance.

## Verification limits

The focused commands are routes for future edits. They were not executed for this documentation baseline. Green CI and desktop rendered tests establish automated behavior and layout coverage. Physical Android checks are required for touch feel, gesture conflicts, safe areas, practical readability and device performance. Actual phone results for these three routes and subsequent public distribution revision are unknown; verify the installed build against [docs/playtest.md](docs/playtest.md). The prototype's upgraded-pool matches and conquest audio mix remain manual follow-up from #252.

## Instant brief template

Copy this for one small change.

```text
Task / route: [1 card rename | 2 Starfront copy | 3 Planetary Assault UI]
Base commit: [current main SHA]
User-visible change: [exact before → after or screenshot + intended result]
Starting files / symbols: [from CODEMAP; add only proven dependencies]
Preserve: [route invariants, save identities, scope boundaries]
Focused verification: [one relevant test + manual route]
Physical phone check: [needed / actual result / pending]
Deliverable: [small diff, branch/PR, test results and unknowns]
If blocked: [first failure, evidence, and smallest proposed follow-up; see AGENTS.md]
```

## If Instant gets stuck

Use the failure review in [AGENTS.md](AGENTS.md). Report: **first failure → verified evidence → guidance gap (if any) → smallest follow-up**.

- In a card rename, distinguish the current-display expectation exposed by [#251](https://github.com/RPGMaster2000/arcospace/pull/251) from historical save fixtures. Update only deliberately renamed labels; do not regenerate reports or rewrite historical save data just to pass.
- A Godot setup or download error before tests run is not evidence that the patch failed. Name the affected job and report the behavior as unverified. Likewise, a green desktop export does not prove phone touch behavior. Keep the public Starfront slice and Developer Testing cases separate.
- **A passing regression is only as broad as its setup.** [#254](https://github.com/RPGMaster2000/arcospace/pull/254) proved that an already-empty Planetary Assault hand slot can refill at an outgoing turn boundary when a draw is possible. It did not trigger the original failure to refill on the phone or prove that this lifecycle gap caused it. Treat it as a defensive fix. To close the original report, record the affected build, deck and action sequence, then check the same scenario before and after the patch on the affected phone or with a faithful regression.

## Starfront PoI navigation

- `scripts/expedition/poi_navigation.gd` owns the direct-path check, map-plane obstacle clearance and deterministic visibility graph. `defense_state.gd` supplies the static collision radii, enemy paths and swept waypoint boundaries. The same calculated player path drives ship travel and `route_projection.gd`; the shader only reveals and trims that path. Missile saves carry their planned route and remaining distance. Legacy defense and Warzone retain their existing movement rules.
- Focused check: `tests/starfront_poi_navigation_test.gd`. Also run Starfront liberation, assessment, combat handoff, presentation, temporal rift and Warzone regressions. Review the rendered route at landscape resolution and check immediate redirection and Reduced Motion on a phone.

## Starfront planetary liberation

- Start with [docs/starfront_liberation.md](docs/starfront_liberation.md). Tune `resources/starfront_rules.tres` and `scripts/expedition/starfront_rules.gd` for occupation, launch schedules, movement, damage, rewards, and retry time.
- `starfront_invasion.gd` owns the planet ledger, production, attack timers and ship defeat trigger. `defense_state.gd` runs the existing shared swept strategic clock. `system_generator.gd` seeds the new roster. Historical active sectors retain the old behavior until the next generation.
- `expedition_state.gd` owns the assault result transaction and `expedition.gd` mounts the existing Planetary Assault scene. `planetary_environments.gd` sets its cosmetic presets. The expedition save codec preserves the invasion ledger and entry checkpoint.
- Focused verification: `godot --headless --path . --script res://tests/starfront_liberation_test.gd`. The same test exercises scene integration under both desktop renderers. Keep the public FTL cutoff, frozen browser revision, and Warzone progression intact.

## Starfront combat engagement

- Start with [docs/combat_engagement.md](docs/combat_engagement.md). The committed-contact route in `scripts/expedition.gd` delegates to `scripts/presentation/star_system/engagement_flow.gd` and `scripts/ui/engagement_assessment.gd`.
- `defense_state.gd` owns persisted contact intent, response and withdrawal overlap. `expedition_state.gd` owns `preview_battle_setup`, `prepare_battle` and the existing modifier ledger. Keep checkpoint-before-consumption in `expedition_persistence.gd`; keep the existing response rules in `expedition_rules.gd`.
- `board_3d.gd` builds the preview World3D and promotes it at authorization; `contact_look.gd` applies cosmetic orbit/lighting context. `expedition_battle.gd` binds the same board to the existing result route. Keep one rendering viewport active and avoid any preview combat initialization.
- Angle entrance tuning lives in `scripts/presentation/star_system/engagement_choreography.gd`; rear flight, pursuit, camera and timing live in `engagement_rear_pursuit.gd`. `DefenseState.approach_bearing` freezes the contact bearing before presentation; `pursuit_bearing` uses the winning swept hostile leg and closing relative velocity to distinguish player-led rear contact. The board owns temporary root poses and settles to the authored transforms; `ship_3d.gd` restores its ordinary idle afterward.
- Focused regressions: `tests/starfront_player_pursuit_test.gd`, `tests/starfront_angle_entrance_test.gd`, `tests/starfront_assessment_test.gd`, `tests/starfront_combat_handoff_test.gd` (headless, Compatibility, Vulkan Mobile). Retain historical chasedown, guided training, save/resume, Warzone and ordinary board regressions. Real Android verification remains necessary.

## Experimental sound effects
- [scripts/audio/sfx.gd](scripts/audio/sfx.gd) is the shared Sfx gateway for one-shots and engine loops, including voice budget, priorities, event throttling and isolated RNG. The stock [sound_catalog.tres](resources/audio/sound_catalog.tres) is unchanged; [sound_catalog_qvantor.tres](resources/audio/sound_catalog_qvantor.tres) is an opt-in developer-only alternate bank. [settings_menu.gd](scripts/ui/settings_menu.gd) exposes the switch and refreshes access on unlock/lock. Keep user volume, music, existing scene ownership and combat timing independent of the bank.
- [Audit and source mapping](docs/qvantor_audio_preview.md), [inventory](docs/qvantor_audio_audit.csv), and [license notice](third_party/qvantor_sfx/README.md). Add only justified, licensed clips; do not assume technical decoding verifies subjective quality. Focused checks: `tests/qvantor_sfx_test.gd`, `tests/sfx_test.gd`, then real-device toggled A/B listening.


## Starfront diegetic chart typography
- `scripts/presentation/star_system/chart_labels.gd` owns the shared map-plane palette, name/status fonts, outline and exact projected bounds. Keep Rajdhani and Barlow via chart-only FontVariations (slightly tighter tracking, lighter secondary; no italic or horizontal transform); occupied worlds retain silver names and crimson status/ring. The existing font imports use dynamic antialiasing; don't modify global font assets or other HUDs for a chart-only change.
- Focused check: `tests/starfront_chart_labels_test.gd`; review bright/dark backgrounds and close/far labels on Android separately.

- Placement: project planet surface, occupation and selectable ring envelopes and cached model-local bounds for static PoIs. Keep each label flat; cached adjacent slots survive gestures and only reposition after a hidden interval. Clear names no longer multiply in a broad foreign-clearance fade; actual collisions and HUD exclusion still win. Continuous per-subject projected-size limits preserve physical scale without integer glyph-size reflow. No new input targets or camera changes.

- Chart regression also runs in both hosted rendered suites, with seed 31 overview and seeds 23/73 at varied angles and zoom; inspect saved chart PNGs rather than treating bounds checks as visual approval.

- Visibility tiers: extreme-far chart names stay hidden (symbols and off-screen contacts remain); overview prioritizes celestial names, home integrity and occupied status, regional reveals active services and classifications, local reveals minor PoIs and brief status. Selected names override the tier but never overlap the HUD. Full preference reveals minor names at regional; Minimal hides chart text. Keep existing input targets, threat glyphs, selection frames, and off-screen indicators. Ordinary chart PoIs no longer need redundant corner brackets.
