# Endeavour / Crescent playtest

This is an experimental **visual-only** alternate for Endeavour. In the title menu, open Settings and enable **Test Endeavour Crescent (restart)**. Restart the game, then select or continue an Endeavour expedition. Disable the option and restart to compare the original. Desktop development launches may pass `-- --crescent`. The current session is latched so a running expedition never swaps mesh mid-animation. No gameplay values, ship identity or save fields change.

The source GLB is the exact detailed Crescent prototype: neutral hull materials, surface-projected decal and emission atlas, three glowing drives. The runtime adapter batches the imported meshes by material and drive to limit draw calls. The original modular GLB remains editable, while shared mesh resources and instance-local material overrides retain damage and repair behavior. Six muzzle markers, two shield emitters, three propulsion mounts, two unshadowed hangar lights and a resized shield are supplied in the scene. The body is uniformly scaled and centered to fit the existing battle presentation.

This is a first integration, not final ship art or proof of mobile performance. Test window readability, forward and aft cameras, shield contacts, propulsion, launch, hangar/map framing and destruction. The legacy naval texture/ORM surface set is intentionally not applied to Crescent because the UV layout is different.

Original model: `scenes/ships/endeavour.tscn`, unchanged.
Source asset: `assets/spacecraft/crescent/endeavour_crescent_detailed.glb` (496148 bytes, Git blob 761f06d0a3e5c71a53b75eaa2b3c5aea4fafd0ab).
