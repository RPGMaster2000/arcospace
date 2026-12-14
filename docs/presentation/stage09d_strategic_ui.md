# Stage 09D · Strategic UI convergence

The Starfront overview now uses the battle HUD’s Exo 2 identity and command faces, Barlow Semi Condensed supporting text, resource glyphs, hull meter and state colors, chamfered actions, and spatial leader lines. Local captures and focused regressions used main at `1761ca5`, which includes merged PR #210. The review branch also integrates PR #211 at `545da7c`. Both glyph changes are present in the shared script, and GitHub CI covers the combined branch.

## Production changes

- The system name, number, and faction sit over an open Materials, Energy, Crew, and Salvage row. Reserve and production readouts retain the existing starting values, signed adjustments, and effective income. The individual readouts still open their detailed explanations.
- FTL and Command Center use shared tactical action styling. FTL uses the existing authoritative availability and navigation guard. A short reveal marks an available jump when UI motion is enabled. Reference, settings, zoom, and system status retain their existing handlers and hit areas.
- The objective and pressure readouts lead the bottom-left group. Pressure retains the previous presentation thresholds at 50% and 80% of maximum. The ship group uses the battle Hull meter with plating and condition colors, a Shields glyph, and purple EMP status.
- Homeworld integrity has a shared segmented meter and a leader line to its projected limb. The label prefers nearby space and retains its placement through small camera changes. The placement excludes HUD regions, inspection, and construction controls. Defenses opens the existing turret installation flow.
- Resting tactical markers use compact corner brackets and category glyphs. Focus and selection reveal the name. The mothership retains its priority label when visible. World models, hit tests, touch confirmation, long-press inspection, and target eligibility use the existing paths.
- The Starfront encounter briefing, PoI heading and actions, and turret dialog use the shared tactical styles. The overview keeps the upper center open. System introduction titles remain transient.

The original battle reference and the Endeavour–Marauder battle reference supplied during review informed the slash, numeric emphasis, semantic colors, and anchored telemetry. The second strategic render could not be located in the shared Drive folder or current attachments. The strategic composition follows the written description of that reference. Planetary assets, orbit paths, environment lighting, ship models, and strategic state are the existing production implementations.

## Reproducing the evidence

```sh
godot --path . --rendering-method gl_compatibility \
  --script res://tools/capture_stage09d.gd -- /tmp/stage09d-compatibility --extended
godot --path . --rendering-method mobile \
  --script res://tools/capture_stage09d.gd -- /tmp/stage09d-mobile --extended
```

The probe opens the production expedition with seed 19, cinematics skipped, and Reduced Motion. The range of captures includes 1280 × 720, 1536 × 717, 960 × 540, 800 × 450, and 686 × 384 under the shipping stretch configuration. The extended fixture exercises inspection, travel, the turret dialog, pressure, and FTL readiness. Its isolated high-pressure and completion states are for visual review. The combat frame follows entry through the production encounter action.

## Native comparisons

| Production state | Main | Stage 09D |
|---|---|---|
| Strategic overview, 1280 × 720 | [Before](stage09d_evidence/gl_compatibility/before/starfront-1280x720.webp) | [After](stage09d_evidence/gl_compatibility/after/starfront-1280x720.webp) |
| Strategic overview, 1536 × 717 | [Before](stage09d_evidence/gl_compatibility/before/starfront-1536x717.webp) | [After](stage09d_evidence/gl_compatibility/after/starfront-1536x717.webp) |
| Compact landscape, 686 × 384 | [Before](stage09d_evidence/gl_compatibility/before/starfront-686x384.webp) | [After](stage09d_evidence/gl_compatibility/after/starfront-686x384.webp) |
| Homeworld defense inspection | [Before](stage09d_evidence/gl_compatibility/before/homeworld-details-1280x720.webp) | [After](stage09d_evidence/gl_compatibility/after/homeworld-details-1280x720.webp) |
| Selected enemy contact | [Before](stage09d_evidence/gl_compatibility/before/contact-1280x720.webp) | [After](stage09d_evidence/gl_compatibility/after/contact-1280x720.webp) |
| Incoming enemy inspection | [Before](stage09d_evidence/gl_compatibility/before/enemy-briefing-1280x720.webp) | [After](stage09d_evidence/gl_compatibility/after/enemy-briefing-1280x720.webp) |
| PoI inspection | [Before](stage09d_evidence/gl_compatibility/before/poi-inspection-1280x720.webp) | [After](stage09d_evidence/gl_compatibility/after/poi-inspection-1280x720.webp) |
| Strategic travel | [Before](stage09d_evidence/gl_compatibility/before/travel-1280x720.webp) | [After](stage09d_evidence/gl_compatibility/after/travel-1280x720.webp) |
| Increased pressure | [Before](stage09d_evidence/gl_compatibility/before/pressure-1280x720.webp) | [After](stage09d_evidence/gl_compatibility/after/pressure-1280x720.webp) |
| Turret construction | [Before](stage09d_evidence/gl_compatibility/before/defenses-1280x720.webp) | [After](stage09d_evidence/gl_compatibility/after/defenses-1280x720.webp) |
| Encounter briefing | [Before](stage09d_evidence/gl_compatibility/before/encounter-1280x720.webp) | [After](stage09d_evidence/gl_compatibility/after/encounter-1280x720.webp) |
| FTL ready | [Before](stage09d_evidence/gl_compatibility/before/ftl-ready-1280x720.webp) | [After](stage09d_evidence/gl_compatibility/after/ftl-ready-1280x720.webp) |
| Production battle HUD | [Before](stage09d_evidence/gl_compatibility/before/battle-1280x720.webp) | [After](stage09d_evidence/gl_compatibility/after/battle-1280x720.webp) |

The [Mobile Vulkan captures](stage09d_evidence/mobile/after/) and the [686 × 384 compact baseline](stage09d_evidence/mobile/before/starfront-686x384.webp) are available alongside the Compatibility comparisons.

## Verification and follow-up

The new regression checks identity typography, family accents, starting reserves and production, marker focus, selection and hit area, counter bounds, edge-group separation, Homeworld integrity, the Defenses hit area, the locked and available FTL states, and idle save parity. The pressure and enemy marker tests now assert the visible pressure readout and focused marker identity.

Godot 4.7.2 headless runs passed the new convergence test and the Starfront presentation, inspection, touch, pressure/turret, persistence, and interception tests. The convergence test also passed natively on GL Compatibility and Mobile Vulkan. The Mobile Vulkan run reported two leaked ObjectDB instances at shutdown. Some headless runs reported shutdown warnings as well. The full GitHub regression matrix and export checks run on the draft pull request.

The interface reuses the map viewport, existing lighting, and existing marker nodes. Marker paths are built when each tag is configured. The idle map had 176 visible viewport draws under GL Compatibility and 90 under Mobile Vulkan at 1280 × 720 both before and after the change. Mesa software rendering showed variable frame times across passes and does not establish a frame-time change or physical Android performance.

Use `Holo.tactical_action`, `Typography`, `SystemGlyph`, and the spatial callout helpers to extend the design to Warzone. Its mission and lattice displays have their own distinct information requirements. Compact landscape evidence comes from native Linux viewport simulation. Physical Android, cutouts, and controller ergonomics remain to be checked on hardware.
