# Desktop presentation profile — balanced density

Native Windows/Linux/macOS use the same responsive UI and authored scenes as
Android/iOS/Web, with a different root canvas reference. Mobile/Web retain
1280×720 canvas-items/expand behavior; small desktop windows retain legacy fit.

The balanced desktop canvas is the midpoint in displayed UI size between the
mobile-style reference and the initial desktop density pass (#185). Fixed-size
controls, cards and typography therefore grow compared with #185, while
remaining smaller than the original mobile-style desktop presentation.

| Physical desktop window | Initial desktop logical canvas | Balanced canvas | Relative UI vs mobile-style |
| --- | --- | --- | --- |
| 960×540 | legacy 1280×720 | legacy 1280×720 | 100% |
| 1280×720 | 1600×900 | 1422×800 | 90% |
| 1600×900 | 1600×900 | 1422×800 | 90% |
| 1920×1080 | 1920×1080 | 1536×864 | 83.3% |
| 2560×1440 | 2560×1440 | 1707×960 | 75% |
| 3440×1440 | 3440×1440 | 2293×960 | 75% |
| 3840×2160 | 2560×1440 | 1707×960 | 75% |

## Combat framing

The resting camera's authored position, rotation and ship poses/sizes are
unchanged. The prior desktop rule enlarged vertical FOV with every extra
logical pixel of height, making the ships look distant. Desktop now matches
the horizontal angular coverage of the Android 1280×395 battle region at
16:9, with additional vertical scenery and extra horizontal coverage on wider
displays. Android retains its original FOV fitting. Existing cinematic
camera paths and restoration of the resting transform remain intact.

## Render density

On desktop the map, hangar and battle compensate for the larger UI via
3D supersampling up to the renderer's 2× limit. Map and hangar target output
pixel density, battle targets 1.5× that density where practical; legacy
render scales are unchanged. The composited SubViewport textures still use
logical coordinates; this is not a native-resolution final texture and
Compatibility may not support the same 3D scaling as Mobile. No renderer
migration. 4K sampling is capped for performance.

Launch with user argument `-- --legacy-display` to compare against the original
presentation. Standalone `--script` fixtures own their sizes unless they
explicitly apply the profile. The desktop regression verifies UI midpoint,
real viewport sizes and scale policies, unchanged camera position/rotation,
reference projected ship centers and complete shield visibility. Captures
are written to `.godot/testlogs/desktop-display/` with both desktop and legacy
battle views. Visual judgment and real hardware performance still need a
playtest.
