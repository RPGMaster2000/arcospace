# Stage 10 · Presentation cohesion

The comparison starts at `2323e6e`, the merge of PR #204. The launch, map and battle keep their existing scene owners. The reference's darker ship surfaces, localized highlights and distinct near and far silhouettes are the standard for the review. The live slice makes an existing discrepancy clear: Endeavour carries through all three modes, while Reclaimer's bright, simple fallback hull still reads differently beside it at confrontation distance. [Visual reference](https://drive.google.com/file/d/1_x44I_CljDzRJcK9FNgAQBdk8LxpcRsm/view)

## Production handoffs

- The strategic encounter entry uses a dark indigo curtain during the existing camera travel and board construction. Hangar launch and FTL still use their authored covers. An interrupted or completed reveal resets the shared curtain for its next owner.
- The strategic 3D viewport stops processing and rendering during battle while the mounted map preserves its generated world, selected destination and location. The existing active toggle restores both when the map returns. Simulation and persistence stay with the expedition host.
- Ordinary scripted attacks acquire the currently visible gameplay camera. Close and drifting views ease into the firing angle within the existing charge window when the path clears both hulls, then use the existing impact tail to recover the gameplay composition. Classic still starts its authored beam charge on the 22° lens. Scripted ownership freezes drift until settlement and cancellation restores the captured pose and lens. Terminal, EMP, introduction and victory sequences keep their existing choreography.
- Battle entry and return to the map use equal-power music crossfades through two persistent players. An interrupted transition carries through the louder of the two voices at its current gain. The original battle track selection, mute state, cue ownership and reward beats stay in effect.
- Compact battle presentation switches to the environment profile's existing 2K asset in the same scene-local shader material and forwards the quality flag to attached scenery. Full restores the authored panorama and scenery budgets. Android keeps its 1.5× combat policy and compact environment assets. The HUD renders at the window's native resolution in both treatments.
- In **Presentation Lab → Combat Bench → Interface**, use the existing encounter, camera, quality and Cinematic Drift controls with **Glow off** or **Glow on**. **Glow follows settings** follows the developer-gated policy. **Restore authored** clears the override and restores the authored controls. This uses the existing 3D viewport and scene-local environment. [Native workbench](stage10_evidence/workbench.webp)

The existing hangar preload and battle construction still run on the main thread. The capture measures how they read from the player's side. An isolated cold-load and shader compilation trace is needed to choose a preload or warm-up budget.

## Reproduce the production route

Use the established Godot 4.7.2 build. Give each run its own editor profile or isolated user-data directory, since the capture enables cinematics and creates a benchmark save. The harness replaces that save on each run.

```sh
mkdir -p /tmp/arco-slice
godot --path . --rendering-method mobile --rendering-driver vulkan --audio-driver Dummy \
  --write-movie /tmp/arco-slice/route.avi --fixed-fps 24 \
  --script res://tools/capture_presentation_slice.gd -- /tmp/arco-slice \
  --warzone --battle-seed=1077239821
godot --path . --rendering-method gl_compatibility --audio-driver Dummy \
  --script res://tools/capture_presentation_slice.gd -- /tmp/arco-slice-gl \
  --warzone --battle-seed=1077239821 --measure
```

The run enters the production hangar, launches Endeavour from a seed 4702 expedition, travels to a reachable hostile and enters combat from the actual briefing. Warzone uses the existing Stage 2 developer launch. The harness pins only the benchmark battle seed and normal visual arena through the existing session and persistence APIs. The production board still draws and resolves all cards, enemy actions, shield events, destruction, reward and return. A read-only forecast selects an affordable player card. The default arena is Deep Space. Add `--planetary` for Aureline Orbit. To capture Starfront, omit `--warzone` and use `--strategic-only` for arrival and approach, or `--battle-seed=4702 --allow-defeat` to play the battle to its result. For before comparisons copy the capture script into a detached checkout of the baseline. [Native Starfront comparison](stage10_evidence/starfront.webp)

The Warzone slice matches 121 gameplay log entries across both builds and returns with three logged victories, 32 Hull and 24 Salvage. The scenario begins with progress from the Stage 2 developer start. The log shows the battle seed, chosen arena, input, weapon events, shield phases and result. The 33-second video excerpt follows the production route in order with cuts between key beats. Its stereo audio is from Godot's movie output and peaks at −8.0 dBFS. [Before route](stage10_evidence/before-route.csv) · [Revised route](stage10_evidence/revised-route.csv) · [Native frames](stage10_evidence/vertical-slice.webp) · [Transition detail](stage10_evidence/handoffs.webp) · [Shield and hull feedback](stage10_evidence/combat-feedback.webp) · [Gameplay recording](stage10_evidence/vertical-slice.mp4)

## Performance and quality

`--measure` disables the application VSync request and records real frame intervals separately from movie encoding. It captures the hangar, dense Warzone, Full and Compact combat, drift, glow off/on/on/off per condition, the first occurrences of weapon families and shield impacts, destruction and return. Each row samples 36 frames for a battle condition or active effect and 48 for the hangar/map. Frame timing includes application scheduling. Viewport timings are diagnostic counters and depend on backend support. Texture use is the renderer's total live texture allocation. Voice counts refer to the bounded one-shot pool.

Measurements use an i7-10700K and RTX 3080 on Windows, Godot 4.7.2, 1280 × 720, with the same seed, Deep Space arena and Confrontation camera in combat. Vulkan uses the Mobile rendering method. OpenGL 3.3 uses Compatibility. Both request scale 2.00 in Full and 1.48 in Compact on this desktop. The table shows median and p95 of whole-app frame intervals in milliseconds. Where a condition repeated, it reports the median of each window statistic. [All samples, viewport times, draws, primitives, texture allocations and voices](stage10_evidence/performance.csv)

| Scene | Mobile before | Mobile revised | Compatibility before | Compatibility revised |
| --- | ---: | ---: | ---: | ---: |
| Hangar | 16.66 / 46.38 | 16.66 / 46.49 | 16.67 / 16.70 | 16.67 / 16.72 |
| Warzone overview | 16.64 / 42.45 | 16.66 / 42.94 | 16.67 / 16.68 | 16.67 / 16.69 |
| Full idle | 28.00 / 45.54 | 30.27 / 45.66 | 16.67 / 16.74 | 16.67 / 16.71 |
| Full with Drift | 37.42 / 45.50 | 37.17 / 45.72 | 16.67 / 16.70 | 16.67 / 16.70 |
| Compact idle | 37.09 / 45.63 | 30.25 / 45.76 | 16.67 / 16.68 | 16.67 / 16.69 |
| Shield contact | 16.67 / 45.27 | 16.69 / 45.15 | 16.66 / 19.13 | 16.67 / 18.86 |
| Destruction | 16.67 / 45.77 | 16.67 / 46.22 | 16.67 / 16.82 | 16.67 / 16.99 |

Compact drops 8 MiB of live texture allocation in both backends. Mobile Compact idle begins at 280.14 MiB, down from 288.14, and Compatibility begins at 299.70 MiB, down from 307.70. Mobile Full idle still draws 18 items in this fixture. The dense Warzone overview remains the largest geometry load measured, at 266 Mobile draws and about 124,000 visible primitives. The strategic viewport now stays mounted but performs no visual processing during combat. Its return is covered by the map lifetime regression.

Vulkan whole-app timing was variable. Revised mean Full idle is 22.51 ms versus 22.65 ms before, with unchanged 0.155 ms median viewport GPU time. Compatibility remains near a 16.67 ms frame cadence, with small increases in sampled Warzone viewport GPU time (1.55 to 1.64 ms) and Compact idle GPU time (1.40 to 1.52 ms). These short windows support the texture-memory finding. They are insufficient to establish a frame-rate improvement, GPU limit, or physical Android target.

### Selective glow

On Mobile Vulkan, the Full idle viewport GPU median rises from 0.155 to 0.184 ms on the revised build. The Compact median rises from 0.102 to 0.120 ms. The first enable allocates 43.96 MiB of extra Full textures and 25.88 MiB in Compact under this warm-up order. Those targets remain resident after switching off in the same scene. Compatibility shows a much smaller Full allocation increase of 4.67 MiB and similar frame pacing. The native comparison shows a fine highlight on the drive and hardware, with visible spill on Reclaimer's bright metal and Endeavour's lit edges. Keep the existing developer opt-in and revisit wider exposure and emission tuning with the new spacecraft. [Native Full and Compact off/on comparisons](stage10_evidence/highlight-glow.webp)

## Verification and remaining checks

- The 261-test headless matrix had one initial failure in beam framing. The existing camera assertions pass on rerun after restoring the authored Classic charge framing. The updated curtain, music, spatial HUD and parked map checks also pass.
- Six focused rendered suites pass on each hardware backend. They cover battle camera timing and departure, hangar launch, the workbench, spatial HUD and 3D map input. The separately scoped hangar and station workbench fixtures also complete and exit on Windows llvmpipe Vulkan.
- The Windows release starts and its exported PCK completes 98 startup and continue assertions. The scripted PCK run emitted a Godot ObjectDB shutdown warning. The Web export builds and the Android debug APK builds with verified v2 and v3 signatures.
- Physical Android performance, browser startup, extended audio listening and allocation stability across many strategic round trips remain open. The capture records one representative trip per run and the tests cover repeated presentation ownership and cancellation. The published timings cover the recorded Windows hardware and drivers.

## Stage 11 ship authoring

1. Assign a visual `PackedScene` to `ShipData.model_scene`. Hangar, patrol, strategic and combat hosts already reuse it where a model exists. Keep identity, decks, faction, hull and shield capacities in the gameplay profile. Some legacy enemies still use a procedural fallback; add an explicit model to those profiles before expecting cross-mode visual parity.
2. Use the existing Y-up ship template as the scale and axis reference. Bake import scale into the authored scene, and verify nose and exhaust direction in hangar, map and both sides of the combat board. Combat preserves the arena's facing and removes the fallback node's scale before applying an explicit model. Avoid authoring another compensating scale in gameplay code.
3. Use a ship root compatible with `ship_3d.gd`, a `Body/Hull` with a valid material, and the fitted `Shield` sibling. Group structural parts under Body. Measure the physical hull first, then attach mounts and cosmetic geometry. Validate its bounds, shield interception, hull-only camera framing and fragment breakup in the four existing gameplay angles and Cinematic Confrontation.
4. Bind the shared PBR material families by part and slot. Provide sRGB base colour and authored roughness, metallic, normal and emissive channels as applicable. Preserve manageable mip sizes, shared textures and scene-local overrides for damage and audition. Match luminous drive technology under both bright orbital backdrops and the darker battle key before increasing glow.
5. Add `PropulsionNozzle` markers at actual apertures with marker-local −Z facing out. Set radius and length relative to the aperture. Install `ShieldEmitter*` markers on recognizable housing. These effects mount outside measured hull geometry. For weapons use a `WeaponMuzzle` for explicitly anchored cues and child markers under `Body/WeaponMuzzles` for production directional attacks. Author `HUDHullAnchor` and `HUDEMPAnchor` where they produce short, visible leaders.
6. Preserve the silhouette between quality representations. Share shaders and material resources, simplify high-cost detail, and bound transparency, particle emitters and shadow maps. Check Android and Compatibility with the same model and anchors. Record original asset and exact source file, author, redistribution license and source/runtime checksums alongside any import. [Stage 08 source audit](cinematic_world.md#asset-review) · [Material fidelity](../material_fidelity.md) · [Propulsion and shields](../spacecraft_propulsion.md)
