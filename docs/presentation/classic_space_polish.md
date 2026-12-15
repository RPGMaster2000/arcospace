# Classic space: surgical visual grade

Scope: production normal Deep Space (Tarantula Reach) and Starfront. Inspired
by black space and isolated colourful celestial landmarks in early Star Fox,
and strong directional illumination and deep hull shadows in classic TNG.
No new art assets, scene geometry, gameplay data, camera ownership, save
fields or rendering passes. Other battle modifier and orbital looks retain
their authored profiles.

## Deep Space

The existing packed Tarantula panorama separates clouds (RGB) from stars
(alpha). The profile now uses an angular cloud window and perceptual soft
black point on the cloud channel only, leaving both packed and procedural
stars independent. The window is anchored in world direction and travels
naturally through the existing cinematic compositions. Reduce broad dust and
haze, retain concentrated chroma. The existing Stellar Foundry lighting rig
has a stronger key (3.1 to 3.8), weaker fill (0.95 to 0.34), ambient (0.16 to
0.08), local fill and reflection. Ship emitters, weapon and shield feedback
remain untouched.

## Starfront

Opt-in classic-space grade for Defense maps: near-black background, less
ubiquitous procedural haze, slightly sparser brighter stars and subdued
foreground dust. Existing localized layers and atmospheric panorama caps
retain their positions, seeds, chance, size, normal depth testing and count;
their more concentrated colour is emphasized. A scene-local copy of lighting
calibration reduces ambient and solid fill and strengthens day/night contrast;
the original setting resource, celestial generation and physical star light
are unchanged. Keep map markers and interaction overlays at their existing
brightness and geometry.

## Validation

Existing atmospheric rendering fixture now checks the production map's
opt-in black level and isolated lighting grade in addition to its prior
pixel, occlusion, deterministic save and layout checks. Native GL
Compatibility and Mobile Vulkan evidence and physical Android visual
assessment are pending CI/manual playtest. Initial tuning values should be
reviewed visually; they are not certified final art direction.
