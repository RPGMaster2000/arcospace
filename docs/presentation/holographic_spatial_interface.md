# Stage 09 — Holographic interface and spatial UI

The production layout now uses the Stage 09B aerospace treatment. [Visual interface convergence, authoring and native comparisons](visual_interface_convergence.md)

Stage 09 starts from `82747ea`, the Stage 08 merge. The reference directs the layout through a continuous battlefield, compact telemetry and a restrained card dock. Ship models, lighting, propulsion, reactive shields and encounter state retain their existing owners. [ARCOspace visual reference](https://drive.google.com/file/d/1_x44I_CljDzRJcK9FNgAQBdk8LxpcRsm/view)

## Battlefield and telemetry

- The existing `BattleView` draws a full-height texture behind the native 2D controls. A small gradient texture darkens the lower screen beneath the hand. The original split composition remains available for matched comparisons.
- `BattleLayout.flight_frame()` supplies the gameplay camera with the usable area above the hand. Classic repositions the authored optical center for the taller view. The three close shots pass the usable normalized region into `CameraFraming.solve()`. The cinematic director still owns its scripted cameras and viewport restoration.
- The two resource rows use the same accessible amounts, production tooltips and animation targets as before. Each group uses a single translucent backing. Wide layouts read amounts and production together, such as **12/+2**. Narrow layouts fall back to the original resource arrangement. EMP, power allocation and Battle Systems remain independently activatable.
- `SpatialAnchor` projects a local point from any `Node3D` into a caller-supplied 2D rectangle. Its resolver accepts a safe area, a fallback, occupied regions and an occlusion flag. Combat moves the existing Hull and Shield controls as a group. A nearer projected hull can occlude an anchor. Open tactical drawers and the power allocation flyout return telemetry to its conventional location. Scripted and terminal shots hold the last readable placement. The strategic marker owner reuses the same projection with its existing overlap and interaction rules.
- These controls remain siblings of the 3D container. Changing the 3D sampling scale leaves their logical coordinates, touch bounds and text rendering intact.

## Cards and discard

The shared card renderer uses an inset upper edge and a deeper family-colored gradient. The tactical hand reserves extra description space when its footer is hidden. Tier markings, prices, modified values, private trap backs and the full inspection remain in the established card view.

Choose **Discard** to open resource recovery. Each card shows its base refund and resource family. An armed trap shows **Disarm** with zero refund. Select a card to commit one discard, or choose **Cancel discard** or press **Escape** to restore the normal hand. Right-click opens the decision view. Existing discard-related skills and trap triggers apply at the original commit boundary. Guided battles keep their explicit footer while teaching the action. The decision view remains an alternate route to play, inspect or discard.

## Motion ownership

**Settings → Cinematic Drift** opts into a slow orbit around the selected gameplay shot. The shipped resource uses ±4.5° yaw, ±1.25° pitch, up to 1.8% distance variation and a 60-second cycle. The controller checks projected hulls before applying an ambient pose and holds the fixed lens. A scripted shot takes exclusive ownership. Drift retains its phase and eases back in when the shot settles. Minimal Interface Motion pauses it. Combat input remains available during ambient movement.

## Interface workbench

Open **Presentation Lab → Combat Bench → Interface**. The Scenario tab sets ships, arena and seed. The Interface tab controls composition, resource style, defense placement, card treatment, backing opacity, accent, sampling quality, camera, aspect and drift. Apply an audition in the current battle or restore the authored presentation. The Lab's standalone stage stops rendering while the Bench is active.

The production defaults are editable in [Battle interface](../../resources/presentation/battle_interface.tres) and [Cinematic Drift](../../resources/presentation/cameras/cinematic_drift.tres). Each board owns a copy. The Bench applies unsaved copies of its profile and retains the current hand and combat checkpoint during presentation comparisons.

## Native evidence

The controlled battle comparison uses Endeavour versus Rustjack, seed 4702, in Tarantula Reach. Both treatments run on the same board with the same cards and resolved values. The earlier merged-main capture separately establishes the original strategic marker appearance.

| Scene | Native capture |
| --- | --- |
| Classic and Over the Shoulder | [Classic and close comparison](stage09_evidence/battle.webp) |
| Weapon discharge and shield contact | [Effects comparison](stage09_evidence/effects.webp) |
| Card focus, resource changes and power allocation | [Interaction comparison](stage09_evidence/interaction.webp) |
| Discard entry and resource recovery | [Discard Mode](stage09_evidence/discard.webp) |
| Ultrawide and mobile landscape | [Landscape and Compact](stage09_evidence/landscape.webp) |
| Strategic Station and destination tags | [Strategic comparison](stage09_evidence/strategic.webp) |
| Interface controls | [Workbench](stage09_evidence/interface-lab.webp) |
| Ambient and scripted camera ownership | [Native Cinematic Drift recording](stage09_evidence/cinematic-drift.mp4) |

The recording uses a wider audition orbit and a 34-second cycle to make the handoff clear in a short clip. The actual play camera uses the slower authored profile. The lab scene and evidence use existing ship and environment assets. The two compositions show a larger visible world and clearer telemetry separation. The reference's hero-ship geometry remains a separate asset pass.

```sh
godot --path . --rendering-method mobile --rendering-driver vulkan \
  --script res://tools/capture_spatial_interface.gd -- user://stage09
godot --path . --rendering-method mobile --rendering-driver vulkan \
  --write-movie user://drift.avi --fixed-fps 30 \
  --script res://tools/capture_spatial_interface.gd -- user://stage09 --record
```

## Performance and verification

The compact desktop audition scales the 3D sampling budget with the square root of the original-to-full viewport area. It keeps the same scene and UI. Physical Android retains the 1.5× combat policy and compact environment textures.

The benchmark runs the original, full, compact, full with drift, and original again in one process. It warms each condition for 36 frames and samples the next 72. Frame interval includes presentation scheduling, and the per-viewport counters cover the 3D viewport. [Mobile Vulkan measurements](stage09_evidence/mobile.csv) · [Compatibility measurements](stage09_evidence/compatibility.csv)

| RTX 3080 at 1280 × 720 | Original GPU ms | Full GPU ms | Compact GPU ms | Full + drift GPU ms | 3D draws |
| --- | ---: | ---: | ---: | ---: | ---: |
| Mobile Vulkan · Classic | 0.094 | 0.136 | 0.088 | 0.136 | 22 |
| Mobile Vulkan · Over the Shoulder | 0.154 | 0.169 | 0.105 | 0.173 | 22 |
| Compatibility · Classic | 1.403 | 1.226 | 1.359 | 1.359 | 67 |
| Compatibility · Over the Shoulder | 1.349 | 1.220 | 1.230 | 1.229 | 67 |

Mobile Vulkan full quality adds about 13.8 MiB of reported texture memory, and Compact brings the increase to about 0.5 MiB. The unchanged 3D draw counts show where the tradeoff lies. The full viewport changes rendered area and composition. Classic Mobile's median/p95 frame interval was 30.84/45.90 ms on Original and 30.42/45.99 ms on Full. This run shared the workstation with regression processes, and Compatibility settled near a 16.67 ms display interval. The CSV keeps both timing and viewport counters for that reason.

The recurring spatial interface test uses one board per process and retires its viewport before exit. It covers the four cameras, viewport sizes, safe fallback, mouse and touch discard, combat snapshot parity, and cinematic ownership. The original Lab comparison retains its layout, telemetry, hand and allocation assertions. Packed Windows startup and the saved-expedition continuation exercise the released resources. The Web build and signed Android export exercise packaging. Browser execution, physical Android touch comfort, thermals and sustained frame rate still need device playtesting.

Local validation covered 258 headless scripts, with focused reruns for layout and input fixtures updated during the pass. Six affected suites passed on each native renderer. The standalone fixture also passed all 84 assertions and exited with Mesa 25.2.8 software Vulkan on Windows. The GitHub Linux software Vulkan job provides the separate CI check.
