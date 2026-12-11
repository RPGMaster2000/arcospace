# Stage 02 cinematic lighting

The original Deep Space arena used a cool key, a cool secondary directional
light, and ambient energy of 0.68. Combat also added a shadowless fill to
each ship's hull layer. Those ship fills helped the surface stay readable in
close-ups. Together with the ambient fill, they could soften the difference
between illuminated and shadowed faces. The permanent rim overlay, engine
emission, and existing effect lamps remain available in the new look.

## Applying a profile

`scripts/presentation/lighting/light_profile.gd` holds the editable resource.
Mount `light_rig.gd` with a WorldEnvironment and directional key and fill
nodes, all from the scene you want to light.

```gdscript
const Lighting = preload("res://scripts/presentation/lighting/light_rig.gd")
const DeepSpace = preload("res://resources/presentation/lighting/deep_space.tres")

var rig = Lighting.new(world_environment, star_key, cool_fill)
rig.apply(DeepSpace)
var saved_look: Dictionary = rig.capture()
# Apply a temporary look.
rig.restore(saved_look)
```

Profile rotations are relative to the supplied light nodes' parents. An
orbital scene can derive a star-facing direction from its own presentation
data. The rig does not read expedition state, move the camera, construct
geometry, or run a frame update. The caller owns any temporary local emission
and cinematic transitions.

The rig owns its Environment, Sky, and sky material. Snapshots store the sky
settings without constructing another radiance map. The rig reuses its Sky
when switching panoramas. Source textures and profile resources are shared
authoring inputs. Runtime edits affect only the mounted world. A visible
authored sky stays in place for scenes using a sky background. With a clear-color or fixed-color
background, the panorama can supply specular reflections while the existing
visible backdrop and explicit ambient color remain independent. Passing a null
panorama or zero reflection energy disables that source. No reflection probe
needs to render the scene.

The production adapter applies Deep Space to `battlefield_3d.tscn`. Planetary
orbit and modifier arenas keep their authored lights. The adapter adjusts the
existing shadowless ship fills for the profile and can restore the scene's
original values. It rejects a profile change while the cinematic director owns
the view. Approved cinematics still use their authored transforms, timing,
engine illumination and cleanup.

## Workbench

Open **Settings → Developer Testing → Presentation Lab → Stage & Audio →
Lighting**. Choose the original authored look, Deep Space, or the cooler Cold
Orbit example. Preview Studio Small 04, Studio Small 06, Ferndale Studio 04,
or reflections off. The workbench exposes orientation, color and energy for
the key and fill, ambient color and energy, reflection gain and yaw, exposure,
and optional key shadows. Mobile exposes the HDR tonemap and glow controls.
The Compatibility profile uses the linear fallback and disables preview glow.
Production glow stays off on both renderers.

**Reset stage** resets the preview geometry and viewing angle while preserving
your lighting edits. **Restore original lighting** resets the light and
environment overrides. Ship swaps and destruction cancellation retain the
edited look.

## Reproducing the comparison

Use the Stage 01 Endeavour–Rustjack fixture in Deep Space, seed 4702. The
capture runs the original and revised profile at each fixed camera position
in the same process, with identical ship state and the production combat
HUD. It also records close unshielded spacecraft, a shielded isolated view,
and a production beam cue at a fixed point in its timeline.

```sh
godot --path . --rendering-method gl_compatibility \
  --script res://tools/capture_developer_workbench.gd -- /tmp/arco-light-gl --lighting --candidates
godot --path . --rendering-method mobile --rendering-driver vulkan \
  --script res://tools/capture_developer_workbench.gd -- /tmp/arco-light-mobile --lighting --candidates
```

[HDRI provenance and processing](../third_party/poly_haven/lighting/README.md)

## Native comparisons

Godot 4.7.2 rendered each pair at 1280 × 720 with the draw order, camera,
ship transforms and gameplay state held constant. The combat and beam pairs
use the production board. The other pairs use the independent playground.

| View | Compatibility before | Compatibility after | Mobile Vulkan before | Mobile Vulkan after |
|---|---|---|---|---|
| Combat and HUD | [Before](cinematic_lighting/gl-before-combat.webp) | [After](cinematic_lighting/gl-after-combat.webp) | [Before](cinematic_lighting/mobile-before-combat.webp) | [After](cinematic_lighting/mobile-after-combat.webp) |
| Isolated ships with Shields | [Before](cinematic_lighting/gl-before-stage.webp) | [After](cinematic_lighting/gl-after-stage.webp) | [Before](cinematic_lighting/mobile-before-stage.webp) | [After](cinematic_lighting/mobile-after-stage.webp) |
| Unshielded Endeavour detail | [Before](cinematic_lighting/gl-before-close.webp) | [After](cinematic_lighting/gl-after-close.webp) | [Before](cinematic_lighting/mobile-before-close.webp) | [After](cinematic_lighting/mobile-after-close.webp) |
| Beam and impact | [Before](cinematic_lighting/gl-before-beam.webp) | [After](cinematic_lighting/gl-after-beam.webp) | [Before](cinematic_lighting/mobile-before-beam.webp) | [After](cinematic_lighting/mobile-after-beam.webp) |

| Lighting audition | Compatibility | Mobile Vulkan |
|---|---|---|
| Studio Small 04 | [Capture](cinematic_lighting/gl-after-close.webp) | [Capture](cinematic_lighting/mobile-after-close.webp) |
| Studio Small 06 | [Capture](cinematic_lighting/gl-studio_small_06_256.webp) | [Capture](cinematic_lighting/mobile-studio_small_06_256.webp) |
| Ferndale Studio 04 | [Capture](cinematic_lighting/gl-ferndale_studio_04_256.webp) | [Capture](cinematic_lighting/mobile-ferndale_studio_04_256.webp) |
| Studio Small 04 with key shadows | [Capture](cinematic_lighting/gl-key-shadows.webp) | [Capture](cinematic_lighting/mobile-key-shadows.webp) |
| Lighting tab | [Capture](cinematic_lighting/gl-lighting-controls.webp) | [Capture](cinematic_lighting/mobile-lighting-controls.webp) |

Studio Small 04 gives existing Endeavour materials a broad, restrained specular
lift. The auditions hold energy and yaw fixed. The maps mostly vary highlight
strength across small areas of the hull at the current roughness. The warm
key accounts for most of the visible change. The cool fill retains definition
around the blue markings and shadowed edges. The shadow audition made a few
recesses more legible, with different results on the two backends. The
shipping profile leaves shadow maps off to keep the shared look and draw count.

## Rendering observations

Each pass sampled 32 consecutive frames after warm-up with Mesa llvmpipe.
The battle viewport was 1280 × 395 with the same 2× 3D render scale in
both passes. GPU columns report Godot's viewport counter on the software
backend.

| Renderer | Frame median, original → Deep Space | Frame p95 | Viewport CPU median | Viewport GPU median | Visible draws |
|---|---:|---:|---:|---:|---:|
| Compatibility | 121.23 → 119.49 ms | 169.09 → 155.09 ms | 70.36 → 69.55 ms | 67.78 → 69.52 ms | 65 → 65 |
| Mobile Vulkan | 155.90 → 172.93 ms | 178.86 → 186.91 ms | 0.23 → 0.24 ms | 91.52 → 100.36 ms | 20 → 20 |

Mobile software rendering took about 11% longer at the median in this run and
19% longer in a repeat. Compatibility draw counts and median frame times stayed
in the same range. Deep Space uses a 64-pixel static radiance cube and the
existing light count. The profile keeps directional shadow maps and reflection
probes off. Sample a physical Android device to measure the cost of the
reflection lookup and tonemapping at its shipping render scale.

## Stage 03 handoff

Use the unshielded close-up to calibrate metalness and roughness against the
same key, exposure and reflection gain. Check reflective high-metalness surfaces
with the HDRI auditions before changing global illumination. The existing
Rustjack materials give a useful baseline for how much geometry reads with
flat albedo. Ship-specific PBR authoring and lighting adoption in other arenas
remain later work.
