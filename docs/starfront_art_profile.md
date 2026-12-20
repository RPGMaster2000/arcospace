# Starfront art profile

Adjust [starfront_art_profile.tres](../resources/presentation/starfront_art_profile.tres) in the Godot Inspector. The profile is Starfront-only; the battle, Warzone and other map profiles stay separate.

- **Stars:** density, footprint, brightness, and dust size/opacity are independent. If the screen feels busy, shrink the dust before dimming distant stars further.
- **Sky color:** keep the neutral floor dark and concentrate color in the cloud accents. The procedural layer gain is separate from photographed panorama brightness.
- **CC0 nebula banks:** tune the broad backdrop texture separately from the occasional galaxy/nebula photo crop. The seeded palettes use three 1024×1024 textures from [Screaming Brain Studios](../third_party/screaming_brain_space/README.md), sampled in the existing sky draw. Set overall gain and the baked-star cap separately from the outer-edge boost, feather variation, and chart-center protection. The broad feather is static and is strongest around the transition, not inside the quiet core. Pin a palette for comparisons.
- **Nebula source contrast:** the usual look uses source exposure, black point and filament highlights. Disable the punctuated mode only to compare the #291 chart feather; the higher blanket coverage from #293 is not used.
- **Panorama:** choose the seed-driven licensed mix or pin Nebula/Galaxy for comparison. Foreground protection fades imagery behind the central chart. Quiet skies use one off-axis crop from the existing Willosuna panoramas; two or more generated layers retain their own composition. Reference artwork was used for art direction only, not imported.
- **Planet surfaces:** vary hue, palette mix, noise scale and brightness independently. Worlds can look more different while retaining their family, position, radius and orbit. This does not loosen navigational spacing, regenerate a save, or change which planets are playable.

- **Object separation:** ambient, night-side fill, solid fill, limb highlight, and corona spread/strength are independent. These controls do not touch the star core, planetary size, or encounter clearance.
- **Tactical contrast:** subdued orbit guides give way to a brighter selected guide; faction colors still identify icons while labels use neutral ink. Priority contacts and the Homeworld callout keep stronger contrast. Selection still uses the original anchors and hit regions.

For a matched A/B, use the same Starfront seed, renderer and camera, and start with the opening overview. Also compare a close zoom and a view with the sun offscreen, with the same brightness and the same shafts setting. The hull, route, objective, and HUD should still be distinguishable if the backdrop is colorful. Run `godot --headless --path . --script res://tests/starfront_art_profile_test.gd` for component and seed coverage. The OnePlus remains the reference for practical readability.


## Alternate cutout preview

Turn on **Settings → Graphics & Presentation → Celestial cutout preview** in Starfront. It defaults off and can be flipped during the same visit. In preview, one violet/copper cloud uses shader feathering on the existing CC0 source tile, and a distant moon or gas giant uses a verified transparent PNG. Both material opacities are 100%; individual pixels remain transparent. The directions are fixed to the sky at entry and leave the center clear by composition, without the screen-centered nebula mask on these two layers. The backdrop has no collision, click targets, or save-game fields. Ordinary Starfront is restored when the option is turned off. This is separate from the #291 tuning PR.

## Cinematic Grade Lab

Open **Settings → Cinematic Grade Lab** with Developer Access enabled. On desktop
**F8** opens/closes it; for in-game touch access in other scenes, enable **Show Grade
shortcut in every scene** and save. This is a docked, paused preview: there is no
fullscreen darkening behind the controls.

- **Primary:** post-tone exposure, contrast and pivot, saturation, warmth/tint,
  black point, highlight roll-off and amount. Lift, Gamma and Gain each have a
  master control plus independent red, green and blue controls.
- **Sky:** independent nebula exposure, black point, filament brightness and star
  brightness. These controls affect only the standard Starfront sky; the separate
  celestial cutout preview remains a separate option.
- **Original** temporarily bypasses the grade. **Reset** neutralizes the current
  controls; **Save** persists your active preset and shortcut locally. Four slots
  are stored separately and can be selected in any scene; they do not automatically
  switch on scene entry. **Copy/Paste grade** exchanges bounded versioned JSON.
- **Capture A/B** hides the drawer and saves native PNGs of the paused scene to
  `user://grade_captures`. These are local app-data files. Include the same seed,
  angle, zoom and render backend when comparing screenshots.

The custom grade is opt-in. It uses the engine's native 3D color adjustment with a
1024-sample per-channel SDR curve, not a grey overlay, an extra 3D view, or a stack
of screen passes. The active preset follows 3D environments including the Starfront
map, hangar, battle, planetary scenes and independent PoI viewports; 2D artwork,
HUD, menus and dialogue are not graded. Playtest lock and A/B restore the scene's
original engine properties. This is a trim above the authored look: existing
battlefield presets, glow and motion options remain separate.

### Default sky direction

The older #291 textured-bank settings remain available for isolated comparisons
(`nebula_punctuated = false`); the normal mode instead shapes the existing source
by its own exposure, black point and highlight contrast. Soft color remains in a
few filaments and large areas stay close to black; no screen oval in this mode.
Stars are analytic, pixel-antialiased cores with rare bright points; they are
evaluated at the actual 3D viewport resolution, not baked into a sky texture.
No reference artwork was added to the repository.

### System color identities

Starfront selects a cosmetic palette with its seeded nebula bank. Belel uses
blue shadows and strands against warm stellar light; Capella uses violet shadows
and emerald strands. Other names keep the seeded blue, violet/copper or
violet/emerald mix. A manual bank selection takes priority. Color is in the
clouds, filaments and a subtle local object fill, not a tint over the whole view.
Tactical icons, the near-black sky floor, and the sun texture are unchanged.
The optional Grade Lab still applies only when you enable it.

Bright, nearly neutral centers baked into the nebula photos use a separate
luminance shoulder. That prevents the chroma-based filament boost from turning
their colored halos into rings with black centers. The boost still leaves dim
gray sky near black. Rendered CI exports 1920×864 opening overviews for Belel
and Capella on both map renderers.
