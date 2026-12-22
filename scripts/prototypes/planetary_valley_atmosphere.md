# Procedural-valley atmosphere preview
- Uses the existing QZForge CC0 weather-flake shader and noise texture (see
  third_party/combat_vfx/qzforge/README.md and the shader attribution).
- The bounded mist-sheet shader uses the same licensed noise asset and
  soft-edge treatment; it has no depth/screen texture copies, dynamic lights,
  or volumetric fog. Terrain depth testing occludes it.
- Morning, midday and dusk are cosmetic seed choices. The Developer Testing
  valley scene's LIGHT button cycles them without rebuilding or mutating the
  combat state. Ordinary Planetary Assault and its save model are unchanged.
- Reduced Motion freezes the mist and turns off local particles; Battle VFX
  Off hides both. Basic distance fog remains.
