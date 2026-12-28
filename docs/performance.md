# Arcospace runtime performance

See [Android loading and Starfront performance after #375](performance/android-loading.md) for the latest paired measurements, rendered checks, Android pacing experiment and OnePlus checklist.

## Earlier baseline

This is a local comparison against the environment branch at `131351d6bac67ed0a9a66851ef700a3bcc8b3d49` (#363), based on `46d4b07040c7386f9ac59d9eee6a99504ce153d8`. The #363 merge on main at `0200a227beaeab6b14f9c4e7638e2927b2bbffec` has the same Git tree as the measured baseline. The performance commits were replayed on that merge. The changes leave its sky layers, lighting, orbital profiles and deterministic environment selection intact.

## Reproduce

Import each checkout separately with Godot 4.7.2. Copy the branch's `tools/profile_slice.gd` into the baseline checkout as well. Use fresh temporary user directories, since the probe sets preferences and an existing save or local graphics override can skew comparisons. Run sequentially. These examples assume Linux and an available X11 display for Vulkan.

```bash
out=$(mktemp -d)
export XDG_DATA_HOME="$out/user"
godot --headless --editor --import
godot --headless --fixed-fps 60 --script tools/profile_slice.gd -- "$out/cpu" 60 3 1.5
godot --headless --fixed-fps 60 --script tools/profile_slice.gd -- "$out/parts" 24 3 1.5 formations shadows
godot --headless --fixed-fps 60 --script tools/profile_slice.gd -- "$out/grid" 1 2 1.5 grids
godot --headless --fixed-fps 60 --script tools/profile_slice.gd -- "$out/flow" 60 2 mobile journey orders
godot --headless --fixed-fps 60 --script tools/profile_slice.gd -- "$out/long" 1800 1 mobile map
godot --display-driver x11 --audio-driver Dummy --rendering-method mobile --rendering-driver vulkan --fixed-fps 60 --script tools/profile_slice.gd -- "$out/draw" 24 1 mobile
```

Arguments are absolute output directory, measured frames per phase, repetitions, graphics choice and optional routes. For the reference revision use `1.5` in place of `mobile` to reproduce the original Android battle density on desktop. Numeric overrides apply only to combat. The branch also accepts `auto`, `power` and `high`. For Compatibility use `--rendering-method gl_compatibility` without the Vulkan flag. Keep the viewport, driver, build, import and shader cache state consistent.

- Default routes are `hangar` (31, six ships and selection), `map` (1042, overview, 1.8× zoom, Command Center and PoI), `battle` (4702, ion storm and scripted beam with cinematics) and `valley` (44, baked shadows, mobile resource at 0.9×, overview, lane and return). The preview title is fixed. The battle fixture stops the enemy timer to isolate presentation.
- `journey` intercepts twice in one expedition with real assessment, approach and continuation, forcing victory with the handoff test fixture. It finishes with an FTL departure and fade. This exercises transitions without testing a naturally won campaign or next-system generation. `orders` issues up to two legal ground orders or passes with camera motion. The exact commands depend on the seeded hand. Full tactical play and mass advances need device runs.
- The clock is monotonic. Fixed simulation deltas make the camera and animations comparable. JSON reports synchronous scene construction through tree insertion or time to assessment, eight separate warm-up intervals, then wall time through successive draws, nearest-rank percentiles and available viewport timings. CSV traces include transition waits. Exclude capture readback and file I/O from performance conclusions. Counters include selected viewport geometry, shadow submissions, emitting GPU particle capacity, global draw-pipeline compilations, static memory and renderer memory estimates. Zero capacity can mean a shader or mesh effect. Pipeline counts are cumulative, not shader execution cost. A parked target reports zero submissions and null timings. Other UI or views can still draw.
- Headless frame intervals exclude rasterization. Compare only isolated callbacks, preparation and resource counts there. `grids` emits float buffers for byte comparison. `formations` waits 180 ticks, times 1,000 stationary callbacks and 100 repeated world syncs. `shadows` explicitly rebakes all six masks, bypassing normal cache hits. Treat script errors and failed route checks as failures even if an engine exits normally.

## Local measurements

Linux, two CPU cores available to the job, Godot 4.7.2. The table uses three-cycle medians unless indicated. Chart callbacks are medians of nine batches of 100 calls per cycle with zero delta. They measure steady presentation work in isolation.

| Headless workload | #363 | Branch | Change |
|---|---:|---:|---:|
| Chart overview callback | 674.75 µs | 445.80 µs | −34% |
| Zoom callback | 921.11 µs | 682.86 µs | −26% |
| Expedition scene preparation | 347.34 ms | 306.72 ms | −12% |
| Battle scene preparation | 182.00 ms | 182.40 ms | flat |
| Valley scene preparation | 2,503.47 ms | 2,048.76 ms | −18% |
| Standalone valley build, eight builds | 1,707.78 ms | 1,063.24 ms | −38% |
| Valley repeated world sync | 998.44 µs | 304.90 µs | −69% |
| Unique formation meshes / material overrides, standard | 303 / 303 | 20 / 17 | fewer allocations |
| Unique formation meshes / material overrides, valley | 64 / 73 | 8 / 16 | fewer allocations |
| Six drydock masks | 111.38 ms | 88.26 ms | −21% |

The isolated terrain run built 44, 42, 1043 and 57031 twice, using seed modulo six for the theme. Every 169×169 height grid matched byte-for-byte, with identical tree and rock counts. All six drydock mask hashes matched. Standard world sync was noisy (median 127 to 143 µs with a 1,300 µs baseline outlier). Static memory in the mounted valley was about 444.9 to 444.4 MB. Fewer resources do not establish a large process memory saving.

### Software-rendered frames

Mobile Vulkan, Mesa 25.0.7 llvmpipe LLVM 19, Xvfb 960×540 output, canvas at output resolution, dummy audio, 24 frames per phase. Wall p50 / p95 / p99 are milliseconds. FPS is reciprocal mean wall time. Draws refer to the measured subviewport. This short run exposes workload changes and outliers. Its p99 is effectively the maximum. These numbers cannot predict Adreno FPS or power draw.

| Phase | #363 | Mobile | FPS before → after | Draws before → after |
|---|---:|---:|---:|---:|
| drydock | 545.2 / 653.1 / 740.3 | 547.5 / 668.4 / 698.7 | 1.83 → 1.84 | 138 → 138 |
| selection | 610.7 / 759.2 / 837.7 | 483.6 / 627.1 / 687.1 | 1.63 → 2.05 | 134 → 134 |
| overview | 172.2 / 238.8 / 249.0 | 192.3 / 340.0 / 513.8 | 5.53 → 4.53 | 114 → 114 |
| zoom | 219.2 / 264.1 / 314.6 | 218.2 / 436.8 / 446.2 | 4.42 → 4.04 | 82 → 82 |
| command | 279.9 / 412.2 / 452.4 | 74.4 / 112.4 / 116.9 | 3.52 → 12.82 | 82 → 0 |
| poi | 238.9 / 349.5 / 386.9 | 200.6 / 294.1 / 368.5 | 4.25 → 4.69 | 71 → 71 |
| storm | 123.1 / 171.6 / 176.4 | 88.9 / 125.2 / 414.2 | 7.49 → 9.72 | 35 → 35 |
| beam | 147.2 / 234.8 / 293.7 | 91.2 / 135.4 / 214.8 | 6.47 → 10.20 | 36 → 36 |
| valley | 365.9 / 414.9 / 430.4 | 416.8 / 513.2 / 524.8 | 2.72 → 2.32 | 353 → 353 |
| lane | 286.8 / 393.3 / 498.4 | 392.2 / 653.9 / 691.0 | 3.33 → 2.28 | 178 → 178 |
| return | 366.8 / 421.0 / 443.3 | 410.8 / 888.6 / 926.7 | 2.74 → 2.08 | 331 → 331 |

Storm viewport medians were 0.26 → 0.26 ms render CPU and 92.27 → 50.73 ms software GPU, with 27,822 visible primitives in both. The 1.5× → 1× change removes 56% of the internal 3D sample pixels before MSAA. The first draw still took 1.98 → 1.85 seconds. Valley first draw took 10.28 → 13.64 seconds despite faster CPU construction. These first frames mix upload, pipeline and driver work on already imported projects. Driver caches were not purged. The scene-wide renderer memory estimate at valley overview rose from 450.0 to 454.6 MB.

Visual review of the same-seed pairs found identical pixels in selection, overview, zoom, Command Center, PoI and all three valley views. The drydock mean absolute channel difference was below 0.00001% of full range. Storm and beam differed by 0.246% and 0.248%. Cards, counters, composition, nebula color, shields and ship placement stayed consistent. Fine hull edges show slightly more aliasing at 1×. Check small highlights and motion on a physical display. The short beam capture shows the opening flare.

The separate 120-frame-per-phase combat repeat covered the beam through floating shield and hull damage. Composition and damage readouts matched. The initial 414 ms storm spike did not dominate the longer run. Beam p99 still worsened. Capture more than one encounter when checking pacing.

| Repeat | p50 ms | p95 ms | p99 ms | FPS |
|---|---:|---:|---:|---:|
| Storm | 144.1 → 82.5 | 198.3 → 108.2 | 221.7 → 123.0 | 6.82 → 12.10 |
| Beam | 129.5 → 98.1 | 203.9 → 162.8 | 278.5 → 311.2 | 7.02 → 9.31 |

A standalone 32-frame valley repeat ran the branch first, then #363. Overview p50 went from 451.7 to 420.8 ms, lane from 297.6 to 314.4 ms and return from 375.2 to 356.0 ms. All three views again matched pixel-for-pixel. The overview and return direction reversed between experiments, while lane was slower in both. The Starfront overview also slowed in the rendered pass. Repeat lane and chart traces on hardware before treating CPU savings as rendering wins. The short runs do not establish the cause.

## Policy and remaining costs

- **Auto** uses Mobile 60 on Android. Desktop and web keep their original battle sampling and frame policy. **Mobile 60** and **Mobile 30** cap 3D density at 1× and request 60 or 30 FPS through Godot. **High** restores authored supersampling (Android battle 1.5×, desktop up to 2×) and the original frame limit. The setting persists in the existing presentation preferences. Resolution changes leave the UI canvas and input geometry alone. Ground detail applies on the next load. Auto shadows stay baked on phones even at High. Explicit testing overrides remain available.
- **Adaptive battle 3D** is a Developer Access experiment, off by default and reset by a preset change. It runs only for Mobile profiles. After settling, three slow one-second windows above 120% of budget lower 1× to 0.9× then 0.8×. Ten windows below 104% allow a step up. Five seconds separate changes and stalls over 120 ms break the streak. A capped display can hide spare capacity. Check for slow oscillation and allocation hitches on hardware before expanding use.
- **Starfront** caches caption data, ring extents and integrity text per chart, avoids redundant label and leader writes and reuses projected rectangles within the priority pass. World anchors, zoom fades and live integrity still update. The Command Center uses its captured backdrop while the chart is parked. Settings only takes ownership of an always-updating view, requests a last frame and repaints on resize or resampling. Drydock stops after the loading cover paints. Simulation clocks and the existing prefetch and cover fence remain in place.
- **Planetary Assault** bounds exact nearest-road searches on the final graded curves, preallocates indices and preserves the terrain resolution, foundations and shoulder falloff. Immutable boxes and finishes are shared inside one assault. Unchanged terrain outlines reuse their mesh. The camera avoids an intermediate transform when occlusion supplies the final pose. The cutaway, baked shadows, scatter and living-unit visibility checks remain active. The valley still submitted about 290k visible primitives at overview. Dense terrain, translucent atmosphere and cutaway shading are candidates for an on-device GPU trace.
- **Deliberate limits** include retaining Android asteroid MultiMesh budgets, seeded sky and storm samples, orbital paths, ship-specific framing, glow, shields and existing particle caps. The sampled beam used mesh effects, with no emitting GPU particles at the snapshot. No demonstrated pooling benefit justified retaining cinematic objects across boards. The drydock reuses the existing six-mask cache and projects indexed vertices once per bake. Its visible rendering remains expensive.
- **Assets** remain a risk. The board preloads eight battlefield scenes plus planetary orbit. Three 4096-wide panoramas appeared in the load trace. They use lossless imports without mipmaps. Moving the first decode to a contact risks a stall. ETC2/ASTC import is enabled, and the 228 MiB local import directory includes desktop formats. It does not measure APK size. No asset re-encoding, new resident atlas, unsafe loading thread or synthetic progress was introduced. Measure Android texture residency, cold launch and actual package size before changing formats.

## Verification and limits

The final local headless run passed 14/14 focused suites in 92.8 s with two workers, including 449 battlefield checks, 5,526 valley preview checks, 1,887 assault checks and 18 frame recorder checks. Earlier focused runs also covered atmosphere, stellar shafts, assessment and stage09d UI. Compatibility passed desktop display, chart labels and star-system smoke. Mobile Vulkan passed desktop display and star-system smoke. These are local subsets. CI runners, workflows, deadlines and suite membership were unchanged.

The initial Compatibility `settings_menu_test` reported “Start reaches the ready exploration scene” at its 20-second readiness guard and timed out at 120.13 s. The same isolated check passed in 101.09 s on #363 and 73.82 s on this branch. The first failure still counts. Software rendering pressure is plausible. This is a defensive reduction in redundant rendering, with the original timeout cause unverified. Keep the existing guard and repeat the same check under comparable load.

Three default headless cycles ended at 21 nodes (20 before, one added recorder) and zero reported orphan nodes. Two journey/order cycles exercised four encounters, with 22 retired nodes including a lazy music voice. A 1,800-frame-per-phase headless map run returned to 21. These are bounded observations. Both full rendered probes warned about 85 ObjectDB instances on shutdown. Two instances were reported in some headless probes and four each in the final preview and storm tests. They did not consistently reproduce in shorter verbose probes. Inspect outstanding references after longer sessions before claiming leak freedom. Scene settings controls also add nodes while mounted.

## OnePlus 9 Pro checklist, in order

1. Use the same build, save, seed, refresh rate, brightness and battery state. Start cool, disconnect charging and record OS, renderer and output resolution. Compare Auto, High and Mobile 30 in alternating order. Keep adaptive off initially. Time a first launch and a warm Continue separately. Check the cover, input blocking, tutorial and touch targets.
2. Unlock Developer Access, open Settings and start frame capture. Close Settings for play. Reopen to review the last 60 seconds of half-second peaks, FPS and percentiles. Stop and export JSON for individual intervals plus samples every half second and on section changes. CSV exports intervals only. Export saves to `user://` and copies when clipboard support is available. Paste into a local notes or files app immediately. No editor is needed. Settings and suspension interrupt interval sampling, so time loading screens separately. Missing viewport timings are null.
3. Run at least 15 minutes per profile. Capture a window early, after thermal soak and after successive encounters. Compare p95/p99, frames over 16.7/33.3 ms, battery loss, thermal throttling and memory. Repeat with recording off for overhead. Verify camera gestures, zoom boundaries, dense contacts, occupied PoIs, storms, assessment, beam volleys, shields, explosions, all camera modes, victory, Command Center, FTL, suspend and Continue.
4. Check baked shadows, terrain clipping, all living formations during lane advances, card cameras and overview return. Repeat with Reduced Motion. Try adaptive separately and count scale changes, text stability and stalls. Compare captures for silhouettes, star definition and thin highlights. Follow with web and desktop smoke checks, including resized and high-DPI windows.

The phone, browser export, APK, hardware counters, thermal performance, full regression matrix and hosted CI were not tested here. Sustained 60/30 FPS remain device targets.

## Starfront zoom and travel follow-up

A real Android Mobile/Adreno 660 trace at internal 1608×720, Mobile 60, glow enabled and stellar shafts disabled showed approximately 60 FPS stationary, 52 FPS zooming before travel, 34 FPS during travel, and 43 FPS after travel. During travel p95 was 43.3 ms and the worst frame was 222.5 ms. Median sampled viewport GPU time rose from about 10.1 to 16.4 ms. This is a mixed rendering/main-thread problem; the render CPU measurement does not include GDScript simulation or synchronous saves.

The focused fix retains the same graphics, simulation timing, input targets and save semantics. Baseline regressions reproduced 12 dock layouts on 12 identical status updates, 196/224/280 hidden service visibility changes over 14 updates in three far-view seeds, and five full decode calls replacing an existing valid checkpoint. Afterward the tests pass: repeated dock layout is bounded, no faded-service visibility churn, and only three full decodes. Each file is still freshly read, the exact contents must match to reuse a validation inside the same transaction, and changed/corrupt files are rejected. No checkpoint is deferred or skipped.

A local, instrumented headless run used the reported system seed and a real free-travel order until a contact. Over 450 travel frames, 454 HUD layout calls fell to four; initial save means were 28.2 ms before and 22.3 ms on an intermediate candidate. A final repeated run still averaged 27.8 ms over three saves, so no stable elapsed-time saving is claimed. A costly contact/assessment frame remained (107 ms in the final headless run). An early probe emitted a teardown error when freed during assessment attachment; the checked-in probe waits for overview or assessment to settle and finished without script errors. These measurements do not replicate the repeated Android-only large frame gaps or establish their full root cause.

Run the new probe from an imported checkout, using a fresh temporary user directory (the probe changes local presentation preferences and uses its own distinct checkpoint path):

```bash
export XDG_DATA_HOME="$(mktemp -d)"
godot --headless --fixed-fps 60 --path . --script tools/profile_starfront_travel.gd -- 1300285865354961780
```

The developer performance JSON now includes `map_zoom_ratio`, `map_pinching` and `map_traveling` on map samples, and `script_work` per sampling window, containing calls, total microseconds and maximum duration for navigation, checkpoint saves, strategic presentation, map update, and HUD layout. These scopes nest, so do not sum them as independent work. Missing counters mean no scope was recorded in that window. Profiling is opt-in. Repeat the same phone sequence with recording off for comparison, then capture stationary → pinch both directions → travel while pinching → stationary again. Compare frame p95/p99 and large spikes against the scoped CPU work and viewport GPU samples; no physical-device fix is claimed until this repeat.


### Follow-up after persistent phone stutter (27 December)

The reported symptom persists after the HUD/save optimization. A real modern chart regression found that the hidden world selection rings behind visible service holograms were still shown then immediately hidden each update: 252, 280 and 336 visibility changes across fourteen settled updates, on three seeds. The corrected final-visibility assignment yields zero; no service, occupation or hostile markers were removed. The lens controller was also submitting unchanged uniform data every frame (48 setter writes over twelve identical updates in a headless property probe, now zero), even when stationary. Valid camera motion still updates the projected flare immediately, and covered/offscreen maps still disable it. Edge contact allocation now exits immediately when its nearest possible slot is free and considers only candidates closer than the current valid best; 360 deterministic comparisons include clustered reservations and interior fallback and match the original exhaustive allocator exactly.

The reported-seed headless profile recorded the same 240 stationary, 480 zooming and 450 travel frames. Edge-contact scope fell from 52.98 to 35.13 ms total while zooming and from 46.39 to 28.62 ms while traveling, in one before/after pair under concurrent build load. Overall zoom p95 went from 1.45 to 1.96 ms, travel p95 from 2.62 to 2.47 ms and the costly contact frame remained about 100 ms. These are CPU-only observations; no overall frame-rate improvement is established. The exact font fade, visual composition, lens sample count, gameplay and persistence remain unchanged.

The opt-in JSON now splits `map_update` into `map_lens_depth`, `map_marker_projection`, `map_labels`, `map_edge_contacts`, `map_marker_overlap`, and `map_sector_summary`. The rendered engine may still incur work after the GDScript callback (including Label3D mesh regeneration on color updates). Repeat the same phone sequence and compare the new counters alongside GPU timings; do not treat the eliminated churn as proof of the phone's full bottleneck.
