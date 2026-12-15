# Stage 12E · Camera choreography

Start at merged main `5cc92be7` (PR #231). [Stage 11.5 certification](../stage_11_5/11_5e_certification.md) established the comparison method. [12C](12c_card_choreography.md) supplies ordered beats and [12D](12d_weapon_and_ship_choreography.md) supplies mounted delivery and tracked contact.

## Watching the change

CAM 5 already fills the horizontal frame in the Titania test. A simple push toward the impact would lose the firing mount. The directed shot keeps the lens constant, changes the angle across the line of fire and gives the defender more prominence. Compare the [12D impact](evidence/camera/before-rail.webp) with the [12E reaction](evidence/camera/rail-reaction.webp). Both show the same loss of 9 Shields and 15 Hull.

| Siege Driver, Full · desktop Mobile Vulkan | | |
|---|---|---|
| [Establishing](evidence/camera/rail-establishing.webp) | [Preparation](evidence/camera/rail-anticipation.webp) | [Launch](evidence/camera/rail-launch.webp) |
| ![Rest](evidence/camera/rail-establishing.webp) | ![Charge](evidence/camera/rail-anticipation.webp) | ![Launch](evidence/camera/rail-launch.webp) |
| [Delivery](evidence/camera/rail-travel.webp) | [Contact](evidence/camera/rail-contact.webp) | [Reaction](evidence/camera/rail-reaction.webp) |
| ![Travel](evidence/camera/rail-travel.webp) | ![Shield](evidence/camera/rail-contact.webp) | ![Hull](evidence/camera/rail-reaction.webp) |

[Recovery](evidence/camera/rail-recovery.webp) and [settled gameplay](evidence/camera/rail-settled.webp) restore the original angle. This sequence isolates the ordered delivery in the Bench. In normal play an eligible heavy attack retains the [existing scripted camera](evidence/camera/scripted.webp), including its intentional single-subject turn.

On the first directed pass the enemy card covered the firing ship. The revised approach uses the displayed card edge to open space at the muzzle during payment and charge. Compare [12D missiles](evidence/camera/before-missile.webp) with [12E missiles](evidence/camera/missile.webp). The card can still cover the aft portion of the ship. Keeping the mount, incoming trajectory, target and damage readouts visible takes precedence over shrinking both models to clear the entire card.

Other production views include [sustained beam](evidence/camera/beam.webp), [Compact enemy volley](evidence/camera/compact.webp), [ultrawide Power Siphon](evidence/camera/wide.webp) and [retaliation](evidence/camera/salvo.webp). The latter three ran on GL Compatibility. Compact here describes the HUD quality, with desktop output at 1280 × 720. Ultrawide uses 1680 × 720.

## Ownership and timing

- **Gameplay** owns the establishing pose. Board keeps the manually chosen CAM preset, lens, lighting controls and HUD. Its existing drift freezes while the command holds the view.
- **Ordered exchange** borrows a single `CommandCamera` from `BattleCinematicDirector`. It snapshots the visible pose, lens and backdrop. `CommandPresentationDirector` supplies the resolved attack, source, recipient, style, pace and ordered consequences. Utility without an attack leaves the establishing view alone.
- **Delivery** samples the existing charge and discharge tween, using the same origin and endpoint as `WeaponAttachments`. The physical shot finishes before the director marks contact and calls the existing commitment callback. Shield and deferred Hull events retain their own readout timing. A second packet or trap return starts from the previous angle. The last consequence holds briefly and shares the return with the existing recovery interval. There is no independent camera timer or extra gameplay wait.
- **Scripted shots** keep priority. The normal heavy threshold, terminal combat, EMP and departure routes retain their own staging. Starting a script cancels the borrowed pose before collecting its rest transform. Confirmed traps can pass directly to destruction. Disabling the command camera restores the earlier Cinematic trap accent where applicable.
- **Interruption** restores the original transform on completion, preview cancellation, resize or teardown. Pausing the command pauses the shot. Finish uses the existing accelerated clock. A cancelled board breaks out of a paused tween without committing a pending attack. The camera has no resolver, damage calculation or gameplay random stream.

## Composition and shot selection

| Recipe | Intent |
|---|---|
| Hold | Establishing view, utility, absent bounds or unsuitable near-axial angle |
| Exchange | Restrained motion for a light packet. Guarded hits receive a smaller move |
| Broadside | Weight preparation and defender reaction for heavy shots, major Hull hits or collapse |
| Beam line | Lower pitch keeps the sustained origin-to-contact line legible |
| Guided arc | Higher angle to separate lanes and reveal depth |
| Counter | Follow the actual reacting side, including reflected and terminal exchanges |

The camera reads the resolved beats up to the next attack. Absorption attenuates the arc, collapse increases its importance, and overflow holds the view through the Hull beat. Recent repeated recipes alternate between two amplitudes without using RNG. Rapid holds routine attacks and gives major events a small accent. Standard and Cinematic use successively larger angles on their existing playback clocks. Minimal Motion disables command displacement and the heavy camera turn. Skip Cinematics also leaves these shots with gameplay.

The rig caches world corners from the existing Hull measurements and active Shield boxes at acquisition. Each projected envelope retains its original edge allowance within the HUD flight region. At each sample a bounded pass over those corners and the tracked endpoints solves the additional distance needed along the optical axis. The midpoint, combat axis and camera side come from the current ships and chosen view. Yaw around world up and pitch around the lens right vector preserve the horizon. No mesh analysis, scene search, secondary viewport or per-frame projection arrays are required. Future formation framing can add envelope entries and choose a different acting pair.

## Coverage inventory

The [card inventory](evidence/catalogue.csv) identifies the eight matched fixtures in its Stage 12D column. Camera coverage depends on resolved events, ship poses and the active owner.

| Fixture | What was exercised |
|---|---|
| rail-light, rail-heavy | Routine Shield absorption and Titania collapse with overflow |
| plasma, blocked | Direct Hull and the same weapon against a prevention budget |
| cutting-beam, missile | Ganymede sustained beam and enemy guided delivery |
| pulse-overflow, siphon | Callisto receiving a second volley and a conditional resource follow-through |
| salvo, reflect | Trap return and reflected origin |
| terminal, simultaneous | Trap handoff to destruction, enemy win and draw |
| adaptive, reactor | Utility-only hold |
| rail-heavy with scripted staging | Existing heavy camera owns both comparisons |
| command_camera_test | Live consecutive sides, manual CAM, different dimensions, two aspect ratios, interruption, repeated shots, speed, pause, finish and Minimal Motion |

In Combat Bench → Choreography keep Stage 12 and weapon delivery enabled. Turn off **Use scripted heavy camera** to isolate all eight deliveries. Toggle **Command camera choreography** and repeat the stored command. The live label identifies the current owner, recipe, phase and subject. Re-enable scripted staging to exercise normal priority. Use the existing trap tab for responses.

## Reproduction

Run the following from the project root using an imported checkout and an isolated Godot user directory. Use distinct output directories per run. Change the rendering method to `mobile --rendering-driver vulkan` for the second backend.

```sh
godot --audio-driver Dummy --rendering-method gl_compatibility --script res://tools/capture_command_presentation.gd -- .godot/timing --camera
godot --audio-driver Dummy --rendering-method gl_compatibility --script res://tools/capture_command_presentation.gd -- .godot/frames --camera --evidence --cinematic --family rail-heavy,cutting-beam,missile
```

Additional camera runs use `--compact --family pulse-overflow,plasma`, `--wide --family siphon,blocked`, `--scripted --family rail-heavy`, `--traps --cinematic --family salvo,reflect,terminal,simultaneous` and `--ordinary --family adaptive,reactor`. Evidence readbacks perturb timing. Only runs without `--evidence` supply performance numbers.

## Measurements and verification

The [16 matched pairs](evidence/camera/matched-timings.csv) ran in the production Bench at Standard 1×, seed 4702, CAM 5, Full 1280 × 720, with drift and VSync off. Windows, Godot 4.7.2, Intel Core Ultra 7 258V and Arc 140V. Each pair ran 12D first, followed by 12E. Each compares the same fixture with the heavy script isolated. Command duration includes settlement. Frame intervals come from the application and CPU/GPU medians from the battle viewport.

| Median paired change, 12E minus 12D | Duration | Frame p95 | Viewport GPU |
|---|---:|---:|---:|
| GL Compatibility | +5.45 ms | -0.014 ms | +0.031 ms |
| Mobile Vulkan | +5.21 ms | +0.027 ms | -0.022 ms |

Peak tracked effects were identical in every pair. One Vulkan sample added one peak draw. The largest p95 increase was 0.112 ms. First-run overhead and scheduling can dominate individual differences, especially the 149 ms shorter GL beam run. Single pairs are descriptive. Physical Android thermals, frame pacing and small-screen legibility remain unverified.

All 16 pairs matched final ships, hands, modifier and hand RNG states, actor, round, winner, resolved events and turn records. Separate evidence runs matched all 14 pairs across the six additional capture configurations above, including the heavy fallback, enemy victory and draw.

Before implementation the weapon, command and cinematic suites passed on merged main. All 269 local headless fixtures passed, including 146 camera checks. Each native backend passed eight suites with 147 camera checks. The other seven cover battle cinematics, weapons, traps, Starfront presentation and convoy, homeworld HUD and Command Center. Some existing headless fixtures still logged shutdown warnings. The camera fixture finished cleanly. One standalone GL scripted replay reported two ObjectDB instances at shutdown after both commands passed. A verbose rerun passed without reproducing that warning. The existing rendered shard timeout and gameplay assertions are unchanged.

## Stage 12F handoff

Keep the command clock and the actual weapon launch, contact, Shield and Hull beats as synchronization sources. The camera phase is diagnostic and may be absent, interrupted or static. Audio must remain correct with a stationary view, during a scripted takeover and on accelerated playback. Reuse the paired scenarios and compare onset against actual delivery and consequence events. Catalogue-wide certification remains with 12G.
