# Experimental highlight glow

Unlock Settings → Developer Access, then opt in through Experimental battle glow. Default is off. The control is hidden when developer access is locked; the explicitly saved glow preference persists for subsequent playtests. Profile-driven 3D battlefields use the native Environment glow pass; the separate 2D HUD is not included. Android and Compact use a narrower/lower-intensity treatment. Other arenas retain their existing look. Presentation Lab → Stage & Audio → Lighting exposes Full/Compact, intensity and threshold for local auditions.

This is luminance selection, not an emissive-object mask: bright planets, hull reflections or backgrounds may also contribute. Broad bloom is zero. Mobile uses a lower threshold than Forward+ because its HDR range is limited; Compatibility uses its own native glow algorithm. No global tonemap changes, additional dynamic lights, geometry, viewports or emission retuning. Existing engine and shield emitter materials are unchanged for this first A/B experiment.

## Validation

Compare glow off/on at identical camera, resolution, quality and encounter state. Use a dark arena and Aureline Orbit to check engine idle, shield sweeps, impacts and the separate HUD. The Stage 10 production slice includes alternating off/on native samples and scene-local audition controls. Glow remains opt-in. The workbench regression checks scene-local state, Full/Compact and disable behavior. [Stage 10 captures and measurements](presentation_cohesion.md#performance-and-quality)
