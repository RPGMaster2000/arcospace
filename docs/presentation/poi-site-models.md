# Starfront site landmarks and dossier miniatures

The chart and dossier serve different visual roles. Revised map landmarks use
small, bounded and stationary silhouettes for ordinary site types (no collision, action, route or
generation changes), while the local dossier renders distinctive detailed
site models in its existing private viewport. Atlas geometry and repeated
fittings use the industrial assembly's material/mesh batches.

- Fuel depot: tank bank; atmospheric harvester: tank bank and underslung
  intake stack; sensor relay: high dish and solar receivers.
- Ancient navigation array: relic pylons and energized gate; research
  station: lab spine and solar wings; mining operation: actual irregular ore
  geometry and minehead; ruined ship and pirate debris: existing naval hulls
  and wreck fragments.
- Quarantined colony: compact isolated habitation; Raider Cache: enclosed
  depot; occupied planet: separate defended landing installation with
  decorative rover, never a fictional scan or a generated battlefield claim. Liberated planets reveal their underlying service rather than reopening the occupied-world dossier.
- Distress signal: rescue capsule and transmission mast. The authored
  trading outpost and derelict arrival scenes retain their separate
  established visit lifecycles.
- Radiation nebula: detailed cloud texture with an irregular luminance
  edge and violet/amber radiation tint; unstable wormhole and spatial
  anomaly: contrasting dark-core annular profiles. One local billboard
  per phenomenon; no added lights, particle emitter, or screen readback.

The pass reuses existing repository art and adds five verified CC0 Kenney fittings: the documented [Kenney fittings](../../third_party/kenney_station_details/README.md),
[Quaternius rocks](../../third_party/quaternius_valley/README.md),
[Quaternius rover](../../third_party/quaternius_rovers/README.md), [Viktor station hull](../../third_party/viktor_stations/README.md) (CC BY 4.0), game-authored
[naval hulls](../../assets/spacecraft/stage11/README.md), the existing
[Starfront cloud](../../assets/background/starfront_clouds/README.md), and
QZForge noise already in the repository. The five new Kenney meshes use the already-documented CC0 license.

Hero view uses a closer orthographic framing with cool key and warm rim
lighting. The miniature redraws at most 10 Hz (8 Hz Mobile or 4 Hz in the
30 FPS profile); hidden/closed views stop rendering, Reduced Motion and
Skip Cinematics use still views. Traffic, beacon flashes and cloud/portal
flow use a separate visible-only presentation clock. The compact map versions omit the dossier traffic and flashing fittings. World lighting cannot mutate shared hero materials. Gas giants and planetary sites retain their astronomical chart bodies.

Focused tests: `poi_miniature_test.gd`, `planet_presentation_test.gd`,
`world_presentation_test.gd`, `defense_poi_presentation_test.gd`. For
actual visual review use `tools/capture_poi_dossier.gd -- --poi=radiation_nebula`
(or another real encounter ID) in both Mobile and Compatibility renderers.
Software capture does not establish physical Android performance.


## Optional model replacement

`scripts/presentation/star_system/poi_catalog.gd` centralizes dossier camera size and optional replacements. Each entry can provide `map_scene` and `dossier_scene` as `res://` paths to separate PackedScenes. For each, the corresponding `_offset`, `_rotation` (degrees) and `_scale` values transform its root beneath a disposable wrapper. The scene root must be a Node3D. Optional `map_accent` and `dossier_accent` colors multiply duplicated StandardMaterial3D albedo values. Shader materials remain authored by the model. A missing path or non-PackedScene uses the existing public factory. The procedural art remains the source of all default models. Trading Outpost and derelict visit vignettes retain their own lifecycle, lighting, fixed docking guides and surrounding decorations. Their underlying station or wreck can be replaced with the same dossier entry. Normalize replacements to the staging coordinates. For these two perspective vignettes, optional `dossier_camera`, `dossier_target`, `dossier_fov`, `dossier_marker` and (for the wreck) `dossier_roll` entry values align the camera and guide. Existing surrounding fittings use their original coordinates.

For a private build, place licensed scenes and their dependencies in the ignored `private/poi/` directory. Add `private/poi/catalog.cfg` with per-kind overrides, then explicitly include the config, scenes and dependencies in the private export. The catalogue loads that file once at launch and falls back to public entries when it is absent. Do not force-add paid assets. Verify both renderers, motion settings, tap targets, shadows and cleanup. Avoid shared material mutation and keep lights and decorative movement inside the scene wrapper. A replacement root may implement `poi_pose(seconds)` for dossier animation. The existing bounded visible-only clock calls this hook and resets it to zero for Reduced Motion. Autonomous processing on the replacement root is disabled, including on the map. These catalogue keys do not alter gameplay or saves. The future Playswap planet/asteroid pack may replace celestial surfaces and rocks, and its starships may inform wrecks or traffic, subject to the purchased license. Neither pack is present or required here.

Example `private/poi/catalog.cfg` for a locally supplied fuel depot. This example does not add a licensed asset to the repository.

```ini
[fuel_depot]
frame=2.45
map_scene="res://private/poi/fuel_map.tscn"
map_offset=Vector3(0, -0.2, 0)
map_rotation=Vector3(0, 90, 0)
map_scale=Vector3(0.1, 0.1, 0.1)
dossier_scene="res://private/poi/fuel_detail.tscn"
dossier_offset=Vector3(0, -0.3, 0)
dossier_scale=Vector3(0.2, 0.2, 0.2)
dossier_accent=Color(0.8, 0.9, 1, 1)
```

The existing [ambientCG metal plating](../../third_party/ambientcg/metalplates017a/README.md) (CC0) textures the minehead and planetary structures. The CC0 Kenney panels and pipe fittings are used as small additions to the relay, research and mine. The research dossier also reuses the CC BY 4.0 Viktor station hull, with its documented attribution and license. No licensed Playswap or other restricted external assets were added. `tools/capture_poi_catalog.gd` captures map and dossier fixtures at 1280, 1440 and 1680 by 720 pixels on the selected renderer. It rotates through seeds 1, 38 and 1042, and includes separate staged occupied and liberated states. Those fixtures do not replace device performance and interaction checks.

## Playswap replacement pass (owner's licensed build)

The optional installer `tools/install_playswap_poi.py` assembles meshes from the
purchased **Space Pack - Planets, Asteroids & Stations**. It does not download
anything or include any licensed meshes, textures, credentials or URLs in Git.
Run this from your project checkout with the extracted pack (Blender 4.3+):

```sh
blender --background --python-exit-code 1 --python tools/install_playswap_poi.py -- "/path/to/extracted/space-pack"
```

The generated overlay lives entirely in ignored `private/poi/playswap/`.
It has its own catalogue; hand-edited `private/poi/catalog.cfg` overrides
individual generated keys. Use `--replace` only to regenerate that overlay,
or move the generated directory outside the project to revert to public art.
Do not place the vendor archives or original models in a tracked folder.
The installer needs the original `models/`, `textures/` and `LICENSE.txt`
layout. Run a Godot editor import after generation. The export presets include
both optional catalogue files; public CI never installs or needs the pack.
A local packaged build includes the private visual replacements after import.

The first pass covers twelve existing site dossiers, eleven corresponding chart
landmarks: Trading Outpost, research station, fuel depot, sensor relay, mining
operation, ancient navigation array, quarantined colony, Raider Cache, distress
signal, pirate debris, derelict starship, and the Atmospheric Harvester dossier
only (the actual gas giant and its atmosphere remain unchanged). The geometries
are separate from all navigation, occupation, rewards, and encounter IDs.
Existing phenomena and enemy/player ship hulls are deliberately unchanged.
Trading Outpost and derelict still use the authored entrance, marker, guide
lights and traffic/debris timing; complete replacement hulls no longer receive
intersecting placeholder fittings.

Map meshes are joined and decimated to no more than 3,000 triangles, use 512px
shared color/emission/AO textures, and no normal or metallic/roughness maps or
shadow casters. Dossiers retain the textured geometry up to 18,000 triangles
and the existing bounded update clock. These are geometry budgets, not a claim
of device FPS. Use `godot --headless --path . --script tools/check_private_playswap_poi.gd`
to verify that all supplied models load through the real catalogue and
miniature paths, the gas giant remains astronomical, and the map and dossier
budgets hold. Use the actual dossier capture tool for visual approval; local
phone frame pacing, composition and navigation remain manual checks.

## Optional licensed planet surfaces

The first planet pass includes twenty-nine approved exterior texture sets from
the Playswap Space Pack. Existing sphere/oblate shapes, atmosphere, rings,
astronomical classifications, encounter ownership, planet sizes and positions
remain authoritative. Hollow and shattered geometric planets are deferred
because their special geometry would change the established silhouette. Machine is excluded entirely to avoid resemblance to a familiar franchise design.
Homeworld picks a seeded habitable surface. Alien biome worlds use the alien
subset; ordinary worlds select within their real type. A deterministic
presentation-only assignment prefers unused compatible skins in each system.
A frozen contact stores the exact selected skin, not a local file path;
old snapshots without that key and missing private texture files retain the
existing public surface. No gameplay RNG is consumed.

Install from your purchased, extracted source folder with Python and Pillow:
```sh
python tools/install_playswap_planets.py "/path/to/extracted/space-pack"
```
The installer creates only `private/planets/playswap/` (ignored by Git). The
map has 1024px color and 512px cloud/emission textures and the existing sphere
geometry, no texture normal/ORM sampling. Real space battles in orbit use the
same authored surface on a 96×48 sphere with full 2048px texture resolution,
subtle normal relief, texture roughness/ambient occlusion, optional night
emission and a separate alpha cloud shell. Existing orbital gas-giant rings keep their exact geometry and use the purchased translucent ice/gold bands. A world-space stellar direction,
soft atmospheric limb and controlled fill retain the trademark high-contrast
crescent without washing out the surface. Existing battle composition and
hazard scenes remain in control. These are bounded asset choices, not
measurements of Android frame time.

After the initial Godot import, run `python tools/install_playswap_planets.py --tune-imports` and reimport to generate VRAM-compressed textures with mipmaps. The prepared private overlay already includes these settings. The existing all-resources export presets package the
textures when installed. Private and public checks:
```sh
godot --headless --path . --script tools/check_private_playswap_planets.gd
godot --headless --path . --script tests/planet_presentation_test.gd
```
The public planet test supplies a synthetic texture to exercise the new shaders
without paid assets. Review real device screenshots of chart and orbit before
approving final grading. Raw paid textures remain outside public Git.
