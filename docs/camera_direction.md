# Stage 05 camera direction

Stage 05 starts at `8681b53`, the merge of PR #196. That tree includes the stage materials from #192, Android render scale from #193, the Stellar Foundry lighting and symmetric Hull spotlights from #194, and the closer experimental cameras from #195. The benchmark uses Endeavour versus Rustjack, Tarantula Reach, seed 4702.

## Gameplay cameras

| View | Composition |
|---|---|
| Classic tactical | The authored resting transform and current viewport-dependent FOV. It remains the default. |
| Elevated close-up | Dorsal three-quarter angle. The near player hull carries more of the frame while the enemy remains clear above and across it. |
| Low telephoto | A reversed diagonal heading with a narrower lens. The lower view brings out undersides and leaves more room for distant scenery. |
| Over the shoulder | The near ship fills the foreground, with the opponent visible past its engines and outer hull. |

The **CAM** control opens a four-option list with the current view marked. Each option can cut directly to its composition, including Classic. Cutting avoids swinging through the hulls or stretching a narrow lens into the wider angles during card selection. The controls close when a cinematic acquires the camera. The existing director still starts from the authored Classic view and returns the selected gameplay shot on settlement. Results use Classic. Camera selection has no input into turn handling, save state or random draws.

Each close view fits transformed hull corners and both ship centers. Shield rims and some hull extremities can leave the frame. The old experimental fit often put ship centers close to the resource columns on a short viewport. The new framing solves both a camera distance and an allowable screen translation, so the limiting hull does less to drag the entire composition out of position. Original depth, FOV and viewport policy still apply to Classic.

## Shared shots

- `camera_shot.gd` describes a shot using local direction, FOV, subject emphasis, permitted crop, a transition duration and optional scenic treatment. Encounter offsets use a horizontal subject-to-target axis, world up and the side established by the reference camera. Single-subject offsets use the supplied subject's local axes.
- `camera_framing.gd` consumes explicit hull bounds, transforms and camera context. It has no dependency on the combat board, card library or expedition. Its frustum fit accounts for either camera aspect policy and keeps a minimum physical clearance from fitted geometry. It applies the pose to an existing `Camera3D`. The world-ray sky keeps its orientation and the older flat panorama quads follow the camera as before.
- `spacecraft_shots.tres` contains four gameplay compositions and five reusable cinematic shots. A future host can bind these to local bounds from fighters, stations or docked vehicles, or author a different resource. Use a scene-owned camera and leave sequencing, input ownership and restoration with the host.

The production lethal-attack camera uses the shared defender reaction shot during the existing impact phase. If the approach segment intersects a hull, it cuts to the same endpoint at the impact beat. The established introduction, heavy-beam launch and impact, EMP, reward and departure durations remain under `BattleCinematicSettings`. The post-victory departure rate remains separate. Stage 04 scenic grades continue to apply on introduction, destruction and departure and settle back through the same environment binding.

## Presentation Lab

Open **Settings → Developer Access → Presentation Lab → Stage & Audio → Camera**. Select a gameplay or cinematic shot, change the focused ship, edit the direction, lens, emphasis and crop, or nominate the playable or cinematic grade. Edits use a local duplicate of the production resource. **Replay camera move** starts from the shared wide view, **Launch / reaction cuts** auditions a two-angle sequence, and **Restore authored camera** cancels the preview and resets the camera and backdrop. The Environment tab selects the arena. The existing effect preview works from the chosen angle.

The launch and reaction audition uses sequential cuts in one viewport. Side-by-side capture sheets make opposing compositions easy to review. A live diagonal split would add a second scene render and remains outside production for this stage. No additional light, reflection probe or shadow map is needed for the closer Deep Space shots. The symmetric lights and render layers continue to belong to the production ship.

## Reproducing the benchmark

```sh
godot --path . --rendering-method gl_compatibility \
  --script res://tools/capture_developer_workbench.gd -- /tmp/arco-camera-gl --camera-shots
godot --path . --rendering-method mobile --rendering-driver vulkan \
  --script res://tools/capture_developer_workbench.gd -- /tmp/arco-camera-mobile --camera-shots
```

The benchmark freezes ship hover after the battle settles, samples hull projections and captures the four views with the production HUD. It also records workbench shots using the same profile resources, a beam with its Shield effects, and the Sentinel Dreadnought in Aureline Orbit. It samples 32 settled frames for Classic and the rear-quarter camera. Headless checks exercise camera ownership, menu selection, state parity, authored restoration, interrupted effects and the existing desktop and Android-oriented layout policy.

The fit runs on selection, resize and cinematic restoration. It adds no work to an idle frame and no second production viewport. Android retains 1.5× 3D supersampling and the 2K panoramic texture selection. The software renderer benchmark describes the Cloud environment. Sustained physical Android FPS remains unverified.

## Native comparisons

These contact sheets show native 1280 × 720 Godot 4.7.2 captures of the same benchmark. The four comparison rows use the production HUD and identical ship transforms. The wider shots, fore-and-aft detail, reaction view and Dreadnought example read directly from the 3D viewport. [Compatibility before and after](camera_direction/gl-camera-comparison.webp) · [Mobile Vulkan before and after](camera_direction/mobile-camera-comparison.webp)

The encounter profiles remain fixed in world space. Elevated Aureline reveals the planetary rings. The rear view moves the planet behind Endeavour, the Iris clouds above it, and Umber's rocks toward the edges. Those different compositions result from the camera bearing, with the same environment profile in each arena. [Three arenas](camera_direction/mobile-environments.webp)

The clean shot set shows the wide establishing view, hull details, opposing launch and reaction angles, and the large-ship framing. The production view retains the mounted lights and Shield feedback. [Shot library and Sentinel Dreadnought](camera_direction/mobile-shot-library.webp) · [Endeavour's mounted lights](camera_direction/hull-spotlights.webp) · [Beam and Shield impact](camera_direction/rear-quarter-beam.webp) · [Camera controls](camera_direction/camera-workbench.webp)

The baseline Elevated and Low Telephoto bounding boxes spanned 126% and 111% of the viewport width, respectively, including geometry outside the view. Their revised hull boxes fit within the horizontal frame and span 96% of the available height. Classic's projected hull bounds stay at about 62% × 26%. These measurements express the union of both projected hull bounds and include unoccupied space between the ships.

## Software renderer measurements

The benchmark uses a 1280 × 395 logical battle viewport at 2× render scale in a desktop window. Draw counts hold across gameplay cameras. A longer rear-quarter lens reduced the cost of the closest view while keeping the player hull prominent. In a separate same-process Mobile Vulkan audition, the 28.5° lens measured 389 ms at the median, the 19° lens measured 305 ms, and a repeat of 28.5° measured 381 ms. The more expensive alternative view still exposes more hull and Shield pixels per frame. These software timings vary by run and do not predict device frame rates.

| Renderer | Baseline Classic median / p95 | Stage 05 Classic median / p95 | Stage 05 Over the Shoulder median / p95 | Visible 3D draws |
|---|---:|---:|---:|---:|
| Compatibility · llvmpipe | 120.86 / 157.92 ms | 123.57 / 163.10 ms | 172.78 / 202.85 ms | 65 |
| Mobile Vulkan · llvmpipe | 168.56 / 188.27 ms | 200.48 / 222.42 ms | 344.04 / 376.08 ms | 20 |

These full-window samples came from separate launches. Classic retained the same projection, ship transforms and draw counts. The same-process lens audition is the closer comparison of the cost of the alternate framing.

## Local verification

Eight focused suites passed during integration. The final camera tuning passed the headless workbench, desktop display and battle cinematics tests. The final workbench also passed all 83 checks on each native renderer. These runs verified compact-to-wide resizing, the sole selected menu item, Classic restoration, interrupted environment fades, and an unchanged combat snapshot across camera selection.
