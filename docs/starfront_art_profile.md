# Starfront art profile

Adjust [starfront_art_profile.tres](../resources/presentation/starfront_art_profile.tres) in the Godot Inspector. The profile is Starfront-only; the battle, Warzone and other map profiles stay separate.

- **Stars:** density, footprint, brightness, and dust size/opacity are independent. If the screen feels busy, shrink the dust before dimming distant stars further.
- **Sky color:** keep the neutral floor dark and concentrate color in the cloud accents. The procedural layer gain is separate from photographed panorama brightness.
- **CC0 nebula banks:** tune the broad backdrop texture separately from the occasional galaxy/nebula photo crop. The seeded palettes use three 512px textures from [Screaming Brain Studios](../third_party/screaming_brain_space/README.md), sampled in the existing sky draw. Set overall gain and the baked-star cap separately from the outer-edge boost, feather variation, and chart-center protection. The broad feather is static and is strongest around the transition, not inside the quiet core. Pin a palette for comparisons.
- **Textured feather:** `nebula_texture_mask` sets how much the existing art opens gaps through the shoulder and brings up the outer banks. `nebula_filament_peak` raises the cap for saturated filaments only; baked white stars keep the original cap. Set mask strength to zero for the previous feathered look. Compare at the same seed, zoom and angle (Kulou at normal and far zoom) and check that routes, white labels and the Homeworld readout stay easy to read.
- **Panorama:** choose the seed-driven licensed mix or pin Nebula/Galaxy for comparison. Foreground protection fades imagery behind the central chart. Quiet skies use one off-axis crop from the existing Willosuna panoramas; two or more generated layers retain their own composition. Reference artwork was used for art direction only, not imported.
- **Planet surfaces:** vary hue, palette mix, noise scale and brightness independently. Worlds can look more different while retaining their family, position, radius and orbit. This does not loosen navigational spacing, regenerate a save, or change which planets are playable.

- **Object separation:** ambient, night-side fill, solid fill, limb highlight, and corona spread/strength are independent. These controls do not touch the star core, planetary size, or encounter clearance.
- **Tactical contrast:** subdued orbit guides give way to a brighter selected guide; faction colors still identify icons while labels use neutral ink. Priority contacts and the Homeworld callout keep stronger contrast. Selection still uses the original anchors and hit regions.

For a matched A/B, use the same Starfront seed, renderer and camera, and start with the opening overview. Also compare a close zoom and a view with the sun offscreen, with the same brightness and the same shafts setting. The hull, route, objective, and HUD should still be distinguishable if the backdrop is colorful. Run `godot --headless --path . --script res://tests/starfront_art_profile_test.gd` for component and seed coverage. The OnePlus remains the reference for practical readability.


## Alternate cutout preview

Turn on **Settings → Graphics & Presentation → Celestial cutout preview** in Starfront. It defaults off and can be flipped during the same visit. In preview, one violet/copper cloud uses shader feathering on the existing CC0 source tile, and a distant moon or gas giant uses a verified transparent PNG. Both material opacities are 100%; individual pixels remain transparent. The directions are fixed to the sky at entry and leave the center clear by composition, without the screen-centered nebula mask on these two layers. The backdrop has no collision, click targets, or save-game fields. Ordinary Starfront is restored when the option is turned off. This is separate from the #291 tuning PR.
