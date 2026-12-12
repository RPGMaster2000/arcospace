# Stage 08 — Cinematic stations, hangars and strategic worlds

Stage 08 starts at `d5e337e`, the merge of [Stage 07](https://github.com/RPGMaster2000/arcospace/pull/199). The visual reference puts a bright planetary limb behind the ships and an oblique industrial ring higher in the frame. Small warm fixtures establish scale against cool metal and dark sky. This stage uses those depth and lighting relationships. [ARCOspace visual reference](https://drive.google.com/file/d/1_x44I_CljDzRJcK9FNgAQBdk8LxpcRsm/view)

## Architecture

- `IndustrialAssembly` collects local transforms by mesh and material. Single parts use the shared mesh directly. Repeated parts use one MultiMesh. Keep large frames on separate mounts from moving doors and carriages. Batch per bay or structure so visibility bounds remain local.
- `StructureProfile` defines a silhouette, paint, alloy, navigation color and dimensions. `StationPresentation` builds the frame and service fittings from that resource. The map attaches it to existing encounter representations. The Trading Outpost retains Viktor's base and ring meshes. Research and extraction have distinct profiles, and fuel depots and sensor relays use the same presentation system.
- `DockingPort`, `DockingApproach` and `DepartureAnchor` are local `Marker3D` nodes intended for camera composition and audiovisual cues. The map's completed-journey callback may place its existing pulse at the dock in the close destination view. The arrival endpoint, time, interception and station rules still belong to navigation.
- The launch hangar batches its existing architecture and adds service-wall panels, gantries, conduits, inset lighting and marked lanes. The existing warm key and cool fill illuminate the ship. The full wall uses Stage 03's industrial panel material. Compact mode uses the same silhouette and warm strips with fewer parts and no service key shadow map.
- The map's existing planet shader profiles gain a tighter atmospheric edge and a stronger directional rim. The authored day/night contrast preserves readable reflected fill. In the Aureline battle profile, a distant segmented orbital station is mounted on `BackgroundObjects` through the Stage 04 environment binding. It uses no collider, emitter or targeting registration. The established classic camera, viewport and battle timing retain their ownership.

## Authoring and audition

1. Mount a `StationPresentation` node on a scenery root and supply a `StructureProfile`. Use the default profiles as starting points. Use fittings-only mode with existing station art. Keep authored hull, collision or navigation geometry outside decoration mounts.
2. Attach a static landmark to an existing environment profile through `scenery` and `scenery_mount`. The binding passes the compact flag before the scene enters the tree. Place the silhouette away from ship lanes and check the playable shots before setting the final transform.
3. Use **Presentation Lab → Stage & Audio → World** to compare ship-side hangar, trade, research, extraction, defense and orbital views. Original and Revised display the same models or their existing procedural baseline under the same camera. The quality, camera, sky and planet controls apply within the audition. The motion control gates the crane, station rail and travel preview, and the general reduced-motion toggle takes priority.
4. **Audition departure / docking** uses the production hangar doors and the existing spacecraft propulsion component. The station preview follows its presentation markers. **Restore combat stage** brings back the existing battle audition camera. Both use the same Lab viewport.

## Asset review

| Candidate | Finding and decision |
| --- | --- |
| Viktor Space Stations | Verified CC BY 4.0 in the downloaded `spacestations.zip`. Reused the existing Station 06 meshes and maps, with new independent fittings. [Current attribution and source](../../third_party/viktor_stations/README.md) |
| Kenney Space Station Kit | Selected three CC0 GLBs at 48–124 triangles each. Instanced their meshes with shared industrial materials. [Exact files and checksums](../../third_party/kenney_station_details/README.md) |
| Kenney Space Kit and City Kit Industrial | Reviewed the CC0 archive inventories and license files. Their foreground architecture and props did not add enough variety at the current strategic scale. |
| Designersoup and spaceship blocks | Inspected the FBX and OBJ inventories, including vents, body panels and docking pieces. The downloaded archives did not establish redistribution terms. Original batched pieces and the verified Kenney subset cover those needs. |
| Three newly uploaded ships | Imported all three externally through Godot for the same exterior lighting audition. SpaceShip has 22,632 triangles, Vanguard 26,190 and CB1 137,008. Each supplies four embedded images and CC BY 4.0 author metadata. Their extra surfaces, material ranges and integration effort warrant a separate ship pass. The existing fleet remains the production cast. [JazOone SpaceShip](https://sketchfab.com/3d-models/spaceship-6164a883f57f4f13938c3c5999bc0e1f) · [Rakshaan Vanguard](https://sketchfab.com/3d-models/vanguard-e176113cb3a34e5493cdbe2902060c45) · [Lezalit CB1](https://sketchfab.com/3d-models/spaceship-cb1-4a8fddf9fadf4d2998925ca4b6d4b93b) |
| Quaternius and lunar rocks | Retained the existing fleet and asteroid assets. Inspected both lunar-rock Blend archives and their 1K maps. The close-surface meshes are candidates for planetary encounters. The existing sparse distant asteroid instances suit the orbit scene. [Moon Rock 01](https://polyhaven.com/a/moon_rock_01) · [Moon Rock 07](https://polyhaven.com/a/moon_rock_07) |
| QZForge | Reviewed the skies shader and profiles and revisited the Stage 07 portal, movement, fire, loot and character archives. Sky time of day and ambient lighting belong in a future surface environment. The sample respawn portal has 840 particles in two emitters. Existing propulsion and the map pulse fit the brief travel beats with less screen coverage. [Earlier archive counts](cinematic_combat_vfx.md) |
| Space Skyboxes v2 r3 | Drive verified the archive at 507,470,223 bytes, SHA-256 `c28ec13f910af751d8e53b3ab04c38a562d8c5fd2995a3e6fbbcd23e9521c63b`. The connector's 256 MiB transfer limit blocked the archive, and the direct endpoint required sign-in. Its contents and license remain unverified. [Source archive](https://drive.google.com/file/d/149fZFWTL0tLjIu5-mEvT-FabXgreJSCi/view) |
| Kenney Skyboxes Space | Audited five 4096 × 2048 CC0 panoramas from the same folder. The dust band gives a calmer backdrop for the orbital preview. Its soft stars and simpler clouds favor wide compositions. The existing Aureline profile retains richer nebular structure and remains the battle default. [Native alternate source and checksums](../../third_party/kenney_world_sky/README.md) |

Unselected archives, the reference image and the source spacecraft stay outside the runtime project. [Asset library](https://drive.google.com/drive/folders/1c-jf7Xsl9WuDruwr-fho8pnbPzYpdFN6)

## Native evidence and performance

```sh
godot --path . --rendering-method mobile --rendering-driver vulkan \
  --script res://tools/capture_world_presentation.gd -- user://stage08
godot --path . --rendering-method gl_compatibility \
  --script res://tools/capture_strategic_visual_direction.gd -- stage08-revised --inspect
```

The world probe repeats original, full and compact appearances in one 1280 × 720 viewport on Windows with an NVIDIA RTX 3080. The strategic probe uses the same seed 19, map settings and viewport dimensions for both finishes. Use `--original` for the established station and planet looks. The strategic probe checks that the saved state stays identical over each idle measurement. The launch capture uses the shipping menu and the Endeavour.

[Hangar and launch](stage08_evidence/hangar.webp) · [Station and docking comparisons](stage08_evidence/stations.webp) · [Aureline battle and alternate sky](stage08_evidence/orbit.webp) · [Starfront and Warzone](stage08_evidence/strategic.webp) · [Full and compact quality](stage08_evidence/quality-and-lab.webp) · [World tab](stage08_evidence/world-lab.webp) · [Source spacecraft auditions](stage08_evidence/source-ships.webp)

| Scene at 1280 × 720 | Mobile Vulkan visible draws | Compatibility visible draws |
| --- | ---: | ---: |
| Hangar, original → full → compact | 59 → 28 → 25 | 72 → 41 → 38 |
| Research, original → full → compact | 20 → 12 → 8 | 20 → 12 → 8 |
| Extraction, original → full → compact | 27 → 19 → 15 | 27 → 19 → 15 |
| Trade, original → full → compact | 4 → 6 → 5 | 4 → 6 → 5 |
| Starfront, original → revised | 107 → 92 | 190 → 164 |
| Warzone, original → revised | 362 → 340 | 671 → 630 |

The full hangar has 64 measured geometry nodes in Vulkan, down from 122. Its measured median GPU viewport time increased from 0.093 ms to 0.104 ms. The compact hangar measured 0.084 ms and skips the service key's shadow map. Trade adds two visible draws at full quality and one in compact. The new scenery has no additional dynamic light, standalone viewport, particle system or audio loop.

Compatibility's measured strategic GPU viewport time increased from 1.061 to 1.201 ms in Starfront and from 1.899 to 1.964 ms in Warzone. The timings are for 1280 × 720. The CSV also contains the compact window dimensions. The separate strategic runs showed different frame scheduling on Vulkan. Use the viewport counters and draw counts for those comparisons. The native samples cannot establish sustained 60 FPS on physical Android. [World frame intervals and allocation counters](stage08_evidence/world-benchmark.csv) · [Map frame intervals and viewport measurements](stage08_evidence/map-benchmark.csv)

The renderer captures establish the reference's broad separation of foreground hull, distant structure and planetary limb. The station geometry uses a small selection of shared meshes. The reference's detailed hero hulls and future spatial HUD remain outside this stage.

## Verification

Focused headless checks cover the world components, fleet and launch, trade outpost, planet and lighting isolation, Warzone simulation and lattice, Starfront, strategic time, expedition resume, combat parity, propulsion and weapon presentation. Five affected suites passed in each native renderer. The packaged Windows game started locally, and the Godot Android export signed and verified its APK. Physical Android performance and touch playtesting remain outstanding. The complete CI matrix runs on the Stage 08 pull request.

## Stage 09

Keep UI anchors on the existing ship geometry and gameplay camera composition. Preserve the environment's open lanes around each ship for future spatial telemetry. The docking and departure markers can also anchor future contextual station information. Stage 09 owns any change to strategic HUD density, card controls or discard presentation.
