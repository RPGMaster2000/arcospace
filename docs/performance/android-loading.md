# Android loading and Starfront performance after #375

**Android status — defensive fix; reported symptom unverified**. The desktop runs show much shorter uninterrupted work during terrain construction and less script time per moving fleet. They still show expensive frames. No post-change OnePlus trace, thermal result or Swappy comparison is available.

## What to fix first

1. **Covered construction blocked presentation.** On main, mounting a valley and waiting for the next process callback took one interval of 1.44–2.89 seconds. The cover could paint before entry but could not animate during that work. Starfront also combined UI creation, world generation, materials, contacts, labels and initial rendering. Both paths now give control back to the compositor throughout construction.
2. **Moving ships repeated battle serialization.** Per-contact modifier previews were building full frozen receipts, duplicating configuration and visuals and round-tripping JSON. The new ID-only lookup shares precedence and tie rules with battle entry. Real battles still freeze their receipts. Across 450 travel-and-zoom frames, strategic presentation fell from 377 to 237 ms. Checkpoint writes and the final interception remain expensive. Three checked saves still took 93 ms combined. The offline dispatch itself took 50 ms outside the travel distribution.
3. **Rendering pressure rises on the phone.** During movement the old capture's median viewport GPU time was 16.33 ms against a 16.67 ms frame budget. That leaves very little margin. The old capture lacks script spans, exact pinch samples, GPU fences and thermal state. Neither the old viewport samples nor three desktop saves explain all 13 travel intervals over 60 ms. Draw pipeline totals rose around travel onset and then stayed near 66 through most of it. Repeated shader compilation remains unproven.
4. **A recurring 30 FPS plateau needs a separate experiment.** The pinned engine's Vulkan policy disagrees with the editor labels. The shipped control is unchanged until matched device evidence exists. A perfectly paced 30 FPS can also be the selected power profile. More frequent presentation can increase sustained heat.

## Physical evidence before this branch

Recomputed from the [supplied Android capture](https://docs.google.com/document/d/1XgkyM8AXkFkoQk1aIGpavh7PtpBp9enf7cljt_lHjAM/edit), playtest.2, Adreno 660, Mobile 60, 2412×1080 output, 1608×720 viewport, glow on, shafts and adaptive off. Seed `1300285865354961780`. Values are milliseconds with nearest-rank percentiles. Render columns are medians of sparse viewport samples. Draws here are total frame draws.

| Capture seconds | Frames | p50 | p95 | p99 | Worst | >60 ms | CPU / GPU | Draws |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| 2.36–10, likely still | 458 | 16.65 | 18.03 | 19.00 | 25.19 | 0 | 1.34 / 10.08 | 715 |
| 10–24.314, initial zoom | 735 | 18.04 | 29.40 | 33.79 | 47.69 | 0 | 1.03 / 11.40 | 693 |
| Travel tag, 24.314–43.727 | 654 | 26.20 | 43.31 | 150.29 | 222.47 | 13 | 0.95 / 16.33 | 766 |
| Map after travel | 734 | 21.01 | 35.66 | 45.57 | 104.53 | 2 | 1.01 / 14.16 | 782 |
| All | 2,581 | 19.54 | 35.74 | 47.90 | 222.47 | 15 | 1.00 / 13.73 | 724 |

The 10-second split approximates the reported input sequence. Only travel has an explicit section boundary. The first two travel gaps were 178 and 222 ms. Other peaks occurred well into the leg, including 150 ms at 36.91 seconds. The first interval back on the map was 99 ms. Repeat with the new interval and scope IDs before attributing these to saves, input, rendering or pacing.

## Desktop benchmark

Baseline [82633073](https://github.com/RPGMaster2000/arcospace/commit/82633073b769c4479f4066e8f671f9d3998db1bb) and this branch, Windows, Godot 4.7.2 stable official ed1daf0bf, Intel Arc 140V, Mobile Vulkan 1.4.348. Native desktop GPU. The Compatibility tests used Intel OpenGL. Headless measurements below are CPU-only. No software-renderer performance estimate is mixed in.

[Frame distributions, timing, draws, memory and output hashes](android-frames.csv) · [Script scopes with counts, totals and peaks](android-scopes.csv). Each pair ran sequentially, baseline first. Single pairs are sensitive to background load, caching, boost and temperature. Fixed simulation steps make the input sequence reproducible. The desktop display paced many intervals near 13.33 ms despite a requested cap of 60. These measurements cannot establish Android FPS. Blank counters are unavailable. A parked view reports zero draws. Memory is process static allocation and engine-reported video memory, not Android PSS.

### Covered construction

Times in ms from add_child through preparation and the next process callback, including map priming. Resource lookup and scene instantiation before mounting are outside this probe. A callback is an opportunity to update the cover, not proof of a displayed frame. This probe uses the normal wall clock. Each cell gives main → branch.

| Scene / seed | Intervals | p50 | p95 | p99 | Worst | Total |
|---|---:|---:|---:|---:|---:|---:|
| Map 1042 | 3 → 18 | 7 → 22 | 1482 → 350 | 1482 → 350 | 1482 → 350 | 1491 → 1089 |
| Map 1043 | 3 → 12 | 3 → 13 | 1064 → 252 | 1064 → 252 | 1064 → 252 | 1069 → 564 |
| Map 1044 | 3 → 10 | 3 → 10 | 760 → 90 | 760 → 90 | 760 → 90 | 766 → 285 |
| Valley 44 | 1 → 104 | 2890 → 13 | 2890 → 45 | 2890 → 334 | 2890 → 654 | 2890 → 2417 |
| Valley 45 | 1 → 97 | 1757 → 13 | 1757 → 34 | 1757 → 296 | 1757 → 296 | 1757 → 1635 |
| Valley 46 | 1 → 98 | 1436 → 13 | 1436 → 24 | 1436 → 299 | 1436 → 299 | 1436 → 1648 |

Worst valley gaps fell 77–83%. Seed 46 took 213 ms longer overall. The first valley still had a 654 ms frame. The headless valley worsts fell from 1037 / 1038 / 946 to 84 / 84 / 75 ms. The gap between rendered and headless results warrants tracing first-use rendering and uploads. The three heightfield and baked-mask hash pairs matched on both paths. The lifecycle regression also compares actual height, route and mask buffers.

### Starfront at 1608×720

Main → branch. Time in ms. CPU and GPU are measured render medians for the map viewport, separate from GDScript. The travel probe issues a real free-travel order and stops at contact. Travel-only shares the same preceding zoom sweep. Dispatch starts before the first timed movement sample.

| Phase | p50 | p95 | p99 | Worst | CPU | GPU | Draws |
|---|---:|---:|---:|---:|---:|---:|---:|
| Still, 240 | 13.33 → 13.34 | 13.41 → 13.45 | 13.59 → 13.67 | 13.84 → 13.75 | .26 → .27 | 3.57 → 3.41 | 131 → 131 |
| Zoom, 480 | 13.33 → 13.33 | 13.53 → 13.54 | 13.69 → 13.74 | 13.78 → 14.17 | .26 → .26 | 3.61 → 3.61 | 124 → 124 |
| Travel, 450 | 13.33 → 13.33 | 13.48 → 13.46 | 13.76 → 13.80 | 70.59 → 64.45 | .26 → .26 | 3.59 → 3.60 | 134 → 134 |
| Travel + zoom, 450 | 13.33 → 13.33 | 13.50 → 13.51 | 13.68 → 14.02 | 64.37 → 62.23 | .28 → .28 | 3.62 → 3.62 | 132 → 132 |
| Headless travel + zoom | 1.64 → 1.36 | 2.24 → 1.69 | 4.84 → 2.88 | 96.94 → 100.30 | — | — | — |

The Vulkan travel-and-zoom p99 increased slightly. The desktop frame rate was essentially flat. Headless p95 fell 24%, but the worst CPU frame grew slightly. The largest measured Vulkan navigation scope on the branch reached 59.7 ms at frame 1180. The worst save was 32.3 ms at frame 1108. These separate peaks are useful leads for the next phone capture.

| Main-thread totals, ms | Travel | Travel + zoom |
|---|---:|---:|
| Navigation including nested work | 558 → 410 | 549 → 405 |
| Strategic presentation | 382 → 238 | 377 → 237 |
| Map update | 234 → 230 | 309 → 283 |
| Sector summary | 3.5 → 3.4 | 33.1 → 20.9 |
| Label scope | 46.0 → 46.3 | 47.1 → 44.1 |
| Lens depth | 12.1 → 12.2 | 15.3 → 15.3 |
| Three checked saves | 107 → 98 | 96 → 93 |
| Dispatch, measured separately | 61.9 → 50.0 | 51.4 → 49.8 |

Scopes overlap. Do not sum them. The 450-frame travel-and-zoom endpoint reported 214.4 → 214.6 MB static and 426.3 → 426.3 MB video. No evidence here supports changing the existing world text, lens, storm or LOD quality. Reusing the earlier HUD, marker and lens work keeps those settled costs low.

### Title, interfaces and combat at 960×540

The return tool starts at SceneTree initialization, after engine boot. It measures the first title callback of a fresh process, ship selection, a seeded launch with ship 2, save and quit, then two Continues. The first call loads the rules and creates a scratch save store. Startup includes no OS launch or APK unpack time. No device cache was cleared. Durations include presentation and UI work.

| Wall time ms | Total main → branch | Worst interval main → branch |
|---|---:|---:|
| Process-cold title | 4690 → 4656 | 4690 → 4656 |
| First selection | 232 → 191 | 218 → 179 |
| Launch | 4289 → 5136 | 934 → 650 |
| First save and title | 200 → 732 | 163 → 695 |
| Continue 1 | 453 → 493 | 215 → 101 |
| Save and title 2 | 193 → 195 | 157 → 157 |
| Continue 2 | 466 → 480 | 226 → 94 |
| Save and title 3 | 224 → 202 | 189 → 165 |

The launch and first return took longer in this pair. Continue spread the costs across 29 callbacks instead of 22, raising p95 even as its worst gap fell. There was also substantial run-to-run variation. An earlier pair under concurrent regression load saw 329 → 303 ms for the first save and title. Treat initial title construction, full UI creation and first render as remaining costs.

The slice probe waits eight warm frames before 48 measured frames. Here the preparation column times the action or synchronous scene mount. The next columns describe steady or active frames. Each view is measured separately. See the CSV for first-frame maxima, p50, p99, CPU, GPU and memory. In 48-frame samples p99 equals worst by nearest rank.

| Scenario | Preparation ms | p95 ms | Worst ms | Viewport draws |
|---|---:|---:|---:|---:|
| Command Center open | 495 → 531 | 13.49 → 13.43 | 13.63 → 13.54 | map parked |
| Command Center close | 58 → 56 | 13.41 → 13.46 | 13.52 → 13.49 | 82 → 82 |
| PoI open | 14.7 → 14.7 | 13.42 → 13.45 | 13.46 → 13.48 | 71 → 71 |
| PoI close | 13.4 → 20.7 | 13.55 → 13.57 | 13.62 → 13.84 | 82 → 82 |
| Storm battle | 201 → 172 | 13.52 → 13.47 | 240.29 → 13.85 | 35 → 35 |
| Weapon effect | — | 13.91 → 13.49 | 23.24 → 25.46 | 37 → 37 |
| Direct valley control | 2254 → 2368 | 13.54 → 13.53 | 13.62 → 13.64 | 353 → 353 |
| Lane camera | — | 13.53 → 13.42 | 13.53 → 13.59 | 178 → 178 |
| Ground order 1, 60 frames | — | 13.50 → 13.56 | 22.64 → 18.28 | 164 → 164 |
| Ground order 2, 60 frames | — | 13.59 → 13.73 | 18.23 → 18.17 | 157 → 157 |

The direct valley control uses the legacy inline API. The staged entry is measured in the covered table above. At steady state the valley retained 290,097 primitives, 353 draws, 0.9 scale, 243.7 → 245.0 MB static and 471.0 → 471.0 MB video. Its lane switch recorded a 450 → 481 ms warm-frame spike. The isolated storm outlier disappeared without a corresponding battle change. A separate earlier first-use run recorded 19.8 s for the first valley render interval. Neither observation isolates driver pipeline compilation. Materials, particle capacity, device uploads, GPU waits and screenshot readbacks need separate profiling on Android.

Two headless journey/order cycles covered four interceptions, assessments, promotion to combat, forced victories, return to chart, FTL departure and two orders or passes per ground encounter. First assessment attachment took 69 → 74 ms. First restored-map p95 was .41 → .41 ms. Ground order p95 was .49 → .53 and .47 → .47 ms. Both builds retired to 22 nodes and zero reported orphan nodes after each route, including the lazy music voice. One orphan appeared transiently in assessment samples. The last orders retirement used 403.9 → 400.5 MB static. Desktop exit warnings remain, including 86 → 84 ObjectDB instances in the draw probe and four in the new Vulkan cover probe. This is short-run evidence only.

## Implementation and remaining work

- **Asset lifetime.** Ship selection requests the expedition scene and its preload dependencies, including shaders. Return to title requests the menu while the cover paints. A generated chart requests its chosen panorama. A valley requests its biome-specific road material, textures, models and scans during terrain work. Each budget issues at most two path requests at once, retains successful resources only for its owner and drains outstanding requests on cancellation. Shared dependencies still use Godot's resource cache. A failed prefetch can fall back to the existing normal load.
- **Worker ownership.** One numerical job can run at a time across builds. The detached terrain sampler builds heights, graded road/foundation data, normals and colors. Rows skip pads that cannot reach them. Shadow resampling, projected face rasterization, horizon sweep, filtering and byte conversion use private buffers. Node traversal, mesh extraction, resource assignment, scene mutation, collision, material and texture creation remain on the main thread. A weak owner and generation ticket prevent stale publication. The process callback reaps completed jobs after cancellation. A running job finishes before the next job starts.
- **Main-thread schedule.** A soft 6 ms deadline checks between chart batches, road and scatter work, geology, formations, structures, collision and lighting operations. It cannot interrupt a single engine call, deferred tree work or a render. Direct scene consumers retain synchronous setup. Web executes numerical work inline. Covered paths park the map during assembly and prime projections, camera and lens before release. Reduced Motion keeps the static cover. A ground checkpoint is available while construction runs, and the playable scene is published only when complete. The last strategic notice is dismissed before assault. Enemy contact retains the frozen map texture and promotes its existing board.
- **Runtime.** Immutable sector orbit samples live on one chart. Camera projection and clearance still follow live poses. Marker tooltips and input filters use their final state. Halo and route shader settings update when values change. Existing world text, sky and weather layers, asteroid instancing, planet and ring materials, trails, selection effects, particle budgets, typography and visual options stay intact. No sampling throttle changes strategic time. JSON churn is reduced in the preview path. No managed-GC pause was measured. The save codec, recovery checks, historical fixtures and gameplay clocks are unchanged.
- **Next measurements.** Trace the first render after adding a world or weapon, the largest navigation frame, scene-tree deferred callbacks and synchronous checkpoint validation and I/O. Use a matched render capture to separate GPU execution from waiting on presentation. A background saving design would need ordered commits, explicit error recovery and suspend durability before replacing current writes. Measure Command Center separately from screenshot collection. A follow-up map-only diagnostic on main opened it in 58 and 21 ms with just 3.5 and 2.3 ms in the backdrop readback. The 495–531 ms full-route spikes cannot be assigned to that readback alone.

## Verification and visual evidence

The Windows import exited successfully but emitted an editor safe-save warning. Local regression commands used that import with `--skip-import`. The full headless runner with four workers passed 293/293 in 1,140 seconds. It had selected its suite before the new test was added. Seventy scripts reported shutdown warnings. The final focused run included the added test and the changed assertions. All eight passed, including 62 covered-build checks and 24 capture checks.

- The first focused failure was `planetary_valley_baked_shadows_test` reporting that existing callers now needed to await `bake()`. Separate inline and covered entry points restored the historical API. Its 34 checks passed.
- The first Compatibility liberation run timed out waiting for the input barrier because the assault became visible to callers before construction completed. Publication now waits for the model, settings, terrain and controls. The first Mobile chart run logged a missing halo metadata key despite passing assertions. Guarding the read fixed the diagnostic. Both renderers passed the liberation, label, valley render and cinematic launch checks on rerun. One earlier Compatibility launch run timed out at 120 s. Its unchanged rerun passed in 21.3 s.
- Both desktop renderers also passed the combat handoff, presentation, smoke and lens checks. The Mobile angle entrance and controls passed locally. The unrelated [main hosted Mobile job](https://github.com/RPGMaster2000/arcospace/actions/runs/52240410936/job/161548346177) failed the rear-angle sequence at stages 4/5. These are separate environments. The PR's hosted results must be checked on its own commit.
- The Mobile desktop display test printed zero failures and then timed out at 120 s twice. Main also reproduced the shutdown timeout. A diagnostic that held the title budget through the test exited cleanly. Waiting only for the restored frame still left a shutdown hang. The regression now consumes the title prefetch before directly mounting the chart, checks the restored cap and viewport after a draw, then crosses a process boundary after freeing the board. The precise engine-side shutdown cause is unconfirmed. The original checks and timeout remain intact. The final test passed headless, Compatibility and two consecutive Mobile runs (13.2 and 14.3 s).
- Compatibility `expedition_resume_test` first passed, then failed twice at the opening-state comparison. A field-level diagnostic with the runner's cinematic and HUD boot flags reproduced the same mismatch on main and the branch. Decks and RNG agreed. Hull changed from 23 to 1. The modal had paused opening effects, so the test injected damage before the first turn settled. A timing trace showed no turn checkpoint before the mutation and a settled checkpoint with Hull 1 afterwards. The test now waits for the real turn-ready state and asserts original Hull in the checkpoint before simulating damage. The exact equality check and historical fixtures are unchanged. Both headless and Compatibility reruns passed.

### Captures

[Starfront zoom and weather](android/mobile-chart.png) · [Assessment](android/mobile-assessment.webp) · [Space combat](android/mobile-combat.webp) · [Covered assault](android/mobile-cover.png) · [Mobile reveal](android/mobile-assault.png) · [Compatibility reveal](android/gl-assault.png)

The 20:9 assault captures show the lane strip clear of the previous strategic reinforcement message. Tests also check elapsed-time animation, a painted opaque plate, repeated entry, handoff ownership and final release. Screenshots cannot show continuous pacing. The ship selection PNG matched byte for byte. Godot `Image.compute_image_metrics` on the paired direct probe gave mean differences of 0.032 for overview, 0.137 for zoom and 0.013 for the valley on the 0–255 scale. Moving effects can differ locally. These checks complement the seed and geometry tests. Inspect edge markers near the lower HUD and actual touch readability on the phone.

## Android export and the 30 FPS question

The [4.7.2 Vulkan implementation](https://github.com/godotengine/godot/blob/4.7.2-stable/drivers/vulkan/rendering_device_driver_vulkan.cpp#L3504-L3524) and [upstream #123283](https://github.com/godotengine/godot/issues/123283) agree. With Android pacing enabled, the actual arguments to Swappy are as follows.

| Mode | Editor intent | Automatic swap interval | Automatic pipeline |
|---|---|---|---|
| 0, shipped control | Pipeline forced on | yes | yes |
| 1 | Automatic FPS, pipeline forced on | yes | no |
| 2, test | Automatic FPS and pipeline | no | no |

The [upstream correction](https://github.com/godotengine/godot/pull/123300) targets a later engine. Recheck source on upgrade. Mode 2 on 4.7.2 leaves Swappy enabled. Selecting it does not guarantee 60 FPS. Auto selects mobile density and a 60 cap on Android. Mobile 60 selects the same cap explicitly. Mobile 30 caps at 30. High uses authored density and the startup engine limit. Adaptive combat remains opt-in. The requested cap, display refresh, application intervals, render costs and actual presentation intervals are separate measurements.

[Android CI run 254](https://github.com/RPGMaster2000/arcospace/actions/runs/52240410943/job/161548345954) exported a debug APK on main with the pinned editor and matching templates. CI overrides the project revision and version code (254 versus the checked-in 1), supplies the key and selects the Android preset. The checked-in preset and workflow both use Mobile, the same landscape policy and ARM ABIs, and the same project pacing settings. No pacing override was found. That run used a temporary signer. There is no local APK, Android SDK, adb connection or OnePlus in this environment. Binary equivalence, the installed signer, device refresh, active Swappy behavior and thermal effects remain unverified.

### Matched pacing builds

1. Run **Build Android debug APK** manually at the branch SHA with `pacing_pair=true`. The workflow also produces the usual APK. Use only `pacing-0.apk` and `pacing-2.apk` from the same artifact. They share the same commit, 4.7.2 templates, Vulkan Mobile setting, version code and certificate. The job checks both package names and compares certificate digests. The additional export step was syntax-checked locally. It has not been executed on the hosted Android runner.
2. The pair uses `com.example.arcospace.pacing` and a separate data directory. It cannot consume the campaign installation's saves. Start an equivalent seeded test run. Keep both files for reversal. For further sessions use a persistent test signer. If the test ID is already in use with another key, stop and build with the matching key or a fresh test application ID. Never uninstall or clear the campaign app.
3. Check both APKs with the Android build tools. Keep their manifest and signature output with the commit and capture. Switch only after closing the app. A successful replacement retains the test data.

```sh
for apk in pacing-0.apk pacing-2.apk; do
  apksigner verify --print-certs "$apk"
  aapt dump xmltree "$apk" AndroidManifest.xml | grep -E 'package=|versionCode|versionName'
done
adb install -r pacing-0.apk
# Complete the first run, save and close the test app.
adb install -r pacing-2.apk
# Repeat the workload, then reverse the order with the same files.
```

### OnePlus 9 Pro checklist

- [ ] Record build SHA, OS, Snapdragon 888 / Adreno 660, graphics preset, refresh setting and measured Hz, brightness, battery level, power saver/game mode, charging and starting temperature. Disconnect charging. Keep brightness, resolution, refresh, adaptive off, glow on and shafts off fixed. Start at 60 Hz if available and repeat at the normal high refresh separately.
- [ ] Measure a fresh process from icon tap to interactive title, selection and launch. Time a second warm launch and two save/Continue/title cycles. Compare first-use versus warmed shaders without clearing data. Check the opaque hologram advances, blocks repeated taps and releases only after labels, lens, terrain and shadows settle. Repeat with Reduced Motion and Skip.
- [ ] Unlock Developer Access, start frame capture, then close Settings. On seed `1300285865354961780`, record 10 s still, 12 s repeated pinch, 15 s travel without zoom, then 15 s travel while pinching. Repeat from the same starting position if intercepted. Keep ship, route, zoom extrema and direction fixed. Use the same seeded developer launch for the A/B. Repeat ordinary play with real autosaves separately because developer launches disable persistence.
- [ ] Stop and export JSON within the rolling minute. Save the raw file locally. Compare p50/p95/p99/worst, counts over 33.33 and 60 ms, map zoom and travel flags, draws, pipelines, memory, viewport timings and `script_work`. Match `slow_intervals.end_frame` to the same or preceding `peak_frame`. The recorder runs before some scene callbacks. Settings pauses are excluded, covered simulation pauses are tagged loading, and parked targets have no GPU time. Repeat once with recording disabled.
- [ ] Visit and leave a PoI and Command Center. Intercept a fleet, check the frozen map and same assessment board, fire a weapon, return, then enter ground combat. Try all lanes, two orders, another biome, FTL and another ship. Suspend during construction and Continue an interrupted battle. Verify the same checkpoint, cards, seed and mission state, with no doubled inputs or stale notices.
- [ ] Alternate modes 0 / 2 / 2 / 0 from comparable cool starts. Use Mobile 60, then Auto, Mobile 30 as a positive control and High separately. If stuck near 33.3 ms, return to a light stationary view and trace recovery for 30 s. Record an Android System Trace with FrameTimeline if available. Compare actual presents with app readiness, render-thread waits and GPU work. A requested 60 with ready frames presented every second refresh under only mode 0 would support a pacing explanation.
- [ ] Repeat the loop unplugged for at least 15 minutes per mode. Capture minutes 1, 5, 10 and 15, battery change, thermal status, CPU/GPU frequency where available and recovery after cooling. Use `adb shell dumpsys thermalservice`, `adb shell dumpsys battery` and `adb shell dumpsys meminfo com.example.arcospace.pacing`. Compare late-session frame tails and energy alongside cold FPS before changing defaults.

## Reproduce the desktop measurements

Use two clean checkouts and the same editor. Import both independently. Copy the four branch profiling scripts into the baseline checkout. Use separate disposable user data outside any real play profile. These scripts set preferences and the return probe skips tutorials. The Windows run used an isolated APPDATA/LOCALAPPDATA pair shared across sequential runs. The active orders pair ran separately with other diagnostics active. The following shell example uses XDG directories.

```bash
out=$(mktemp -d)
export XDG_DATA_HOME="$out/user" XDG_CONFIG_HOME="$out/config" XDG_CACHE_HOME="$out/cache"
godot --headless --editor --import --quit
vk=(--audio-driver Dummy --rendering-method mobile --rendering-driver vulkan)
godot "${vk[@]}" --fixed-fps 60 --script tools/profile_return.gd
godot "${vk[@]}" --script tools/profile_covered.gd -- 3
godot "${vk[@]}" --fixed-fps 60 --script tools/profile_slice.gd -- "$out/draw" 48 1 mobile hangar map battle valley
for mode in zoom travel-only; do
  godot "${vk[@]}" --fixed-fps 60 --script tools/profile_starfront_travel.gd -- 1300285865354961780 "$mode"
done
godot --headless --audio-driver Dummy --fixed-fps 60 --script tools/profile_slice.gd -- "$out/flow" 60 2 mobile journey orders
godot --headless --audio-driver Dummy --fixed-fps 60 --script tools/profile_starfront_travel.gd -- 1300285865354961780 zoom
godot --headless --audio-driver Dummy --script tools/profile_covered.gd -- 3
godot "${vk[@]}" --fixed-fps 60 --script tools/profile_slice.gd -- "$out/active" 60 1 mobile orders
```

The CSV suite names follow these commands in order, with `zoom` and `travel-only` for the two loop iterations and `cpu` for headless travel. The reported seed selects today's generator. It cannot reconstruct the old phone save or exact input history. The journey fixture forces wins and exercises FTL departure only. Time complete campaign regeneration and normal play on device.
