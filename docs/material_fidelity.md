# Stage 03 material and fidelity benchmark

Tarantula Reach combines a warm stellar key, cooler shadow fill, and a high-resolution photograph of the Tarantula Nebula. Endeavour keeps its mesh, naval-gray plates, blue paint, and original signage. Its paint, dark recesses, scuffed edges, and engine emitters now respond differently to light. Rustjack retains its original orange hull and block-built silhouette, with staggered salvage plates, inset vents, exposed ribs, and amber engine apertures.

## Baseline and production scope

Endeavour already had a 2048 × 2048 albedo atlas and model UVs. The same metallic and roughness values covered the painted hull and wing assemblies. Rustjack had material colors and simple box geometry with little variation across its hull faces. The Stage 02 reflection rig could give these materials stronger highlights, but it had limited surface variation to reveal.

The original Deep Space panorama already measured 4096 × 2048. A 56° horizontal field samples about 637 source texels across a 1280-pixel frame, and the original source has soft stars and clouds. The new 4096 × 2048 panorama allocates more texels to the forward angles. Its sky-wide and high-detail regions are composited offline, so the existing skysphere still reads one texture per pixel and writes background depth behind transparent combat effects. The nebula direction stays fixed during cockpit, rear-quarter, and cinematic camera motion. The world lighting continues to sample the separately authored Studio Small 04 radiance map.

Production Deep Space uses the Stellar Foundry lighting and Tarantula Reach backdrop. The new ship material sets are attached to Endeavour and Rustjack and activate in that arena and in the playground. Other ships use their current material assignments. The orbital and hazard arenas keep their authored appearances. Meshes, ship colors, model sizes, Shield fitting, camera framing, and combat simulation follow the existing owners.

## Reusing the material library

The library uses Godot `ORMMaterial3D` for painted armour, salvage plates, exposed steel, and industrial panels. Its packed texture stores AO in red, roughness in green, and metalness in blue. Mipmapped OpenGL normal maps supply relief. The atlas-based Endeavour material follows its authored UVs. The Rustjack armour and structural steel use object-local triplanar projection to retain detail on legacy box geometry. Emissive technology uses `StandardMaterial3D` with an emitter texture. Shared textures use Godot VRAM compression with desktop and ETC2 payloads.

Author a `surface_set.gd` resource with mesh paths relative to a chosen `Node3D` and `BaseMaterial3D` templates for those slots. Create `surface_binding.gd` with that root and call `apply(profile)`. It creates independent material instances, preserves each mesh's installed effect pass, and shares the immutable texture assets. Call `apply(null)` to restore the prior assignments. A spacecraft can declare its authored set through `surface_set_path`, which is loaded when the active presentation selects it. Stations and hangars can use the binding directly without ship or game state.

Ship3D continues to own the current hull tint, flashes, damage-pass parameters, repair, and engine animation. The new material family supplies only the base response and emission masks. Its original Shield shader and permanent silhouette overlay still belong to their existing components.

A backdrop profile supplies a panorama, intensity, orientation, and optional angular-to-image spans. Equal spans preserve ordinary equirectangular sampling. Use the same spans in the offline bake and profile to concentrate resolution within a chosen view. Pass an existing skysphere using `battle_space_sky.gdshader` to `backdrop_binding.gd`. The previous material is restored by passing `null`. This preserves the scene's world-ray orientation and lets a future scene supply its own camera and backdrop without depending on an expedition.

## Presentation Lab

Open **Settings → Developer Access → Presentation Lab → Stage & Audio**. Use **Surfaces** to switch between original materials, ship finishes, individual family previews, and available backdrops. The player/enemy selector determines the edited hull. Parameters include metalness, roughness, normal strength, emission energy, and emission color. The first roughness or metalness edit uses a temporary Godot StandardMaterial3D with the same packed channels. This makes those controls affect the visible finish while production uses one ORM sample. Reset clears material and backdrop edits. The Lighting tab retains Original, Stage 02 Deep Space, Stellar Foundry, and Cold Orbit.

The Stage tab provides three-quarter detail, rear quarter, low approach, telephoto, and confrontation views. Preview edits survive the lab's scene rebuild and destruction cleanup. Selecting a different material preset restores that preset's authored values. Applying a finish to a UV atlas uses the atlas it was authored for. The triplanar presets can also be auditioned on geometry with no atlas.

## Assets and provenance

- Endeavour's generated color, normal, packed material, and emission maps derive from its existing Quaternius Insurgent atlas. The color grade preserves its authored islands and markings. The data maps distinguish paint, wear, structural metal, and dark recesses. [Quaternius provenance and CC0 license](../third_party/quaternius_endeavour/README.md)
- The Rustjack plate patterns, fasteners, vents, and emission masks are authored procedurally with a fixed authoring seed. The structural material uses selected ambientCG maps. The published 1K archive matched the Drive catalog checksum and passed every member's CRC check. The runtime keeps only the three required 512 × 512 texture outputs. [ambientCG asset record](../third_party/ambientcg/metalplates017a/README.md)
- Tarantula Nebula (NIRCam Image), credit NASA, ESA, CSA, and STScI, CC BY 4.0. ARCOspace graded and sharpened the 4000-pixel publication image, then projected it into the wider panorama over the existing Willosuna starfield. [Original and source credit](https://esawebb.org/images/weic2212a/) · [Shipped attribution](../third_party/esa_webb/ATTRIBUTION.txt)
- The existing original galaxy, Rose Nebula comparison, and reflection panoramas retain their recorded licenses. [Backdrop sources](../third_party/willosuna_space/LICENSE.txt) · [Poly Haven HDRI provenance](../third_party/poly_haven/lighting/README.md)

`tools/bake_stage03_assets.py` regenerates the runtime assets with Pillow and NumPy from the original atlas, the verified Metal Plates 017 A archive, and the ESA/Webb publication JPEG. These tools run during asset authoring. The game loads the baked textures.

## Reproduce the benchmark

Use Godot 4.7.2. The existing capture uses Endeavour versus Rustjack, Deep Space, seed 4702. The production board retains its camera and HUD. The detailed playground uses a fixed camera and unshielded ships. The same process applies each of the five presentations without changing state between captures.

```sh
godot --path . --rendering-method gl_compatibility \
  --script res://tools/capture_developer_workbench.gd -- /tmp/arco-fidelity-gl --fidelity
godot --path . --rendering-method mobile --rendering-driver vulkan \
  --script res://tools/capture_developer_workbench.gd -- /tmp/arco-fidelity-mobile --fidelity
```

## Matched native captures

All captures use Godot 4.7.2 at 1280 × 720. The combat fixture retains live Shields and the full HUD. The detailed frame removes the Shield presentation and fixes the same close camera across all five stages. Tarantula Reach imagery credit NASA, ESA, CSA, and STScI. [Image and credit](https://esawebb.org/images/weic2212a/)

| Variant | Compatibility combat | Compatibility detail | Mobile Vulkan combat | Mobile Vulkan detail |
|---|---|---|---|---|
| 01 Original | [HUD](material_fidelity/gl-01-original-battle.webp) | [Endeavour](material_fidelity/gl-01-original-endeavour.webp) | [HUD](material_fidelity/mobile-01-original-battle.webp) | [Endeavour](material_fidelity/mobile-01-original-endeavour.webp) |
| 02 Stage 02 lighting | [HUD](material_fidelity/gl-02-lighting-battle.webp) | [Endeavour](material_fidelity/gl-02-lighting-endeavour.webp) | [HUD](material_fidelity/mobile-02-lighting-battle.webp) | [Endeavour](material_fidelity/mobile-02-lighting-endeavour.webp) |
| 03 PBR materials, same lighting | [HUD](material_fidelity/gl-03-materials-battle.webp) | [Endeavour](material_fidelity/gl-03-materials-endeavour.webp) | [HUD](material_fidelity/mobile-03-materials-battle.webp) | [Endeavour](material_fidelity/mobile-03-materials-endeavour.webp) |
| 04 PBR and Stellar Foundry lighting | [HUD](material_fidelity/gl-04-recalibrated-battle.webp) | [Endeavour](material_fidelity/gl-04-recalibrated-endeavour.webp) | [HUD](material_fidelity/mobile-04-recalibrated-battle.webp) | [Endeavour](material_fidelity/mobile-04-recalibrated-endeavour.webp) |
| 05 Combined, with Tarantula Reach | [HUD](material_fidelity/gl-05-combined-battle.webp) | [Endeavour](material_fidelity/gl-05-combined-endeavour.webp) | [HUD](material_fidelity/mobile-05-combined-battle.webp) | [Endeavour](material_fidelity/mobile-05-combined-endeavour.webp) |

Additional native views show the same profiles from different viewpoints. [Rustjack close-up](material_fidelity/mobile-rustjack.webp) · [Endeavour rear quarter](material_fidelity/mobile-rear-quarter.webp) · [Low angle](material_fidelity/mobile-low-angle.webp) · [Telephoto](material_fidelity/mobile-telephoto.webp) · [Confrontation](material_fidelity/mobile-confrontation.webp) · [Beam](material_fidelity/mobile-05-beam.webp) · [Surfaces tab](material_fidelity/mobile-surfaces-tab.webp)

## Rendering observations

Godot sampled 32 warmed frames per pass on Mesa llvmpipe with the same 1280 × 395 battle viewport and 2× render scale. The table reports frame intervals and Godot’s viewport counters. The Stage 02 and materials-only passes use the same arena and lighting.

| Backend and configuration | Median frame | Frame p95 | Viewport CPU | Viewport GPU | Visible draws |
|---|---:|---:|---:|---:|---:|
| Compatibility · Stage 02 | 118.15 ms | 143.64 ms | 66.54 ms | 66.52 ms | 65 |
| Compatibility · PBR materials | 124.09 ms | 166.25 ms | 73.97 ms | 73.97 ms | 65 |
| Compatibility · Combined | 129.41 ms | 159.00 ms | 84.77 ms | 85.08 ms | 65 |
| Compatibility · Key shadows | 167.10 ms | 197.83 ms | 100.74 ms | 101.01 ms | 86 |
| Mobile Vulkan · Stage 02 | 148.68 ms | 192.98 ms | 0.22 ms | 90.04 ms | 20 |
| Mobile Vulkan · PBR materials | 157.11 ms | 193.68 ms | 0.23 ms | 100.39 ms | 20 |
| Mobile Vulkan · Combined | 185.39 ms | 203.75 ms | 0.22 ms | 112.73 ms | 20 |
| Mobile Vulkan · Key shadows | 199.27 ms | 228.27 ms | 0.29 ms | 151.84 ms | 20 |
| Mobile Vulkan · Glow | 189.12 ms | 234.25 ms | 0.27 ms | 146.88 ms | 20 |

The final one-sample panorama reduced the cost of the layered prototype. The combined profile kept the same visible draw count as Stage 02 on both backends. Compatibility took about 10% longer at the median in this run. Mobile Vulkan took about 25% longer at the median in this run. These measurements describe Cloud software rendering. Physical Android performance remains unmeasured.

Shadow and glow auditions showed a larger renderer cost than their benefit at the production camera distance. The default profile keeps both off and uses the existing local emission, shield, and ship-rim effects. [Compatibility shadow](material_fidelity/gl-shadow-audition.webp) · [Mobile shadow](material_fidelity/mobile-shadow-audition.webp) · [Mobile glow](material_fidelity/mobile-glow-audition.webp)

## Stage 04 handoff

Compare future backdrops with the same fixture and record both full-HUD and wide camera views. The directional panorama works for large nebula features. Nearer planets, rings, and debris can retain their own scene geometry for parallax. Measure the profile on a physical Android device at shipping resolution before tuning the next quality tier.

The angular allocation favors the benchmark's forward view. Stars on the opposite side of the arena have a softer appearance in very wide rear-quarter shots. The adjacent profiles retain their original world orientation. Additional ship conversions and a general camera library remain outside this benchmark.
