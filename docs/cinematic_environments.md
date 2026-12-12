# Stage 04 cinematic environments

The production encounter still chooses its arena through the existing presentation path. Four arenas now carry a curated environment profile. The profile supplies only the visible backdrop, lighting and decorative scenery. Combat, the HUD and the tactical camera continue to use their existing owners.

| Profile | Production scene | Composition |
|---|---|---|
| Tarantula Reach | Deep Space | Broad blue and copper clouds, sparse stars, and two soft areas of reduced contrast around the ships. |
| Aureline Orbit | Planetary Orbit | A large, tilted amber gas giant, a thin atmospheric limb, shallow rings and a small offset moon. The ships sit above the horizon. |
| Iris Veil | Nebula | A single sweep of gold dust and violet-blue clouds. Cool key light separates bright blue paint from the warmer nebula. |
| Umber Belt | Asteroid Belt | Warm dust, a few outlying slabs and a colder distant rock arc. The center stays open for shields and weapon effects. |

## What the audit found

Stage 03 already used a 4096 × 2048 panorama. Its forward allocation gave the tactical camera enough texels to show dust veins, star cores and diffraction spikes. Those features competed with the ships wherever the brightest cloud bands crossed their silhouettes. A fixed world-ray projection and its longitude-seam correction already handled camera translation and rotation. The new treatment keeps that projection and controls the frequency and placement of visible detail.

The original planetary arena had genuine geometry and parallax. Its small, strongly patterned planet and broad ring often read as a prop behind the enemy. Aureline increases the apparent scale, places the horizon below the ship centers, and uses banding and a directional rim to make the limb readable. The ring material is a single layer. On the Asteroid Belt, the density of evenly lit rocks made the field look busier than its scale suggested. Umber keeps two small instanced layers and puts its strongest silhouettes around the frame edges.

The seven existing hazard arenas were reviewed. Ion Storm, Solar Flare, Temporal Rift, Metal Storm and Psionic Storm keep their authored appearances and their distinct hazard cues. The strategic map already has a separate far-depth sky, calibrated nebula layers and a foreground-protection control. The map uses that pipeline so its star, orbit lines and marker contrast follow current strategic tuning. The new combat profiles can also bind to independently authored scenes where those inputs are appropriate. [Stage 03 audit and baseline](material_fidelity.md) · [Existing modifier scenery](modifier_battlefield_environments.md)

## How to author and preview a profile

`environment_profile.gd` defines the package. `environment_binding.gd` receives a scenery root and an existing `BackdropBinding`. Profile paths identify only the landmarks and decorative branches to place, restyle or hide. The host supplies its own key and fill through the existing lighting rig. World orientation is measured once from the scene's authored camera, then held in world space. Keep the scene camera's gameplay pose and use `orientation` to compose the sky independently. A profile can mount one optional decorative scene under an explicit NodePath.

`backdrop_profile.gd` accepts a regular panorama or an angularly packed one. For a packed cloud-and-star atlas, RGB holds the prefiltered clouds and alpha holds a sparse, independently authored star mask. Both are sampled together. `playable_grade` and `scenic_grade` contain saturation, contrast, mip softness and ship-lane attenuation. `playable_light` and `scenic_light` contain exposure, star gain and nebula gain. Older panoramas use their own RGB treatment, so only the controls applicable to the selected source are enabled. Reflection HDRIs stay under `LightingRig`. A missing optional compact texture falls back to the full panorama.

The optional cinematic blend changes those grade and light values in place over 320 ms. Introduction, destruction and departure can request it through existing director signals. Their established timings continue in parallel. Cancellation, replacement and teardown release the preview tween. Reduced-motion and reduced-effects preferences retain the playable grade in production.

Open **Settings → Developer Access → Presentation Lab → Stage & Audio → Environment**. Choose a production scene and adjust its visible backdrop, rotation, tint, saturation, contrast, exposure, stars, nebula, mip softness and ship-lane clearance. Preview the 2K asset, toggle scenery, and move the orbit planet. The **Lighting** and **Surfaces** tabs still control reflections, directional lights and the spacecraft materials. **Stage** supplies the existing alternative angles. **Restore profile defaults** reloads the scene's authored values. Material, lighting and environment previews are scene-local and can be rebuilt after destruction without transferring edits to another session.

## Asset and renderer budget

The Drive library exposed Kenney's space skyboxes and several rock archives. The chosen treatment uses the existing 4K Tarantula composite and the official 4000-pixel Cosmic Cliffs publication image. Broad photo details survive the offline despeckling and selective color grade. Tiny stars in the separately authored alpha layer are controlled independently. The gas giant bands and low-poly asteroid forms are authored by code. Reuse the Stage 02 studio radiance maps for metallic reflections. [Asset credits, licenses and SHA-256](../third_party/esa_webb/ATTRIBUTION.txt)

Each curated sky loads its selected packed texture on demand. The 4K source serves desktop, and the 2K variant serves Android with an equivalent composition. Both use mipmaps and GPU texture compression through the Godot importer. An RGBA block-compressed sky and its mip chain use roughly 10.7 MiB at 4K or 2.7 MiB at 2K. The shader uses one panorama lookup. Background softness modifies its texture footprint instead of adding a blur pass over the viewport. The ring contributes bounded transparency around the planet, and the belt uses two MultiMesh groups. The existing camera, viewport geometry and battle render scaling remain the basis of comparison.

Regenerate the textures with Python, Pillow and NumPy through `tools/bake_stage04_environments.py`. It expects a verified Cosmic Cliffs publication JPEG and reads the Stage 03 source from the repository. Treat alpha as data when authoring an independent star mask. The source images remain separately available through their attribution record.

## Reproducing the benchmark

Use Godot 4.7.2. The capture opens the existing workbench and seeds Endeavour versus Rustjack with 4702. The original, Stage 03 high-detail, playable and cinematic Tarantula captures keep the same production camera, ships, shields and HUD. The orbit, nebula and belt captures use the same ships and the existing encounter choices. The clean alternative angles read directly from the 3D viewport.

```sh
godot --path . --rendering-method gl_compatibility \
  --script res://tools/capture_developer_workbench.gd -- /tmp/arco-environments-gl --environments
godot --path . --rendering-method mobile --rendering-driver vulkan \
  --script res://tools/capture_developer_workbench.gd -- /tmp/arco-environments-mobile --environments
```

## Native captures

| Arena | Original | High-detail | Playable | Cinematic |
|---|---|---|---|---|
| Tarantula Reach (Mobile) | [Authored sky](cinematic_environments/mobile-reach-original.webp) | [Stage 03](cinematic_environments/mobile-reach-high-detail.webp) | [Stage 04](cinematic_environments/mobile-reach-playable.webp) | [Scenic grade](cinematic_environments/mobile-reach-cinematic.webp) |
| Tarantula Reach (Compatibility) | [Authored sky](cinematic_environments/gl-reach-original.webp) | [Stage 03](cinematic_environments/gl-reach-high-detail.webp) | [Stage 04](cinematic_environments/gl-reach-playable.webp) | [Scenic grade](cinematic_environments/gl-reach-cinematic.webp) |
| Aureline Orbit (Mobile) | [Original](cinematic_environments/mobile-orbit-original.webp) | | [Playable](cinematic_environments/mobile-orbit-playable.webp) | [Cinematic](cinematic_environments/mobile-orbit-cinematic.webp) |
| Iris Veil (Mobile) | [Original](cinematic_environments/mobile-veil-original.webp) | | [Playable](cinematic_environments/mobile-veil-playable.webp) | [Cinematic](cinematic_environments/mobile-veil-cinematic.webp) |
| Umber Belt (Mobile) | [Original](cinematic_environments/mobile-belt-original.webp) | | [Playable](cinematic_environments/mobile-belt-playable.webp) | [Cinematic](cinematic_environments/mobile-belt-cinematic.webp) |

Without the HUD, the close Reach shot shows the nebula framing the ships from above. The wide Orbit shot reveals the planetary limb and thin ring profile. In the telephoto Veil shot the nebula is brighter, while the production composition keeps the ship lanes calmer. [Reach close-up](cinematic_environments/mobile-reach-close.webp) · [Aureline wide](cinematic_environments/mobile-orbit-wide.webp) · [Iris telephoto](cinematic_environments/mobile-veil-telephoto.webp)

Other captures show the belt behind a beam and a Shield impact, the 2K backdrop at the same tactical framing, and the workbench's Environment controls. [Belt beam](cinematic_environments/mobile-belt-beam.webp) · [2K Reach](cinematic_environments/mobile-reach-compact-texture.webp) · [Workbench](cinematic_environments/gl-environment-controls.webp)

## Benchmark performance and limits

The three passes used the same Godot 4.7.2 process per renderer, software Mesa, a 1280 × 395 logical combat viewport at 2× render scale and 32 samples after each look settled. Times are whole-frame wall times in milliseconds.

| Renderer | Stage 03 median / p95 | Stage 04 4K median / p95 | Stage 04 2K median / p95 | 3D draws, all passes |
|---|---:|---:|---:|---:|
| Compatibility · llvmpipe | 137.23 / 177.52 | 152.12 / 178.26 | 147.03 / 179.57 | 65 |
| Mobile Vulkan · llvmpipe | 184.15 / 205.09 | 190.41 / 213.61 | 182.20 / 240.53 | 20 |

Both 4K comparisons used the same updated main-branch lighting and default camera. The 4K median increased by 10.9% on Compatibility and 3.4% on Mobile. The p95 increased by 0.4% and 4.2%, respectively. The 2K variant reduces texture allocation. Its frame times vary across these software-rendered samples, so desktop GPU and physical Android performance still need measurement. Both textures prioritize angular detail near the tactical forward view. The four arenas and their documented viewpoints provide a repeatable reference for evaluating wider shots in Stage 05.
