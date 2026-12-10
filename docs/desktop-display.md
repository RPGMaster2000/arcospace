# Desktop presentation profile — first pass

Native Windows/Linux/macOS game launches use the shared responsive UI and existing
renderer, but a desktop-specific root canvas reference. Android, iOS and Web keep
the existing 1280×720 canvas-items/expand behavior. No separate gameplay scenes,
save formats or touch changes.

| Physical desktop window | Logical canvas reference |
| --- | --- |
| 960×540 | legacy 1280×720 |
| 1280×720 | 1600×900 |
| 1600×900 | 1600×900 |
| 1920×1080 | 1920×1080 |
| 2560×1440 | 2560×1440 |
| 3440×1440 | 3440×1440 |
| 3840×2160 | 2560×1440 |

The desktop policy recomputes on window resize. Very small windows retain the
legacy fit, while very high-resolution outputs cap logical height at 1440 to
avoid excessively small UI. At 1080p/1440p, the hangar and map texture sizes
follow the actual display canvas; combat uses a 1.5× 3D render scale rather than
2× on the already enlarged texture. Legacy/mobile combat retains 2×.
Actual GPU load depends on renderer and scene complexity. 4K subviewport
textures are not native in this pass. No renderer migration.

For a legacy comparison, launch the game with the user argument
`-- --legacy-display`. Standalone `--script` regression/capture fixtures retain
their existing resolution ownership unless they explicitly apply the policy.

`tests/desktop_display_test.gd` verifies the policy and real scene viewport
sizes, cards and legacy restoration. It is included in headless and both
rendered suites. The rendered test captures the hangar, map and battle to
`.godot/testlogs/desktop-display/`. Review those captures and manually test
the editor's embedded game window, maximized 1080p/1440p windows, and actual
Android hardware before treating this as a completed desktop design pass.

Future desktop-specific refinements should consider adjustable UI density,
larger-screen battle framing, modal widths, desktop input shortcuts and
graphics settings independently. The first pass does not replace layouts.
