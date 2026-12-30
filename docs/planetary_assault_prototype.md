# Planetary Assault prototype

Launch from **Title → Settings → Developer Testing → Planetary assault prototype** with a ship and its stock, custom or upgraded starting pool selected in the temporary launch editor. From an unsaved developer expedition, use **Planetary prototype · exit test run** to bring the equipped pool and upgrades. The mode returns to the title on exit. Direct editor launch uses `scenes/prototypes/planetary_assault.tscn` with Endeavour.

## Conquer two roads

Each road has a forward position, an intermediate fortification and a final objective. The lit position and its stationary defenders share one Health and Armor pool. Select a lane, play or discard a card, or pass. Each commander has one six-card hand, one shared wallet and one income payment per turn. Cards can earn extra actions. After enemy command, all live fronts exchange fire simultaneously.

A checkpoint falls at zero Health. Its defenders go offline, the installation turns into a wreck, and the allied formation drives to the next engagement position if it survives. A checkpoint that falls during a volley still fires its shot from that volley. The replacement can participate starting with the next exchange. A checkpoint captured during command is already replaced when the round’s volley begins.

The third conquest secures its lane. Losing an allied formation loses its lane, including when both sides take lethal damage in the final volley. The installation still counts as neutralized in that case. Two secured lanes guarantee victory; claim it or continue the remaining active lane for full liberation. Clearing all three on the actual expedition increases quantitative rewards by 30% and grants an extra card upgrade. Losing the third after two secured still wins; two lost lanes lose. Outcome evaluation follows the full simultaneous batch.

## Reinforcements

A secured or lost lane transfers half the surviving victorious force's Health and Armor, rounded down, after lane settlement. Distribute by ascending lane index to other active fronts, giving integer remainders to earlier fronts. Gains are capped by the recipient's Hull capacity and Armor capacity (8 for allied formations); any excess is unused. Cards can still stack allied Armor according to their existing effects. Only the surviving current checkpoint contributes enemy strength. Intermediate conquests, mutual destruction and terminal outcomes produce no redistribution. The second secured lane still reinforces the last active road. The model stores committed reinforcements separately from the volley reports. Once the final advance and reinforcement feedback are presented, the secured allied formation (including its projected readout and contact shadows) withdraws visually, leaving the secured lane status intact.

## Commander support and formation durability

Each allied formation starts with 36 Health, 8 Armor and base firepower 6; the orbiting ship's Hull and Shields never become ground durability. Its equipped deck, reserve/production profile, upgrades and relevant supply modifiers support the assault. Orbital Shield preparation (including purchased Shields and negative PoI Shield modifiers) remains pending until the next space battle instead of being consumed by liberation. Armor played on a formation during ground combat still uses the ordinary ground card resolver.

## Cards and effects

The existing card resolver reads the active checkpoint as Hull and Shields. Repair, armor stripping, piercing, disruption and reactive cards use their usual resolution. A checkpoint caps stored Health and Armor after the action, while the allied formation retains the prototype’s normal card stacking. A destroyed checkpoint loses its effects and hit history. Allied formation effects and history travel with it. For example, an allied Automated Turret continues ticking against the lane’s next target. Enemy scheduled effects belong to the checkpoint that issued them. Shared production, cost and supply effects persist across the map.

Temporary ground pools exclude traps and Shield Exchange at every upgrade level, including both commanders’ signatures if incompatible. The owned space deck is unchanged. Ground card faces use Health and Armor wording. Hand replacement defaults to the first eligible slot. Pure reserve, production and hand orders use the shared commander interface without a lane pulse. Visible enemy card reveals begin their camera cue immediately: predicted Health/Armor changes frame the actual target lane, while other orders pull back to a temporary battlefield overview. A copied resolver snapshot and RNG inform the pre-impact camera only; committed effects remain authoritative. Enemy discards retain concealed faces, and manual camera input or reduced motion suppresses automatic direction. Shared CardMotion controls the activation cue, with a shorter result hold on ordinary actions and the intact checkpoint-destruction advance. Mixed effects still require a physical target. Play Again replaces its spent slot immediately before the extra action; ordinary play and discard refill at the outgoing turn boundary; empty slots from unsuccessful draws are retried at later outgoing boundaries without relaxing card eligibility. The prototype uses formation and checkpoint Health for outcomes and omits the standard space battle’s encounter modifiers, Systems Failure, Overdrive, and campaign skill passives.

## Tuning and presentation

`scripts/prototypes/planetary_checkpoints.gd` holds the nine designations, Health, starting Armor, Armor ceilings and defensive firepower. Starting Health plus Armor totals 47–50 per road versus 44 for the former mobile formation. Forward positions start at 10–11 combined durability, intermediate positions at 16–17, and final objectives at 21–22. Base defensive firepower grows from 3 to 5. Generic fire keeps Health scaling and ±15% variation. Enemy command ranks live fronts by breach risk and allied vulnerability before asking the existing card AI for a play.

The battlefield uses three arc-length-sampled roads and fixed engagement gaps. Drag pans, pinch or wheel zooms, and two-finger twist and vertical drag rotate and tilt. Desktop right-drag rotates and tilts. The full-screen view uses the familiar resource glyphs, family colors and commander names, with three stationary checkpoint buttons beside the commands. Tap a lane button to select and frame that road. Desktop A/D or the side chevrons select the previous/next active lane, wrapping and skipping secured or lost lanes. Modal menus and combat choreography retain input ownership. The planet name uses the existing astronomical naming catalogue and separate cosmetic RNG. Enlarged world instruments show active formations. The shared Settings window pauses the existing command and autonomous sequence.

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

With real-time or Off shadows, the developer-only **LIGHT** button cycles
seeded morning, day (13:30 artistic angle), and dusk without restarting the
battle. Baked shadows lock the light at construction and hide the button. The sun changes direction; distance haze and
localized environmental particles use existing QZForge assets. No volumetric
fog or auxiliary lights. Reduced Motion stops local particles and freezes
mist movement; Battle VFX Off hides the effects. Mobile uses a separate
direct-light/exposure/grade calibration to approximate Compatibility's intended
highlights while retaining shadows. The lighting calibration is local to this
scene. The developer-only mobile
quality budget below also temporarily scopes the directional shadow atlas.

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

## Procedural valley mobile quality

Android selects `resources/planetary_valley_mobile.tres` automatically for
picker indices 7–12. The scene's exported `valley_quality` can also be assigned
in the editor or before mounting a developer scene to test the preset on desktop.
Each parameter is adjustable independently in the resource. The ordinary
Planetary Assault environment picker and expedition mode ignore this resource.

| Setting | Full quality | Mobile preset |
| --- | ---: | ---: |
| SubViewport 3D render scale | 1.00 | 0.90 |
| Directional shadow distance | 110 | 90 |
| Shadow cascade count | 4 | 2 |
| Directional shadow atlas | Platform default (4096 desktop / 2048 mobile) | 2048 |
| Scatter visible instances | 100% | 80% |
| Atmospheric local effects | 100% | 65% |
| Weather update rate | 24 Hz | 16 Hz |
| Mist sheets, atmospheric biomes | 6 | 4 |

The 0.90 scale reduces the nominal 3D pixel area by 19%. The SubViewport's
logical coordinates, 2D HUD, camera, projection and lane picking remain intact.
World-space instruments still render with the 3D scene. The directional atlas
API is renderer-wide; the isolated developer scene changes its size only when
it differs from the platform's authored setting and restores that setting on
exit. The 2048 preset matches Godot's existing Android default. Road surfaces
already track the terrain triangles and do not need to cast their own shadows.
Two cascades retain shadows on formations and grounded scenery. The same light,
color calibration, sky, depth haze and time-of-day recipes remain active.

Terrain originally sampled five color/normal pairs (ten texture operations)
for every fragment, including fully blended-out layers. Mobile skips pairs
whose blend weight is at most 0.008, normalizes the remaining contributions,
and uses gradients calculated outside conditional samples for mip selection.
Ordinary planar ground can need only two texture operations; fully blended
cliffs can still require all ten. This is an analytical shader-operation count; GPU texture transaction
counts were unavailable. The original source maps and triplanar cliff
mapping remain in use. The scatter positions and grounded transforms remain
seeded and unchanged; the visible instance count is limited after generation.
Repeated opaque meshes in each static base fortification are instanced with
their original material and transform, separately per base. Local weather
emission is budgeted and screen-notified, and distant transparent sheets have
bounded visibility. Reduced Motion and Battle VFX Off still take precedence.

### Desktop workload measurements

Baseline revision `94ea5b661a7ab4b2ec108fdf7bb9ab033c632e46` (merged #323).
Godot 4.7.2, Intel Arc 140V, Mobile Vulkan, 960 × 540, seed 44, dusk, yaw −12°,
pitch 40°, zoom 0.85, motion enabled. Original render counters matched the full
quality control on this branch. The optional profile script samples a settled
viewport (12 warm-up frames, 24 timed frames, median GPU time). The timings in
the table compare full quality and the mobile preset using the same updated
renderer implementation. GPU timings are short desktop observations and vary
with clock/driver state; a further original shader run had variable timings.
The draw counts, scale and instance/particle budgets are the reproducible
workload comparison. Godot's reported primitive counts do not multiply all
MultiMesh instances, so they cannot be treated as exact submitted triangles.

| Picker / biome | GPU ms full → preset | Visible draws | Shadow draws | Scatter rendered instances* | Emitting particles |
| --- | ---: | ---: | ---: | ---: | ---: |
| 7 Temperate | 3.90 → 3.49 | 500 → 470 | 433 → 359 | 615 → 492 | 84 → 54 |
| 8 Frozen | 4.80 → 2.15 | 498 → 468 | 433 → 362 | 350 → 279 | 165 → 108 |
| 9 Copper | 4.12 → 2.70 | 499 → 468 | 431 → 353 | 318 → 254 | 135 → 87 |
| 10 Volcanic | 3.67 → 2.79 | 497 → 468 | 431 → 371 | 344 → 275 | 114 → 75 |
| 11 Moon | 3.46 → 2.51 | 489 → 462 | 431 → 362 | 390 → 312 | 0 → 0 |
| 12 Alien | 5.00 → 3.42 | 497 → 467 | 433 → 372 | 555 → 443 | 105 → 69 |

*Scatter count sums visible instance budgets across mesh parts. The number
of unique plants and rocks inside the frustum may be lower.

Isolating costs in the full-quality temperate and volcanic scenes showed the
largest repeatable change with shadows completely disabled for diagnosis
(4.69 → 2.31 ms and 4.19 → 2.45 ms, respectively). Shadows stay enabled in the
preset. Enabling only efficient terrain sampling measured 4.55 and 3.92 ms;
hiding all scatter measured 3.93 and 3.99 ms. Disabling local weather did not
show a reliable improvement on the desktop GPU; clock variation was apparent
on the temperate run. Keep depth haze and four local sheets rather than
removing the atmosphere. These single-run timings are indicative and are not
additive. The mobile preset reduced visible draw calls by 27–31 and shadow
calls by 60–78; the existing scatter batching needed density limits, while
repeated fortified props and redundant road shadows benefited from additional
batching/caster removal. No static geometry is rebuilt per frame.

Repeat with a locally installed Godot executable (use isolated test preferences):

```text
godot --path . --rendering-method mobile --rendering-driver vulkan --script res://tests/planetary_valley_render_profile.gd -- full
godot --path . --rendering-method mobile --rendering-driver vulkan --script res://tests/planetary_valley_render_profile.gd -- mobile
godot --path . --rendering-method mobile --rendering-driver vulkan --script res://tests/planetary_valley_render_profile.gd -- ablation
```

### Verification and device follow-up

- Headless preview 193, biomes 198, grounding 928, materials 80, atmosphere
  375, and planetary prototype 185 checks passed. The new paired atmosphere
  fixture verifies all six presets keep their model, RNG, terrain heights,
  lane geometry, scatter positions and static fortification transforms. It
  also checks density, shadow settings, Reduced Motion and stock-map isolation.
- Native GL Compatibility and Mobile Vulkan render checks each passed 14
  assertions using the mobile budget, including projected lane picking and
  renderer-specific calibration. The desktop seed-44 overview images show
  preserved terrain and lighting, with somewhat less vegetation, softer
  distant shadows and reduced 3D sharpness. Main HUD dimensions are unchanged.
- Headless preview, materials and atmosphere reported ObjectDB shutdown
  warnings. The prototype's deliberately exhausted-pool fixture reported its
  expected no-eligible-card warnings. No assertions failed.

**Defensive performance improvement; reported thermal symptom unverified.**
The reported OnePlus 9 Pro heat buildup and eventual 30 FPS drop have not been
reproduced locally. No physical Android run or thermal test was performed.
On the same phone, compare the pre-change build and mobile preset at the same
seed, renderer, display mode and brightness, beginning from a cool device.
Play at least 15–20 minutes each on Temperate (7, dense foliage), Frozen (8,
heavy weather), and Alien (12, vegetation and effects); test Volcanic (10)
for ash curtains and Moon (11) for shadow/terrain cost without weather. Record
frame-time/FPS trend, thermal state, battery discharge, close and overview
shadows, readability and touch/pinch/tilt. If the device still throttles, tune
one preset parameter at a time using the same scene. Desktop render checks
cannot establish sustained Android performance or touch feel.

## Baked mobile shadow prototype

In the Planetary Assault prototype launch dialog, select a procedural map
(7–12). The **Seed**, **Lighting at launch** (Seeded, Morning, Day · 13:30,
Dusk) and **Shadows** choices appear. Auto uses Baked on mobile and Real-time
on desktop; explicit Real-time, Baked mobile, and Off are also available.
The visual seed is independent of the combat RNG. Preferences are local and
only apply to new disposable valley launches. Midday is deliberately angled
approximately 64 degrees above the horizon, with a post-noon bearing between
the morning and dusk recipes; it is an art setting, not a physical clock.

Baked disables the directional light's real-time shadow maps and skips the
renderer-wide shadow atlas override. At field construction the same terrain
height sampler and actual visible static mesh bounds form a 257×257 height
map. A linear directional horizon sweep casts terrain and approximate static
asset shadows away from the fixed sun. Two separable smoothing passes create a
small R8 mask (~65 KiB); terrain samples the mask once and the exact conformed
road vertices carry the same mask as a baked tint. Static objects themselves
still receive the original sun and ambient lighting; this is approximate
terrain contact/cast shading, not a full lightmap or exact mesh self-shadow.
No extra shadow viewport, screen/depth copy or per-frame rebake. Moving
formations use one shared, soft instanced contact-shadow mesh per formation,
updated only when the existing formation placement/visibility changes.
Reduced Motion and VFX remain independent. Terrain, roads, input/picking,
checkpoints, save and normal expedition behavior are unchanged.

Run the paired renderer smoke test for the same desert seed, camera and dusk
with the original real-time mobile preset and Baked. It captures both and
checks the baked viewport reports zero shadow draw calls. The optional profile
probe adds a matched `baked` mode for the six maps:

```text
godot --path . --rendering-method mobile --rendering-driver vulkan --script res://tests/planetary_valley_render_profile.gd -- baked
```

The independent CPU bake regression covered direction reversal, uphill cast
shadows, footprint bounds, day vs dusk length, deterministic soft masks,
actual terrain material/road color integration and bounded contacts.
On the isolated Godot 4.8 fixture it passed 28 checks, and the actual atmosphere
setup with synthetic terrain and static caster passed 41 checks across light
choice and lock behavior. The full project and pinned renderer smoke tests
remain required; the fixture bake took about 107 ms on a desktop cloud CPU
and does not establish phone loading time. On the OnePlus compare the same
seed, daylight and mobile quality profile with Real-time, Baked and Off after
sustained play. In particular, inspect the approximate tree/building shadow
shapes, the road overlay, moving unit contacts, FPS and thermal state.

## First normal assault tutorial

The first standard expedition assault presents a short optional walkthrough of
the two-lane objective, lane health/armor and capture progress, the first legal
local card, and Pass Turn. It uses the actual generated battlefield and hand,
never grants free actions or changes combat state, and falls back to available
shared orders or Pass Turn when no local card is affordable. Ordinary orders
end the player's action automatically; Pass Turn is explained when control
returns. Completing or skipping the lesson remembers it in the local tutorial
profile. The existing global Skip Tutorial setting is respected; the developer
Reset Tutorials action can replay the lesson on a normal expedition, while
temporary Developer Testing assaults do not display it.
