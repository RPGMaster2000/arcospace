# Strategic visual direction

The supplied reference guided color, lighting and hierarchy. Arcospace keeps its existing map layout, navigation and tactical data. In the native comparisons, nearby dust and HUD borders recede, stellar surfaces carry more detail, and Warzone territory reads below the supply lines and contacts.

## Reusable palette

| Role | Starting value | Application |
|---|---|---|
| Space | `#04070B` | Near-black base behind scenery and tactical markings |
| Panel | `#0E1921` | Dark blue-grey surface with a slightly deeper lower edge |
| Edge | `#52788F` | Thin normal panel borders and utility controls |
| Primary text | `#EDF5FA` | Ship values, actions and map labels |
| Secondary text | `#9EB5C7` | Supporting labels and quiet status |
| Interaction | `#70E0F2` | Focus, player locator and selected destination |
| Warning and hostility | `#F2BA73` and `#EF7D7D` | Objectives, threats and other authored warning states |

The opt-in `strategic_skin.tres` uses the existing holographic frame drawing, theme resources, button motion and family colors. Standard screens can adopt the palette through the existing skin argument. Exo 2 handles reading text with the existing glyph fallback. Rajdhani highlights the system identifier and resource values. The compact HUD keeps its established layout and stretch mode.

## Rendering profiles

- **Shared map viewport.** `map_settings.gd` holds the strategic color, ambient fill, orbital and stellar tuning. Both paths use linear tonemapping and keep 2D controls outside the star system's 3D viewport. The map uses the original star position for planet, station and ship lighting. Cooler ambient fill keeps the unlit sides legible. The terrain palette is moderated and atmospheric rims remain star-relative.
- **Background.** A single far-depth draw evaluates a virtual sphere from the render camera, preserving subtle translation parallax. It builds sparse stars and low-frequency nebular structure in display-space colors, then converts for the renderer. Existing localized panoramas, nearby dust and authored environmental phenomena remain separate. The panorama contrast is lower across the center.
- **Stellar light.** The seeded star palette and physical core size stay in use. Map stars get a granular photosphere and compact warm halo through the existing billboard. Mobile Vulkan also uses the existing depth-aware lens compositor at reduced gain. GL Compatibility uses the analytic halo. The existing scattering volume has lower density on both paths. There is no global bloom, film grain, or chromatic effect across the interface.
- **Strategy layers.** Orbit lines are thin and subdued. The player ring, selected body brackets, and keyboard focus use the interaction accent. Hostile and allied colors, objective shapes, capture and engagement readouts retain their meaning. Warzone influence is a low-opacity field beneath existing route geometry. Route tint is reduced. A narrower edge feather keeps the same projected route geometry legible through rotation and zoom on both renderers.

See [native comparisons and measurements](./evidence.md) for the fixed-seed fixtures and the [strategic map contrast pass](./evidence.md#strategic-map-contrast).
