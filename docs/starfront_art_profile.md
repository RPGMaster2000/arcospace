# Starfront art profile

Adjust [starfront_art_profile.tres](../resources/presentation/starfront_art_profile.tres) in the Godot Inspector. The profile is Starfront-only; the battle, Warzone and other map profiles stay separate.

- **Stars:** density, footprint, brightness, and dust size/opacity are independent. If the screen feels busy, shrink the dust before dimming distant stars further.
- **Sky color:** keep the neutral floor dark and concentrate color in the cloud accents. The procedural layer gain is separate from photographed panorama brightness.
- **Panorama:** choose the seed-driven licensed mix or pin Nebula/Galaxy for comparison. Foreground protection fades imagery behind the central chart. Quiet skies use one off-axis crop from the existing Willosuna panoramas; two or more generated layers retain their own composition. Reference artwork was used for art direction only, not imported.
- **Planet surfaces:** vary hue, palette mix, noise scale and brightness independently. Worlds can look more different while retaining their family, position, radius and orbit. This does not loosen navigational spacing, regenerate a save, or change which planets are playable.

For a matched A/B, use the same Starfront seed, renderer and camera, and start with the opening overview. Also compare a close zoom and a view with the sun offscreen, with the same brightness and the same shafts setting. The hull, route, objective, and HUD should still be distinguishable if the backdrop is colorful. Run `godot --headless --path . --script res://tests/starfront_art_profile_test.gd` for component and seed coverage. The OnePlus remains the reference for practical readability.
