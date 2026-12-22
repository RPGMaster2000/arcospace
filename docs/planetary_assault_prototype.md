# Planetary Assault prototype

Launch from **Title → Settings → Developer Testing → Planetary assault prototype** with a ship and its stock, custom or upgraded starting pool selected in the temporary launch editor. From an unsaved developer expedition, use **Planetary prototype · exit test run** to bring the equipped pool and upgrades. The mode returns to the title on exit. Direct editor launch uses `scenes/prototypes/planetary_assault.tscn` with Endeavour.

## Conquer two roads

Each road has a forward position, an intermediate fortification and a final objective. The lit position and its stationary defenders share one Health and Armor pool. Select a lane, play or discard a card, or pass. Each commander has one six-card hand, one shared wallet and one income payment per turn. Cards can earn extra actions. After enemy command, all live fronts exchange fire simultaneously.

A checkpoint falls at zero Health. Its defenders go offline, the installation turns into a wreck, and the allied formation drives to the next engagement position if it survives. A checkpoint that falls during a volley still fires its shot from that volley. The replacement can participate starting with the next exchange. A checkpoint captured during command is already replaced when the round’s volley begins.

The third conquest secures its lane. Losing an allied formation loses its lane, including when both sides take lethal damage in the final volley. The installation still counts as neutralized in that case. Two secured lanes win and two lost lanes lose. Outcome evaluation follows the full simultaneous batch, checking victory before defeat as before.

## Reinforcements

A secured or lost lane transfers half the surviving victorious force's Health and Armor, rounded down, after lane settlement. Distribute by ascending lane index to other active fronts, giving integer remainders to earlier fronts. Gains are capped by the recipient's Hull capacity and Armor capacity (8 for allied formations); any excess is unused. Cards can still stack allied Armor according to their existing effects. Only the surviving current checkpoint contributes enemy strength. Intermediate conquests, mutual destruction and terminal outcomes produce no redistribution. The model stores committed reinforcements separately from the volley reports.

## Cards and effects

The existing card resolver reads the active checkpoint as Hull and Shields. Repair, armor stripping, piercing, disruption and reactive cards use their usual resolution. A checkpoint caps stored Health and Armor after the action, while the allied formation retains the prototype’s normal card stacking. A destroyed checkpoint loses its effects and hit history. Allied formation effects and history travel with it. For example, an allied Automated Turret continues ticking against the lane’s next target. Enemy scheduled effects belong to the checkpoint that issued them. Shared production, cost and supply effects persist across the map.

Traps occupy one hand slot per side and are bound to their lane. They survive a change of checkpoint unless consumed or disarmed, and are cleared when the lane closes. Generic volleys and scheduled damage keep the prototype’s existing trap restrictions. Stock card faces retain space terminology. Hand replacement defaults to the first eligible slot. Pure reserve, production and hand orders use the shared commander interface without a lane pulse. Mixed effects still require a physical target. Global orders can react with the existing opposing lane-bound trap through the resolver. Played and discarded cards refill at the outgoing turn boundary; empty slots from unsuccessful draws are retried at later outgoing boundaries without relaxing card eligibility. The prototype uses formation and checkpoint Health for outcomes and omits the standard space battle’s encounter modifiers, Systems Failure, Overdrive, and campaign skill passives.

## Tuning and presentation

`scripts/prototypes/planetary_checkpoints.gd` holds the nine designations, Health, starting Armor, Armor ceilings and defensive firepower. Starting Health plus Armor totals 47–50 per road versus 44 for the former mobile formation. Forward positions start at 10–11 combined durability, intermediate positions at 16–17, and final objectives at 21–22. Base defensive firepower grows from 3 to 5. Generic fire keeps Health scaling and ±15% variation. Enemy command ranks live fronts by breach risk and allied vulnerability before asking the existing card AI for a play.

The battlefield uses three arc-length-sampled roads and fixed engagement gaps. Drag pans, pinch or wheel zooms, and two-finger twist and vertical drag rotate and tilt. Desktop right-drag rotates and tilts. The full-screen view uses the familiar resource glyphs, family colors and commander names, with three stationary checkpoint buttons beside the commands. Tap a lane button to select and frame that road. The planet name uses the existing astronomical naming catalogue and separate cosmetic RNG. Physical traps and enlarged world instruments remain in the field. The shared Settings window pauses the existing command and autonomous sequence.

The hand retracts during ground combat. Camera direction pans and zooms toward each live engagement, with a two-second ordinary stagger and one additional second on confirmed destruction. Manual gestures override automatic direction until the next round. Minimal Motion and Skip Cinematics omit automatic direction. Recovery restores the prior view if manual control was not used. All damage commits before presentation. The icy field uses directional light, cool shadows, frosted road edges and staged stationary gunmetal emplacements.

Native GL Compatibility examples: [overview](planetary_assault_refinement/overview.webp), [focused lane](planetary_assault_refinement/focused.webp), [960 x 540](planetary_assault_refinement/compact.webp). These are desktop captures. Physical phone legibility, gesture feel, safe areas and thermal performance need on-device review.

Run the focused suite with `godot --headless --path . --script res://tests/planetary_prototype_test.gd`. The recurring headless suite discovers it automatically.

## Refinement verification

The merged #254 baseline passed 122 checks. The expanded fixture passed 152 checks each headless, desktop GL Compatibility and desktop Mobile Vulkan. The deliberately exhausted pool emits normal no-eligible-card warnings and later refills when the pool becomes eligible. Visible hand identity and visibility also matched the model after the presented round. The original reported physical-device symptom was not reproduced on a phone.

Twelve related headless suites passed. Four related GL suites passed. The corresponding four Mobile Vulkan suites passed including an isolated Developer Testing retry. Its first two attempts failed at the existing mouse-click assertion opening Developer Testing from Settings; unchanged baseline and subsequent diagnostic and original runs passed. The precise timing cause is unconfirmed. Two of the related headless suites reported shutdown warnings. No assertions were relaxed.

Next local playtest should review upgraded deck matches, the reinforcement cue during simultaneous exchanges, diegetic instruments at phone zoom extremes and manual gesture override.


## Procedural battlefield visual trial

The developer launch editor now includes **Temperate Valley, Frozen Uplands,
Copper Desert, Volcanic Wastes, Barren Moon and Alien Badlands**. The first six
stock presets and Copper Canyon trial are unchanged; normal Starfront
Planetary Assault still uses the original presets. The trials share seeded
terrain, three visually independent routes and planted, fortified bases. The
visual approach extends beyond the play boundaries. A seed may place two
entrances into one campus without changing their independent gameplay lanes.

A LiteTerrain height sampler supplies the terrain. The MIT Road Generator
provides the road geometry and UVs, then the surface is triangulated against
the heightfield so roads cannot float above it or clip through it. Proton
Scatter supplies deterministic decor candidates; real imported CC0 Quaternius
meshes are placed using their contact vertices. Foundations are graded and
grounded using their oriented rectangular footprints. Material maps from Poly
Haven and ambientCG retain their source attribution (see the asset READMEs).
No scenery, atmosphere or terrain calculation consumes the combat RNG.
The two shipped ProtonScatter editor presets reference the included CC0 plant
and pebble rather than the omitted upstream demo scenes. Export presets also
carry their vendor licenses and asset attribution. Validate the Web pack
export log for missing resources, even when the packed lens test passes.

The developer-only **LIGHT** button cycles seeded morning, midday and dusk
without restarting the battle. The sun changes direction; distance haze and
localized environmental particles use existing QZForge assets. No volumetric
fog or auxiliary lights. Reduced Motion stops local particles and freezes
mist movement; Battle VFX Off hides the effects. Mobile uses a separate
direct-light/exposure/grade calibration to approximate Compatibility's intended
highlights while retaining shadows. It does not modify global game render
settings.

Headless coverage includes the five `planetary_valley_*_test.gd` geometry,
biome, grounding, material and atmosphere suites; the actual one-scene render
smoke test runs both Godot renderers in CI. Before labeling the trial ready for
mobile play, test frame rate, input and color on a physical Android device.

Mobile calibration was evaluated using the same desert seed (44), dusk and
camera in actual software-rendered captures. In the terrain region excluding
the HUD, median 8-bit luminance was 119 in Compatibility, 101 in the original
Mobile image, and 119 after calibration. The 90th percentile moved from 125
to 146 (Compatibility 155); the 10th percentile remained approximately 61.
This is comparative desktop-renderer evidence, not phone performance or proof
of identical color on every theme. The calibration is scoped to the new
procedural valley scene.
