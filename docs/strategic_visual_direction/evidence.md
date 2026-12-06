# Native visual comparisons

Godot 4.7.2 rendered these images at native **686 × 384** and **1280 × 720** with the shipping stretch configuration. The baseline is main at `e878d48`. Both versions use seed 19, the same overview framing and the normal expedition scene. The capture fixture starts in **Starfront Defense** at Seginus and stages completion to reach **Warzone** in The Obsidian Divide. Selected-destination examples apply the existing marker selection directly for inspection. Each render checks that the saved expedition state stays identical over 48 idle frames.

## Starfront Defense at 1280 × 720 on Mobile Vulkan

| Before | After |
|---|---|
| ![Original Starfront Defense](./screenshots/mobile/before/starfront-1280x720.webp) | ![Updated Starfront Defense](./screenshots/mobile/after/starfront-1280x720.webp) |

## Warzone at 686 × 384 on GL Compatibility

| Before | After |
|---|---|
| ![Original Warzone](./screenshots/gl_compatibility/before/warzone-686x384.webp) | ![Updated Warzone](./screenshots/gl_compatibility/after/warzone-686x384.webp) |

## All captures

| Renderer | Mode | Output | Before | After |
|---|---|---|---|---|
| Mobile Vulkan | Starfront Defense | 686 × 384 | [Before](./screenshots/mobile/before/starfront-686x384.webp) | [After](./screenshots/mobile/after/starfront-686x384.webp) |
| Mobile Vulkan | Starfront Defense | 1280 × 720 | [Before](./screenshots/mobile/before/starfront-1280x720.webp) | [After](./screenshots/mobile/after/starfront-1280x720.webp) |
| Mobile Vulkan | Warzone | 686 × 384 | [Before](./screenshots/mobile/before/warzone-686x384.webp) | [After](./screenshots/mobile/after/warzone-686x384.webp) |
| Mobile Vulkan | Warzone | 1280 × 720 | [Before](./screenshots/mobile/before/warzone-1280x720.webp) | [After](./screenshots/mobile/after/warzone-1280x720.webp) |
| Mobile Vulkan | Selected destination | 686 × 384 | — | [After](./screenshots/mobile/after/selected-686x384.webp) |
| Mobile Vulkan | Selected destination | 1280 × 720 | — | [After](./screenshots/mobile/after/selected-1280x720.webp) |
| GL Compatibility | Starfront Defense | 686 × 384 | [Before](./screenshots/gl_compatibility/before/starfront-686x384.webp) | [After](./screenshots/gl_compatibility/after/starfront-686x384.webp) |
| GL Compatibility | Starfront Defense | 1280 × 720 | [Before](./screenshots/gl_compatibility/before/starfront-1280x720.webp) | [After](./screenshots/gl_compatibility/after/starfront-1280x720.webp) |
| GL Compatibility | Warzone | 686 × 384 | [Before](./screenshots/gl_compatibility/before/warzone-686x384.webp) | [After](./screenshots/gl_compatibility/after/warzone-686x384.webp) |
| GL Compatibility | Warzone | 1280 × 720 | [Before](./screenshots/gl_compatibility/before/warzone-1280x720.webp) | [After](./screenshots/gl_compatibility/after/warzone-1280x720.webp) |
| GL Compatibility | Selected destination | 686 × 384 | — | [After](./screenshots/gl_compatibility/after/selected-686x384.webp) |
| GL Compatibility | Selected destination | 1280 × 720 | — | [After](./screenshots/gl_compatibility/after/selected-1280x720.webp) |

## Desktop rendering measurements

Windows, NVIDIA GeForce RTX 3080, Vulkan 1.4.341 and OpenGL 3.3. Each row samples 48 settled frames. The first two measurements are Godot's median CPU and GPU render times for the map subviewport. The last column is the observed median and 95th-percentile frame interval after the change. The display ran near 60 Hz. The baseline ran in isolation. Headless regression processes were also active during the final run, which can affect CPU timings. These are desktop measurements at two output sizes. Physical Android performance, touch density and legibility still need an on-device check.

| Renderer | Mode | Output | CPU before → after (ms) | GPU before → after (ms) | Frame median / p95 after (ms) |
|---|---|---|---:|---:|---:|
| Mobile Vulkan | Starfront Defense | 686 × 384 | 0.308 → 0.312 | 0.245 → 0.255 | 16.66 / 16.69 |
| Mobile Vulkan | Starfront Defense | 1280 × 720 | 0.310 → 0.315 | 0.244 → 0.255 | 16.66 / 16.70 |
| Mobile Vulkan | Warzone | 686 × 384 | 0.539 → 0.586 | 0.119 → 0.131 | 16.66 / 16.78 |
| Mobile Vulkan | Warzone | 1280 × 720 | 0.554 → 0.587 | 0.118 → 0.131 | 16.66 / 16.73 |
| GL Compatibility | Starfront Defense | 686 × 384 | 0.708 → 0.769 | 1.530 → 1.046 | 16.66 / 16.69 |
| GL Compatibility | Starfront Defense | 1280 × 720 | 0.751 → 0.780 | 1.579 → 1.113 | 16.66 / 16.68 |
| GL Compatibility | Warzone | 686 × 384 | 1.375 → 1.529 | 2.923 → 2.044 | 16.66 / 16.78 |
| GL Compatibility | Warzone | 1280 × 720 | 1.474 → 1.607 | 2.816 → 2.126 | 16.66 / 16.68 |

The Vulkan captures retain more of the atmospheric volume near the star than GL. Both paths use the same marker positions, navigation and HUD. The selected marker and keyboard focus use the cyan interaction accent. Hostility and Warzone supply use their existing tactical colors and shapes.

## Regression coverage

The native checks cover layer occlusion and parallax, directional lighting, Solar Flare visuals, the lens effect, resource-modal input, Starfront touch gestures, and Warzone's projected supply-line width. The Warzone width test retains its existing thresholds. Godot's scripted touch events simulate input on Windows.

## Reproduce

Run from the project root using an imported project and an isolated Godot user profile. The output is written to `.godot/testlogs/strategic-direction/`.

```sh
godot --path . --rendering-method mobile --rendering-driver vulkan --audio-driver Dummy --disable-vsync --script res://tools/capture_strategic_visual_direction.gd -- review --inspect
godot --path . --rendering-method gl_compatibility --audio-driver Dummy --disable-vsync --script res://tools/capture_strategic_visual_direction.gd -- review --inspect
```

## Strategic map contrast

Godot 4.7.2 rendered the same seed-19 Starfront Defense overview at Seginus on both sides of the comparison. The baseline is main at `746fe03`, which includes the restored distant stars. Captures used the shipping stretch settings on desktop with software-backed GL and Vulkan.

| Mobile Vulkan at 1280 × 720 before | Mobile Vulkan at 1280 × 720 after |
|---|---|
| ![Seginus before contrast tuning](./screenshots/map-contrast/mobile/before-1280x720.webp) | ![Seginus after contrast tuning](./screenshots/map-contrast/mobile/after-1280x720.webp) |

| Renderer | Native output | Before | After |
|---|---|---|---|
| Mobile Vulkan | 686 × 384 | [Before](./screenshots/map-contrast/mobile/before-686x384.webp) | [After](./screenshots/map-contrast/mobile/after-686x384.webp) |
| GL Compatibility | 686 × 384 | [Before](./screenshots/map-contrast/gl_compatibility/before-686x384.webp) | [After](./screenshots/map-contrast/gl_compatibility/after-686x384.webp) |
| GL Compatibility | 1280 × 720 | [Before](./screenshots/map-contrast/gl_compatibility/before-1280x720.webp) | [After](./screenshots/map-contrast/gl_compatibility/after-1280x720.webp) |

Median display luma on a 0–255 scale at 1280 × 720. Samples cover a patch of open sky on the right, a ring 39–53 pixels from the star center, and the central 20-pixel-radius disc.

| Renderer | Empty sky | Inner halo | Stellar core |
|---|---:|---:|---:|
| Mobile Vulkan | 27.2 → 14.7 | 79.8 → 53.5 | 242.6 → 237.7 |
| GL Compatibility | 13.5 → 3.9 | 24.8 → 8.7 | 215.7 → 215.7 |

The map halves the lens gain and narrows the horizontal streak. The procedural corona has a shorter falloff and lower opacity, while the scattering volume and blue nebular layers contribute less haze. Stellar core and world-light settings stay in place. The distant-star shader, density, brightness and parallax retain the restored settings.

## Strategic map color and object polish

Native Godot 4.7.2 captures compare main at `bcc59e6` with the revised map at the same camera framing and seed. Seginus uses seed 19 in Starfront Defense. Kaus Media uses seed 1042 in Exploration. The compact captures use the shipping stretch configuration.

| Fixture | Before | After |
|---|---|---|
| Seginus, Mobile Vulkan, 1280 × 720 | [Before](./screenshots/map-polish/before-mobile-1280x720.webp) | [After](./screenshots/map-polish/after-mobile-1280x720.webp) |
| Kaus Media planets and PoIs, GL Compatibility, 1280 × 720 | [Before](./screenshots/map-polish/before-gl-planets.webp) | [After](./screenshots/map-polish/after-gl-planets.webp) |
| Selected distress contact, GL Compatibility, 1280 × 720 | [Before](./screenshots/map-polish/before-gl-selected.webp) | [After](./screenshots/map-polish/after-gl-selected.webp) |
| Seginus, GL Compatibility, 686 × 384 | [Before](./screenshots/map-polish/before-gl-686x384.webp) | [After](./screenshots/map-polish/after-gl-686x384.webp) |

At 1280 × 720 on GL Compatibility, the median red-minus-blue value in the 33–38 px ring around the star rose from 15 to 27 on a 0–255 scale. Median luma in the wider 39–53 px ring fell from 8.7 to 6.9. The core stayed bright at 213.1 luma, and the sampled empty sky stayed at 3.9. The starfield retains its existing density, color and parallax.

The planet surfaces use stronger separation between existing albedo bands and warm rocky or cool barren mineral tints. Atmospheric tints vary by planet type inside the existing directional rim. Standalone gas giants reuse that rim when atmospheres are enabled. Map contact icons use distinct silhouettes and local colors while the Warzone lattice and specialized hazard badges keep their existing visual cues.
