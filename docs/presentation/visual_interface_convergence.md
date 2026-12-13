# Stage 09B — Visual interface convergence

Stage 09C builds upon this layout with authored typography, a perspective hand, compact defense telemetry and shield identity. [Stage 09C interface guide](tactical_interface_polish.md)

The battle now opens on the revised aerospace HUD. The resource strips and corner commands clear the center for the encounter. Bold ship identities, a framed turn indicator, green segmented Hull readouts, a violet EMP ring and family-colored cards give the major information groups different emphasis. The original reference informed the placement and visual hierarchy. The existing fleet and environment provide the visible geometry. [ARCOspace render target](https://drive.google.com/file/d/1_x44I_CljDzRJcK9FNgAQBdk8LxpcRsm/view)

## Play and audition

- Choose **Cinematic Confrontation** from the lower-right camera menu for the rear-quarter composition. **Classic tactical** keeps a more symmetric view with room for the entire fitted shield envelope. **Over the shoulder**, **Elevated close-up** and **Low telephoto** remain selectable.
- Battle Menu and Power Allocation occupy the lower left. Camera and Discard occupy the lower right and stack when the hand needs the space. Power Allocation opens above its dock. Battle Systems still contains the existing tactical actions and inspection commands.
- Choose **Discard** to see the recovery value of each card, including a separate **Disarm** state for armed traps. **Cancel** and **Escape** return to combat. The normal hand keeps the shared inspection and selection paths. Guided battles keep their teaching controls.
- **Combat Bench → Interface** compares Stage 09 and Stage 09B in the same encounter. Choose the ships, environment and seed in **Scenario**. The Interface tab auditions identity, resource strips, callout placement and line strength, dead zone, EMP style, card depth and size, camera, hull occupancy target, aspect ratio and drift. Apply an audition to a local profile. **Restore authored** resets the preview to the production settings. [Interface workbench capture](stage09b_evidence/interface-lab.webp)

## Authoring

- `BattleInterfaceProfile` owns the appearance, scale and stability settings. `BattleLayout` fits safe areas, lateral command rails and the hand. Its flight rectangle reserves room for the card hand. The existing SubViewport still owns the independent 3D sampling scale, with native 2D text and controls painted above it.
- Put optional `HUDHullAnchor` and `HUDEMPAnchor` Marker3D nodes under the moving ship model, at a clearly visible point on the hull. The board projects them through `SpatialAnchor`. It creates hull-relative fallback markers when there is no authored point. `stable_slot()` keeps small camera movements within the existing label position and considers reserved screen regions and hull overlap when choosing an alternate. `CalloutLine.trace()` connects a screen-space label rectangle to a projected point and can be reused by other Control-based HUDs. A missing, occluded or departing hull removes the line. The telemetry remains in a readable screen position. Drawers reserve their actual footprint. Scripted cameras suppress the lines until they restore gameplay framing.
- `CameraShot.preferred_widths` sets the target fractional screen widths. `edge_crop` permits a small outer silhouette allowance. `CameraFraming.compose_encounter()` evaluates projected bounds and separation at a bounded set of rear-quarter angles and lenses. Its horizontal lens coverage accounts for viewport aspect. Classic additionally fits the shield ellipsoid so weapon contacts within its envelope stay on screen. Cinematic Drift uses the existing camera ownership rules and reduces the orbit when a shot approaches its framing limits.
- The shared card renderer uses the same authored descriptions, artwork, motifs, upgrade and trap data in the hand and standalone card views. The aerospace treatment uses deeper family gradients, bevels, brighter edges, a larger price and stronger motifs. Titles use an oblique variation of the existing Exo 2 font. Body text keeps the existing readable font. No new font binary, model or art source was needed. [Bundled Exo 2 license](../../assets/fonts/ui/OFL-Exo2.txt)

## Native comparisons

The original screenshots were captured from merged Stage 09 at `6a9b048` before production changes. Both versions use Tarantula Reach, seed 4702, the same spacecraft, hand and settled battle state. The sheets use full game frames with captions outside the viewport. The 686×384 case is a desktop window used to exercise the compact viewport path. Android cutouts and physical touch remain device checks.

| Comparison | Native evidence |
|---|---|
| Callisto versus Marauder, 1536×688 | [Matched Over the Shoulder and new Confrontation](stage09b_evidence/callisto-1536.webp) |
| Thunderbolt versus Rustjack, 1280×720 | [Matched Classic and new Confrontation](stage09b_evidence/thunderbolt-1280.webp) |
| Callisto versus Marauder, 2560×1080 | [Matched Over the Shoulder and new Confrontation](stage09b_evidence/callisto-ultrawide.webp) |
| Thunderbolt versus Rustjack, 686×384 | [Matched mobile landscape and new Confrontation](stage09b_evidence/thunderbolt-compact.webp) |
| Ready EMP, selected card, Discard Mode and allocation | [Native interaction states](stage09b_evidence/interaction-states.webp) |
| Beam discharge and reactive shield contact | [Native combat states](stage09b_evidence/combat-states.webp) |
| Ambient movement and cinematic camera handoff | [12.5-second native recording](stage09b_evidence/cinematic-drift.mp4) |

Confrontation makes the biggest difference in silhouette and uses the screen between the resource strips. Closing the gap to the render target was strongest in ship typography, the resource hierarchy, leader lines and screen occupancy. The card panels still reserve vertical room for long conditional descriptions. Stationary command targets favor touch usability. Ship detail and hull asymmetry still depend on the existing meshes.

| Encounter and window | Stage 09 Over the Shoulder | Stage 09B Over the Shoulder | Cinematic Confrontation |
|---|---:|---:|---:|
| Callisto / Marauder, 1536×688 | 25% / 17% | 26% / 17% | 43% / 30% |
| Callisto / Marauder, 2560×1080 | 22% / 15% | 24% / 16% | 41% / 29% |
| Thunderbolt / Rustjack, 1280×720 | 42% / 30% | 35% / 32% | 38% / 34% |
| Thunderbolt / Rustjack, 2560×1080 | 31% / 23% | 32% / 24% | 38% / 35% |

Percentages measure projected bounding envelopes as a share of window width, player first. The revised 16:9 shoulder view of Thunderbolt gives some foreground width to the opposing silhouette. Confrontation emphasizes both ships. The complete comparison includes all seven requested window sizes. [Hull occupancy measurements](stage09b_evidence/hull-occupancy.csv)

## Performance and validation

On Windows with an RTX 3080, Godot 4.7.2 and 2.0× 3D sampling, the Callisto fixture ran both styles in the same process at each resolution and camera. Each condition sampled 60 frames. Stage 09 and Stage 09B ran in ABBA order, followed by one Stage 09B window with drift enabled. The draw counts and GPU/CPU timings below refer to the battle SubViewport.

| Renderer, window, camera | 3D draws, both styles | Median GPU time, Stage 09 / 09B / Drift | Frame p95, Stage 09 / 09B / Drift |
|---|---:|---:|---:|
| Mobile Vulkan, 1280×720, Classic | 15 | 0.133 / 0.141 / 0.140 ms | 45.97 / 45.76 / 45.79 ms |
| Mobile Vulkan, 2560×1080, Over the Shoulder | 15 | 0.167 / 0.170 / 0.171 ms | 46.01 / 45.79 / 46.04 ms |
| Compatibility GL, 1280×720, Classic | 42 | 1.402 / 1.469 / 1.475 ms | 16.71 / 16.69 / 16.69 ms |
| Compatibility GL, 2560×1080, Over the Shoulder | 42 | 1.372 / 1.472 / 1.471 ms | 16.81 / 16.70 / 16.71 ms |

Median Compatibility frame intervals were about 16.67 ms. Vulkan wall-clock medians ranged from roughly 30 to 44 ms in the sampled runs. Frame pacing on this Windows workstation varied with concurrent validation, so the GPU counters provide the more stable comparison here. At 2560×1080 in Classic, SubViewport GPU time rose from 0.162 to 0.190 ms on Vulkan and from 1.337 to 1.429 ms on Compatibility while the hulls occupied more of the frame. The raw samples include CPU timing and both classic and shoulder views. [Mobile Vulkan samples](stage09b_evidence/performance-mobile.csv) · [Compatibility samples](stage09b_evidence/performance-compatibility.csv)

The convergence fixture covers seven viewport sizes, five cameras, 48-pixel command targets, HUD exclusion, stabilized drift endpoints, cinematic cancellation, Stage 09 restoration and checkpoint parity. The existing suites exercise the full card catalog, shield volumes, EMP touch activation, discard transactions, and battle and departure timing. The new fixture also checks clean process exit on software Vulkan through the existing test runner.

Native evidence uses desktop Mobile Vulkan and Compatibility GL. Windows startup and packed playtest flow were exercised. Web was export-checked. The Android debug APK was built and its signature verified. Physical Android input, cutouts, thermals and frame pacing remain open, along with browser playtesting.

## Reproduction

Run the capture harness with a native Godot 4.7.2 window. Supply an absolute output directory and choose `callisto` or `thunderbolt`. Omit `revised` for the Stage 09 workbench style. Use `--quick` for the 1280×720 and 1536×688 cases, `--states` for interaction captures, or `--benchmark` for the same-process performance matrix.

```powershell
godot --rendering-method mobile --rendering-driver vulkan --audio-driver Dummy --script res://tools/capture_interface_convergence.gd -- C:/captures/stage09b callisto revised
godot --rendering-method mobile --rendering-driver vulkan --audio-driver Dummy --write-movie C:/captures/drift.avi --fixed-fps 30 --script res://tools/capture_interface_convergence.gd -- C:/captures/drift thunderbolt revised --record
```
