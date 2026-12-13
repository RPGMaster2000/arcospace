# Stage 11 spacecraft production

PR #210 continues from `d9bd2a1c4a313b75580c25e074246e455b328359`. The production assemblies cover Endeavour, Rustjack, Reclaimer, Marauder and Sentinel.

## Art direction and pilot choice

The original Endeavour placed most surface detail in its atlas. The fitting audition kept its five Quaternius meshes and inserted two Kenney panels and two bent pipes at the documented shoulder positions. The 344 added triangles gave the shoulder recesses useful parallax, while the silhouette, slab-sided prow and flat drive faces still dominated the close shots. The production reconstruction retains the split prow, command blister and twin aft drives. It adds overlapping armour rails, a visible dark keel with inset plating, chamfered gun apertures and annular drive housings with recessed cores. [Original](stage11_evidence/endeavour-original.webp) · [Fitting audition](stage11_evidence/endeavour-fitting-audition.webp) · [Reconstruction audition](stage11_evidence/endeavour-reconstruction-audition.webp)

Rustjack has a high offset salvage pod, exposed copper coil bank, low outrigger and two differently sized amber drive throats. Reclaimer has forked recovery arms, an underslung service cradle, an elevated bridge and a drive fitted beside the cargo machinery. Marauder is a narrow raider with forward prongs and an offset cockpit. Sentinel has broad reinforced shoulders, recessed forward batteries and a low command deck. [Rustjack comparison](stage11_evidence/rustjack-views.webp) · [Reclaimer comparison](stage11_evidence/reclaimer-views.webp) · [Marauder and Sentinel](stage11_evidence/fleet.webp)

The reference derives much of its realism from contact shadows, darker exposed machinery, varied reflectance across adjacent plates and locally authored light. The production pilots approach that composition through geometric layering, neutral alloy against painted guards, localized drive emission and readable negative space around the weapon path. Large flat plates can still wash out under the current stellar key. The close ship views expose the limits of the current fine relief and reflection grading. [Visual reference](https://drive.google.com/file/d/1_x44I_CljDzRJcK9FNgAQBdk8LxpcRsm/view)

## Authoring and runtime

- Author dimensions in Body space with +X forward and Y up. Export one opaque group per coarse assembly. An ordinary pilot uses hull, armour, fittings and two emissive drive cores.
- Use structural meshes for physical silhouette and `MechanicalDetail` for tertiary geometry inside its measured envelope. Compact omits the fittings batch and retains hull, plates, drive cores and mounts. The strategic fleet representation also uses this lower-cost treatment.
- Use the shared `naval_surfaces.tres` atlas binding. Matching parts share a local material when their templates and damage passes match. Instances share texture and mesh resources. The scene’s base material provides a simpler fallback. The full hangar, orbit and strategic inspection hosts can apply the packed alloy surface. Strategic lighting calibrates packed and standard solid materials through the same PBR rim.
- Point nozzle-local −Z out of the aperture. Author `Body/WeaponMuzzles` markers at the visible battery openings and `ShieldEmitter*` markers on the hull where the physical emitters sit. The authored contact option checks structural triangles in local space and keeps the normal shield interceptor ahead of the hull query. Ship-local fittings, exhaust and emitters are excluded from that query and from the measured hull.
- Export sparse forward and aft breakup groups by material. Stage 11 kicks use each authored group’s visible centre. The existing destruction sequence owns its timing and cleanup.
- Preserve the authored shield ellipsoid through the scene root scale. The three fallback replacements retain the legacy arena scale and contact ellipsoid. Reclaimer’s Body is shallower and slightly lower than the first pilot to reserve room for hit recoil. Keep this check conservative across all three tested view widths.

Export the meshes and shared atlas offline with Python, NumPy and Pillow. Use the original CC0 archive, keep it external to the runtime, and import the project with Godot 4.7.2. [Source files, paths and licenses](../../assets/spacecraft/stage11/README.md)

```powershell
python tools/author_spacecraft.py <path-to-spaceship_blocks_collection.zip> --model endeavour
godot --headless --editor --import --quit
```

The same exporter has `endeavour_a`, `rustjack`, `reclaimer`, `marauder` and `sentinel` targets. To reproduce A, attach the generated fittings mesh as a single `MechanicalDetail` under the original scene at the baseline revision and use the existing exposed metal material.

## Roster completion

| Spacecraft | Production state | Full / Compact triangles |
| --- | --- | ---: |
| Endeavour | Reconstructed navy armour and dual drive | 5,772 / 2,760 |
| Rustjack | Rebuilt asymmetric salvage assembly | 4,100 / 2,048 |
| Reclaimer | Explicit service hull replaces the arena fallback | 3,188 / 1,772 |
| Marauder | Explicit forked raider replaces the arena fallback | 2,384 / 1,152 |
| Sentinel | Explicit reinforced defender replaces the arena fallback | 2,708 / 1,364 |
| Thunderbolt, Titania, Ganymede, Callisto, Orion | Existing player models | — |
| Scrap Skiff, Wreckbreaker, Clan War Barge | Existing scavenger models | — |
| AXIOM Scout, AXIOM-7, AXIOM Enforcer, AXIOM Praetorian, AXIOM Command Nexus | Existing AXIOM models and elite material variant | — |
| Choir Spore, The Hollow Choir, Choir Guardian, Choir Ascendant, Choir Leviathan | Existing Choir models and elite material variant | — |
| Bastion Frigate, Siege Monitor, Siege Marshal, Marauder Vanguard, Sentinel Dreadnought | Existing military and capital models | — |

Triangle totals count shipping assembly surfaces before engine, shield and damage effects and before viewport passes. All five assemblies have five opaque surfaces in Full and four in Compact.

## Acquired spacecraft

The Workbench privately rendered Vanguard by Rakshaan and SpaceShip by JazOone in Tarantula Reach and Aureline at a comparable hull span. Vanguard’s silhouette and material response suit a candidate rival. Its fine dark plating reads from a side angle, and its small warm accents survive the Tarantula key. JazOone’s large swept wings and twin housings read best in three-quarter views. Its 4K inputs warrant a texture rebake along with a lower-cost variant before production. Both require authored hardpoints and breakup groups. CB1 remains a capital-size evaluation candidate because its 137,008 triangles would benefit from a deliberate simplification. Publisher license verification and approvals for public distribution remain open for all three GLBs. [Vanguard](https://sketchfab.com/3d-models/vanguard-e176113cb3a34e5493cdbe2902060c45) · [SpaceShip](https://sketchfab.com/3d-models/spaceship-6164a883f57f4f13938c3c5999bc0e1f) · [CB1](https://sketchfab.com/3d-models/spaceship-cb1-4a8fddf9fadf4d2998925ca4b6d4b93b)

## Native evidence

The Workbench fixes the hand and encounter with seed 4702. Rustjack was captured in Tarantula Reach at 1280 × 720. Reclaimer was captured at 1680 × 720 in Aureline Orbit. View comparisons show Classic, Elevated, Low Telephoto, Over the Shoulder and Cinematic Confrontation from top to bottom. Production cameras refit to the measured silhouettes. The separate mechanical comparisons use the same distance, bearing and lens relative to each ship root. [Fixed-angle mechanical views](stage11_evidence/fixed-details.webp) · [Matched quality and effect frames](stage11_evidence/quality-and-effects.webp)

```powershell
godot --rendering-method mobile --rendering-driver vulkan --audio-driver Dummy --script res://tools/capture_developer_workbench.gd -- test-results/stage11/rustjack --spacecraft --actions
godot --rendering-method gl_compatibility --rendering-driver opengl3 --audio-driver Dummy --script res://tools/capture_developer_workbench.gd -- test-results/stage11/reclaimer --spacecraft --reclaimer --wide --orbit --actions
godot --rendering-method mobile --rendering-driver vulkan --audio-driver Dummy --script res://tools/capture_developer_workbench.gd -- test-results/stage11/compact --spacecraft --compact
godot --rendering-method mobile --rendering-driver vulkan --audio-driver Dummy --script res://tools/capture_developer_workbench.gd -- test-results/stage11/vanguard --audition-glb=<absolute-path-to-vanguard.glb>
```

Copy the capture helper into a detached checkout of the baseline to reproduce the original views. Add `--fixed-details` to capture matching ship-relative detail angles. These fixtures audition presentation only. The production Warzone replay follows the Stage 10 route from hangar through rewards and return using battle seed `1077239821`. Its trace ends at three wins, 32 Hull and 24 Salvage. The original recording uses Godot movie mode at 1280 × 720 and 24 fps. The smaller review copy retains the complete recorded sequence. [Production recording](stage11_evidence/warzone.mp4) · [Route trace](stage11_evidence/warzone-route.csv)

## Measured performance

Windows, i7-10700K, RTX 3080, Godot 4.7.2. Each window sampled 32 frames. The table shows Cinematic Confrontation in Full at 2.00× and desktop Compact at 1.48×. The action samples hold the discharge, shield contact and destruction phases steady. The driver remained paced near 16.67 ms even after the test requested VSync off. Use the viewport counters to assess render workload. Synchronous board creation includes Workbench setup and scene loads, and several fixtures ran alongside local validation. [Frame intervals, viewport CPU/GPU, primitives, texture allocations and creation times](stage11_evidence/performance.csv)

| Scene and renderer | GPU ms, original → Stage 11 | Draws, original → Stage 11 | Texture MiB, original → Stage 11 |
| --- | ---: | ---: | ---: |
| Rustjack Full, Mobile Vulkan | 0.17 → 0.17 | 26 → 20 | 275.05 → 261.68 |
| Rustjack Full, Compatibility | 1.72 → 1.69 | 73 → 47 | 297.77 → 279.07 |
| Reclaimer Full, Mobile Vulkan | 0.28 → 0.29 | 20 → 22 | 289.92 → 276.55 |
| Reclaimer Full, Compatibility | 1.73 → 1.71 | 48 → 51 | 315.72 → 297.02 |
| Rustjack Compact, Mobile Vulkan | 0.11 → 0.10 | 26 → 18 | 264.45 → 251.08 |
| Rustjack Compact, Compatibility | 1.75 → 1.69 | 73 → 41 | 287.74 → 269.03 |
| Rustjack destruction, Mobile Vulkan | 0.18 → 0.18 | 24 → 18 | 275.05 → 261.68 |

Rustjack Full submits more visible primitives with the authored enemy hull, from 27,218 to 36,488 at Confrontation. Reclaimer also adds geometry and a few draws compared with its original primitive. Compressing and sharing the 1K atlas reduces live texture allocation in both fixtures. The 32-frame Windows windows offer a workload comparison. Physical Android sustained performance and long-session allocation tracking remain open. [Runtime asset hashes](stage11_evidence/runtime-sha256.csv)

## Verification

- The 262-test headless matrix completed. Three first-pass failures identified an undersized contact ellipsoid, an outdated mixed-nozzle fixture, and a strategic material type assumption. The shield fit now uses the original fallback ellipsoid and passed all 322,224 checks. All three failed fixtures passed after correction. The follow-up also passed ship models, Workbench, combat weapon profiles, battle cinematics and Warzone integration.
- Native Compatibility and Mobile Vulkan each passed the focused Workbench, weapon, cinematic, departure and Warzone presentation fixtures. Native ship selection and model alignment passed in Compatibility. The active-effects comparison completed after explicitly retiring the nested capture viewports. Godot emitted pre-existing ObjectDB warnings in some isolated exits.
- The Windows release exported and exited normally. The packed startup invocation completed 98 assertions. The Android debug APK exported with verified v2 and v3 signatures. The Web export built. Physical Android play and browser startup remain open.

## Stage 12 handoff

Refine ship-scale contact occlusion and local lighting before increasing regular battle bloom. Audition a broader cool reflection lobe to retain the alloy texture in shadow and bring the upper key below clipping on the lightest armour. Bake finer fasteners and broad panel wear into a less repetitive atlas, and try a measured Compact replacement for any future large mechanical batch with a distinct silhouette. The new high-fidelity models will also need explicit muzzle-category authoring when several batteries can appear in the same shot.
