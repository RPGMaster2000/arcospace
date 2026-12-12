# Stage 07 — Cinematic combat VFX and audio

Stage 07 starts at `f4b2158`, the merge of [Stage 06](https://github.com/RPGMaster2000/arcospace/pull/198). It uses the existing combat viewport, camera director, reactive shield contacts, propulsion and bounded SFX service.

## Production path

- The board resolves potential attacks once against exchange snapshots. Launch can read resolved direct damage and absorption. The board applies snapshots, hand actions and modifier RNG at the established contact boundary. A failed conditional and a nebula miss can still apply their resolved utility effects.
- `CombatFeedbackProfile.weapon_family()` dispatches on the canonical resource identity that upgrades retain. Untyped and custom damaging cards use directed energy. Electrical cards that only disrupt systems rely on resolved shield and resource feedback.
- `BattleEffects` owns the charge, discharge, travel and disposal within the existing weapon window. The same generation guard handles repeated cues and cancellation. The director owns camera motion, including the established heavy and terminal shots.
- A ship may supply `Marker3D` children at `Body/WeaponMuzzles`. Place each marker at a physical aperture. The shot selects the marker furthest toward the defender, with child order breaking ties. Without markers, the fallback finds the facing boundary of the moving primary hull mesh. Muzzle flashes and trajectories share that origin. Marker nodes and active VFX leave hull measurement and propulsion nozzle placement untouched.
- A resolved absorption uses the Stage 06 fitted ellipsoid. A direct hull shot uses the facing hull bounds. When an intercepted attack also damages the hull, the stored hull contact can survive into the existing staged overflow. Hit and shatter playback continue to follow committed deltas.
- Established SFX events still own shield, hull, EMP, repair, traps and destruction. Family-specific discharge events combine the project's synthesized streams with individual pitch and gain. They share replay limits and the existing scoped pool. The lab volume control attenuates individual voices without writing preferences.

| Family | Example cards | Visual treatment |
| --- | --- | --- |
| Directed beam | Laser Burst | Continuous narrow core and animated cylindrical sheath |
| Heavy beam | Antimatter Lance, Execution Beam | Wider warm core, stronger muzzle and magnitude scaling |
| Plasma | Plasma Strike, Pulse Repeater | Travelling luminous packet with QZForge core at full quality |
| Missile | Missile Team, Torpedo Salvo | Accelerating projectile, shallow lift and short exhaust |
| Kinetic | Siege Driver, Iron Counterbattery | Dense elongated tracer and localized hull response |
| Electrical | Phase Lance, Ion Interdictor | Branching violet path with bounded segments |
| Boarding and sabotage | Boarding Party, Breach Charge | Brief defender-local cue timed to contact |

Hull impacts use the existing bounded Binbun hit, aligned to contact and scaled to ship size and damage. Terminal breakup uses the original nine timed bursts and existing fragment meshes, with localized energy flashes and hull-relative debris directions. Compact mode uses the simpler geometry, fewer hull particles and fewer electrical branches. Idle ships allocate no Stage 07 weapon geometry.

## Presentation Lab

Open **Stage & Audio → Combat VFX**. Choose a weapon family or feedback entry in **Effect**, then choose the initiating ship and defender surface. The Combat VFX tab controls the effect variant, tint, scale, electrical branch budget, sound and gain. Use the existing duration, speed, magnitude, reduced motion, camera and environment controls. **Stage 06 comparison** switches a weapon audition to the old beam or plasma adapter. **Original plasma core** uses the geometry-only packet. **Stop** cancels the scoped effects and audio. Camera, environment and shield controls remain available during the audition.

## Archive audit

The priority thirteen QZForge archives and two additional third-party packs were retrieved. The review used their ZIP contents, README files, scene dependencies, shaders and configured emitter counts. Counts describe the named source scene before adaptation. Only the selected projectile assets were rendered through the integrated game and copied to the repository. [QZForge archives](https://drive.google.com/drive/folders/1vUoiUChEDu5Y0nZJ4DKQpCqYNXeHPUgz) · [Additional Godot archives](https://drive.google.com/drive/folders/1dkXsjpZVaSyUsF_JJMPcKDctgnUMM53G)

| Archive | Candidate reviewed | Cost or dependency | Decision |
| --- | --- | --- | --- |
| QZVFX_projectile | Smooth plasma bolt and tracer | Plasma source has 26 particles, several shaders and a depth read | Selected the CC0 animated core and noise. ARCOspace supplies travel and impact. |
| QZVFX_explosions_real | Air burst | 72 particles, light and smoke layers | Local reused energy core fits the bounded breakup window. |
| QZVFX_explosion_particles | Large blast | 114 particles plus flat layers and light | Existing breakup meshes and timed bursts fit the compact budget. |
| QZVFX_realistic_muzzle_flashes | Autocannon | 135 configured particles with smoke, casings and a light | Narrow procedural flash supports both renderers with three or fewer meshes. |
| QZVFX_muzzle_flash_particles | Autocannon particles | 145 configured particles across ten emitters | Little advantage at ship scale. |
| QZVFX_lightning_particles | Long arc | 122 configured particles and one light | Original directional arcs stay aligned to moving targets. |
| QZVFX_weapon_status | Glow | 104 particles and weapon-overlay structure | Aura treatment would cover existing hull surfaces. |
| QZVFX_fire_volumetric | Bonfire | 91 particles, smoke and volumetric shading | High fragment cost for the brief breakup window. |
| QZVFX_fire_particles | Large fire | 214 particles across six emitters | Persistent combustion lacks a suitable lifecycle for ordinary battle damage. |
| QZVFX_movement_smooth | Air dash | 266 configured particles across nine emitters | Stage 06 handles motion and exhaust. |
| QZVFX_portal_smooth | Respawn | 840 particles in the two largest emitters | Revisit for strategic travel or portal auditions. |
| QZVFX_character_fx | Dissolve burn | 156 particles and a surface replacement | Ship destruction uses the authored hull meshes and existing material breakup. |
| QZVFX_loot_particles | Large beacon | 61 configured particles and glow-dependent readability | Resource feedback remains brief and local. |
| Stylized Shield VFX Bundle | Kanji orb | 740 particles, full-shell shaders and lights | Stage 06 contact geometry and localized slots match the requirement. |
| Ultimate Meteor Vfx Pack | Standard meteor | 630 configured particles and a terrain-facing impact sequence | The terrain-oriented sequence spans several seconds. |

Unselected archives remain external. Their redistribution permissions were outside the selected asset verification. Existing Binbun and original procedural assets provided the comparison and original audio catalog provided the runtime streams. Kenney, Qvantor and other collected audio remain external candidates. The new space skyboxes are recorded for a future environment audition. [Selected source files and checksums](../../third_party/combat_vfx/qzforge/README.md) · [Existing assets](combat-vfx.md) · [Space skybox folder](https://drive.google.com/drive/folders/1J1wvb1g61Mm1CX7UBYevHmuNWbDsDMY5)

## Native evidence and performance

Run the probe with the established Godot release. Use `--compact` for the desktop proxy that switches the benchmark viewport to 1.5× and the backdrop to compact textures.

```sh
godot --path . --rendering-method mobile --rendering-driver vulkan \
  --script res://tools/capture_cinematic_combat.gd -- user://stage07 --captures
```

Endeavour versus Rustjack, Tarantula Reach, seed 4702. The harness keeps the Classic and Over the Shoulder baseline A/B passes in one process, observes 45 completed frames per pass and records render counters. Workbench panels capture the four curated environments and Rustjack and Sentinel Dreadnought breakup.

[Weapon families and matched beam/plasma frames](stage07_evidence/weapons.jpg) · [Shield, hull, EMP, repair and breakup frames](stage07_evidence/responses.jpg) · [Full battle HUD](stage07_evidence/battle-hud.jpg) · [Presentation Lab](stage07_evidence/presentation-lab.jpg)

Godot 4.7.2 on Windows and NVIDIA RTX 3080. The battle viewport was 1280 × 395. Desktop was 2× and the separate compact Vulkan run was 1.5×. The beam rows summarize two passes per variant using the medians of their reported figures. GPU time is the viewport counter. Frame time includes the editor host, window compositor and other frame scheduling.

| Renderer and view | Idle draw calls | Beam draw calls, old → new | Median frame ms, old → new | p95 frame ms, old → new | Beam GPU ms, old → new |
| --- | ---: | ---: | ---: | ---: | ---: |
| Mobile Vulkan Classic | 22 | 25 → 25 | 8.93 → 9.07 | 45.93 → 46.10 | 0.096 → 0.095 |
| Mobile Vulkan Over the Shoulder | 22 | 25 → 25 | 44.81 → 44.75 | 46.20 → 46.25 | 0.155 → 0.154 |
| Compatibility Classic | 67 | 70 → 70 | 16.67 → 16.67 | 16.67 → 16.67 | 1.358 → 1.362 |
| Compatibility Over the Shoulder | 67 | 70 → 70 | 16.67 → 16.67 | 16.67 → 16.67 | 1.359 → 1.357 |
| Compact Vulkan Classic | 22 | 25 → 25 | 1.41 → 1.81 | 46.11 → 46.22 | 0.066 → 0.065 |
| Compact Vulkan Over the Shoulder | 22 | 25 → 25 | 1.43 → 1.95 | 46.10 → 46.03 | 0.100 → 0.099 |

The revised beam retained the same draw counts with 4 adapter nodes and 3 geometry material overrides, down from 9 and 7. Both idle passes retained their respective draw counts and had zero active weapon nodes. A localized shield contact added one draw in each renderer. The heavy beam with shield contact added four draws. The repeated Vulkan frame intervals varied by more than the A/B difference, so the results do not establish a frame-time improvement. Lab view samples for EMP and breakup are separate from the battle viewport. The counter reports active imported/weapon nodes, active shield patches and playing one-shot voices. Audition samples ran muted for capture. [Raw timing, CPU/GPU, allocation and draw counters](stage07_evidence/benchmark.csv)

Physical Android input responsiveness, sustained 60 FPS and in-game audio balance remain device acceptance checks.

## Verification

The headless action, combat parity, trace, modifier, trap, shield shatter, propulsion, expedition resume and SFX checks passed locally. The Windows desktop export started successfully, the Web export emitted its pack and HTML, and the Godot Android export signed and verified its APK. The complete CI matrix runs on the pull request.
