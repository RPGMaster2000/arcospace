# Cinematic opening and expedition launch

## Title and drydock navigation

The title presents Continue, New Game, Settings, Database and Exit Game in that
order. Continue is orange when available and restores the saved ship directly,
without entering drydock. New Game browses ships without modifying the save.
Drydock has an upper-left return arrow and a separate panel beside the compact
ship telemetry: Select Ship (primary) above Starting Deck. Only Select Ship
can commit a new expedition, and replacing an existing checkpoint still requires
confirmation. Returning to the title restores the ringed-planet scene and the
same opening music without restarting playback.

## Orbital drydock

Ship selection now takes place outside a hexagonal orbital station. Each of the
six ship profiles has an open berth facing outward, with a deck, retracting
clamps, guide lamps and a small service drone flying to the side of the launch
lane. The planet is centered below the station. The title still uses its existing
orbit, and the saved expedition and covered launch handoff are unchanged.

Ship selection wraps from berth six to one in either direction. The camera
follows the shortest level arc and speeds up on rapid retargets. It settles on
the fitted long-lens view ten degrees to the left of the authored berth offset,
with no idle camera drift. During departure the camera stays at that exact
position and lens, panning/tilting only to keep the departing hull framed.
Reduced Motion and Skip Cinematics retain the immediate selection and skip paths. The drydock reuses the repository's
Kenney fittings, Quaternius pipes and plates, and AmbientCG-textured structural
materials. The world still uses one viewport and no new textures or shadow maps. The
radial drydock departure now hands off directly to the existing live map reveal
under cover, without a separate shot above the planet.

For checks, run the cinematic fleet, launch, touch and visual tests. The fleet
fixture sweeps all six imported hulls against the actual drydock geometry, and
the visual suite captures the wide station, six ship framings and departure.
Android framing and frame pacing still need a handset check.

## Archived indoor-hangar reference

The footage and screenshots below show the previous indoor build.

[Watch the continuous opening with in-game audio](./media/expedition-opening.mp4). Godot 4.7.2 rendered the footage at 1280 × 720 and 30 frames per second on desktop Mobile Vulkan. The downloadable 960 × 540 MP4 contains the same continuous frames and the Godot stereo mix.

| Stage | Mobile Vulkan at 1280 × 720 | GL Compatibility at 686 × 384 |
|---|---|---|
| Title | [Orbital title](./media/vulkan-01-title.webp) | [Compact title](./media/gl-01-title.webp) |
| Hangar | [Endeavour at its platform](./media/vulkan-02-hangar.webp) | [Compact ship telemetry](./media/gl-02-hangar.webp) |
| Launch | [Door opening and engine power](./media/vulkan-04-launch-doors.webp) | [Compact launch](./media/gl-04-launch-doors.webp) |
| Atmospheric ascent | [Above the limb](./media/vulkan-06-ascent.webp) | [Compact ascent](./media/gl-06-ascent.webp) |
| First star system | [Live strategic overview](./media/vulkan-08-strategic-map.webp) | [Compact strategic overview](./media/gl-08-strategic-map.webp) |

## Archived direction and pacing

The title is composed around a left-aligned Exo 2 wordmark, a warm star and the planet's cool atmospheric limb. The camera moves independently of the patrol craft. In the hangar, the ships stay on their platforms while the camera moves from bay to bay. Warm service lighting, cool overhead fill, and the deck markings make the landing surface read behind the telemetry. The operational door lights change with the launch cue. During the ascent, a nearby cloud layer clears around the same ship model before the live map appears.

The garage bay lighting and equipment-first framing were informed by the official *Armored Core VI* guide. *Rogue Leader* uses a physical hangar to connect craft choice to departure. Arcospace uses its existing fleet, typography, music, and engine samples with geometry and shaders authored here. [Bandai Namco garage screenshots](https://www.bandainamcoent.com/news/armored-core-6-fires-of-rubicon-beginners-guide) · [Rogue Leader craft-selection manual](https://www.gamingalexandria.com/gc/Star%20Wars%20Rogue%20Leader%20Rogue%20Squadron%20II/Star%20Wars%20Rogue%20Leader%20Rogue%20Squadron%20II%20-%20Cleartype.pdf#page=11)

The fixture spends about five seconds showing the title and browsing the hangar, then runs the default launch and chart arrival in about eleven seconds. The recording holds on the playable overview at the end. Frame analysis found the intentional opening fade and the brief cover between the title and hangar. The moving launch and map handoff contain no detected still interval of 350 ms or longer in this fixed-frame capture. Cold-start hitching and throughput need separate real-time measurement.

## Scene ownership and accessibility

- `battle_setup.gd` validates the selected ship and commits the expedition through the existing save path before starting the presentation. It prepares the packed expedition scene during the covered title-to-hangar handoff. Continue uses the existing saved ship and battle marker through a brief dark dissolve. A scene-owned transition cover restores the prior pause state on either reveal or exit.
- `main_menu_3d.gd` directs the title and drydock departure in a single menu viewport. The archived hangar module owned shared structural meshes, the moving crane, one shadowing service light and the selected bay's doors. The orbit module owns the procedural planet, cloud layer and patrol ships. The `CinematicTransition` helpers provide camera interpolation, cover animation and destination handoff with pause cleanup.
- The launch lock starts after the save succeeds. Skip Launch and Escape go directly to the same committed run. Skip Cinematics and reduced-motion preferences use the shorter route. The live expedition owns the pullback, HUD, marker and orbit fades. Its existing introduction phase holds strategic input until the camera settles.
- The persistent audio service crossfades title, hangar and map music. The launch reuses the event catalog, a scene-owned engine loop and the existing Music and SFX buses.
- Vulkan uses Godot's dedicated sky background. GL draws the same procedural field on a depth-tested backdrop without allocating sky reflection maps. The hangar uses procedural shader materials and shared geometry. Android uses a smaller mote count and smooth fill without a dynamic shadow map. The two desktop backends were checked using the shipping viewport stretch. Physical Android performance and touch targets still need device validation. [Godot sky shader reference](https://docs.godotengine.org/en/stable/tutorials/shaders/shader_reference/sky_shader.html)

## Reproduce the recording

Use a disposable Godot user profile and an imported project. The fixture starts the Endeavour through the real menu and lands in the first system with the normal fresh-profile seed and tutorial rules. The recorded controls are scripted keyboard and mouse events on Windows. The separate touch suite uses simulated touches.

```sh
godot --path . --rendering-method mobile --rendering-driver vulkan --resolution 1280x720 --audio-driver Dummy --fixed-fps 30 --write-movie .godot/expedition-opening.avi --script res://tools/capture_expedition_opening.gd
```

The same fixture can run without Movie Maker on GL Compatibility. Append `-- --compact` for the 686 × 384 landscape capture. Stills are written under `.godot/testlogs/opening-*`.
