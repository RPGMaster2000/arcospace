# Starfront checkpoint costs during pinch and travel

**Defensive fix. The reported Android symptom remains unverified.** On Linux, replacing a checked save took a median 37.23 ms on main and 18.03 ms with the change. The full route still had large contact spikes and worse p99 in the first two pairs. Keep the OnePlus issue open.

## What blocked the map

The [earlier OnePlus capture](android-loading.md#physical-evidence-before-this-branch) recorded 13 travel intervals above 60 ms, a 150.29 ms p99 and a median sampled GPU time of 16.33 ms. It predates the new scopes. Its travel tag alone cannot identify pinch, an autosave or presentation waits.

On current main at `a98d6117`, dispatch and two later events each performed a synchronous replacement. Each replacement validated three payloads (in-memory, prior and read-back). Temporary timers inside the decoder showed repeated `refresh_defense_bodies` calls, each typically 3–4 ms, rebuilding visual geometry and chart placement for states immediately discarded. Entry decoding also rebuilt the entire doctrine card catalog for each of eight developed enemies.

Only the playable decode now builds derived collision bodies, after the last validation. All three validations still run, including saved geometry, active rifts, decks and every enemy record. One local card lookup serves those enemy checks within a payload. Checksums, exact-content transaction reuse, write order, flush, recovery, simulation, shaders and input are unchanged.

### Isolating the work

One headless process, ship 0, grid progression, seed `1300285865354961780`, one initial write per private store and 24 further `save_run` calls per variant on the same initial state. Reverse the four-variant order on alternate rounds. Each final file had identical bytes (SHA-256 `24416535b5a49bf1318445ed7432276f8d45ed32fcefda96488301964be8bccb`) and restored the original decorative body. No timing threshold is enforced in tests.

| Checked replacement | Median ms | p95 ms | Worst ms |
|---|---:|---:|---:|
| A · main | 37.23 | 73.59 | 123.47 |
| One enemy card lookup per decode | 29.68 | 45.20 | 52.41 |
| Build bodies only on playable restore | 23.03 | 34.68 | 35.48 |
| B · both | 18.03 | 24.72 | 25.98 |

## Matched full routes

Godot 4.7.2 ed1daf0bf, Linux, two CPU cores of quota, 1608×720, Mobile 60, glow on, shafts and adaptive off. The normal expedition scene uses private checked saves, cinematics skipped and the same ship and seed as above. Two synthetic fingers go through viewport input. Pinch target ranges from 0.75× to 1.75× fitted zoom. Free travel runs from (−22.43487, 0, −5.77409) toward (34.8, 0, 34.8) until interception. Today's generator cannot reproduce the original phone save or exact finger history.

[Paired frame and scope data](starfront-travel.csv) lists every phase. Full headless runs used separate processes in A/B travel-only then B/A travel-with-pinch order, each preceded by still and pinch. Wall intervals use fixed simulation steps. Frame percentiles use nearest rank. Dispatch precedes sample 1 and is excluded from percentiles and counts. Script totals include dispatch. Scopes nest and cannot be summed. Blank fields are unavailable.

| Headless A → B | Frames | p95 ms | p99 ms | Worst ms | >33 / >60 ms |
|---|---:|---:|---:|---:|---:|
| Still before combined route | 240 | 1.42 → 1.46 | 2.08 → 3.00 | 6.02 → 3.16 | 0 / 0 → 0 / 0 |
| Repeated pinch before combined route | 480 | 3.10 → 3.32 | 4.59 → 5.91 | 5.99 → 8.61 | 0 / 0 → 0 / 0 |
| Travel | 450 | 3.72 → 5.52 | 6.92 → 13.48 | 259.80 → 333.47 | 2 / 1 → 3 / 1 |
| Travel with pinch | 450 | 5.50 → 6.01 | 14.80 → 29.67 | 241.06 → 210.11 | 2 / 1 → 4 / 2 |

- Dispatch fell from 50.13 to 31.80 ms and 51.52 to 35.53 ms. The three save scopes together fell from 109.90 to 85.18 ms and 112.75 to 60.52 ms. Sample 378 took 42.21 → 47.01 ms in travel and 43.04 → 28.78 ms with pinch.
- Contact at sample 450 dominated. In the combined route, `navigation` peaked at 234.10 → 205.65 ms, including `strategic_presentation` at 193.37 → 185.58 ms and a save at 39.74 → 19.22 ms. Temporary timers in a separate diagnostic saw 70 ms attaching the preview board, 11 ms instantiating and 10 ms configuring the panel under concurrent load. Rendered contact paints the frozen map before board attachment, so its work can fall outside this interval.
- On A with pinch, maximum marker projection, overlap, labels, edge contacts and lens/depth were 1.84, 2.82, 2.86, 2.06 and 1.31 ms. Four HUD layouts cost 0.94 ms total. On B a label outlier of 85.47 ms coincided with 11.55 ms of sector summary work. The patch changes neither path. No inference about Android scheduling follows from one desktop outlier.

### Repeats and controls

Ten fresh expedition scenes in one headless process ran the same combined route. The first six switched only the store script in A/B/B/A/B/A order. Two further runs disabled persistence after launch (`off`). Two more also disconnected `defense_advanced` from the presenter's `_defense_span_committed` for the first 400 samples and restored it before contact (`no-sync`). These two controls were temporary diagnostics. Live game behavior remains unchanged. All ten encoded state hashes matched at sample 400 and again after contact. Sampling the hash adds a little work to the next interval. The first repeat overlapped a test process during startup.

| Median per run, ms | Dispatch | Three saves | Sample 378 | p95 | p99 | Worst |
|---|---:|---:|---:|---:|---:|---:|
| A, three runs | 50.05 | 103.96 | 42.67 | 4.57 | 13.49 | 144.42 |
| B, three runs | 35.58 | 59.98 | 28.27 | 4.98 | 10.28 | 124.09 |
| Saves off, two runs | 15.42 | — | — | 4.26 | 6.73 | 108.81 |
| Saves and early fleet presentation off, two runs | 12.51 | — | — | 3.50 | 7.25 | 106.89 |

Through sample 400, suppressing fleet presentation with saves off reduced total navigation time from 429–448 ms to 131–133 ms. It includes snapshot construction and contact and HUD updates. This is steady work worth tracing on device, but even with those controls the final assessment took over 100 ms. The largest label scope across the ten repeats was 17.89 ms. The earlier 85 ms label spike did not recur. No blanket reduction in chart detail is justified.

## Desktop Vulkan Mobile

Mesa llvmpipe 25.0.7, LLVM 19.1.7, Xvfb, 1608×720. This is the real Mobile rendering path on software Vulkan. It shares CPU resources with scripts and uses desktop scene assets and instance counts. Every measured interval exceeded both thresholds. GPU times here are viewport timestamps on a software device. They cannot estimate Adreno FPS. The first attempt to draw selected windows of a full-length sweep was stopped during zoom after 162 seconds. For the matched runs, each fresh scene rendered 16 still frames, two 24-frame pinch cycles, then the first 48 travel frames with or without the same two cycles. Each had 12 warm frames. One process used the same A/B/B/A store order as above. This captures the dispatch save only. At these sample sizes p99 equals worst.

| A → B, ms | p95 | p99 / worst | Render CPU | Viewport GPU | View / total draws |
|---|---:|---:|---:|---:|---:|
| Still before combined route | 744.46 → 686.61 | 744.46 → 686.61 | 0.84 → 0.80 | 371.21 → 309.12 | 120 / 701 |
| Pinch before combined route | 571.27 → 506.09 | 694.71 → 584.34 | 0.68 → 0.82 | 334.40 → 280.64 | 114 / 713 |
| Travel | 403.31 → 459.51 | 448.43 → 549.97 | 0.70 → 0.68 | 262.58 → 299.43 | 123 / 714 |
| Travel with pinch | 655.98 → 530.12 | 733.84 → 659.51 | 0.80 → 0.75 | 348.71 → 336.51 | 121 / 723 |

All four runs matched on the encoded state after 48 movement frames. Dispatch in travel was 99.69 → 138.43 ms (save 51.16 → 28.72 ms), and in travel with pinch 72.70 → 64.02 ms (save 41.69 → 30.11 ms). The save improvement does not establish a rendered frame-time win.

### Render controls

In separate diagnostics the seed had one storm, one asteroid field and 17 markers. At 1.25× fitted zoom, five warm frames and ten measured per switch, full-scene viewport GPU medians were 234 and 323 ms at start and end. Hiding only the sky, storm or asteroid field gave 201, 277 and 263 ms. Minimal labels gave 277 ms. Hiding marker canvas layers reduced total draws from 701 to 469 with viewport GPU at 291 ms. The lens switch gave 150 ms. The full-scene drift is large and these are different workloads from live travel.

Repeating one 24-frame pinch after six warm frames at 1.25× with experimental lens effects on/off/off/on gave viewport GPU medians of **239 / 147 / 190 / 291 ms**. All four had 114 viewport and 732 total median draws and the same 92,428–104,998 visible primitives. The projected sun uniform changed on 15 of 24 frames with the effect enabled. Switching the effect off removes both its updates and its compute/composite work, so the gain cannot be assigned to uniform writes alone. The cumulative draw pipeline count went from 31 to 62 on the first switch then stayed flat. No evidence of repeated compilation on every pinch.

Setting the diagnostic viewport mesh LOD threshold to zero increased visible primitives to 124,344–133,864, with 227 ms GPU versus 291 and 272 ms in adjacent default-threshold sweeps. This one noisy comparison cannot isolate camera-driven LOD, culling or material changes. No layer or rendering default changed in the patch. The existing lens switch is the strongest renderer lead for a matched device test.

## Reproduction and safeguards

Use a fresh user directory and import each checkout independently. Copy the branch travel tool into the main checkout before comparing. Run sequentially, with warm shader caches. The ordinary probe uses direct camera zoom. Adding `pinch` enables synthetic finger input and sets Mobile 60, glow on and shafts off in the disposable profile. `short` limits the route to two faster sweeps and the first 48 movement frames.

```bash
out=$(mktemp -d)
export XDG_DATA_HOME="$out/user" XDG_CONFIG_HOME="$out/config" XDG_CACHE_HOME="$out/cache"
godot --headless --editor --import --quit
for mode in travel-only zoom; do
  args=(--audio-driver Dummy --fixed-fps 60 --script tools/profile_starfront_travel.gd -- 1300285865354961780 "$mode" pinch)
  godot --headless "${args[@]}"
  godot --rendering-method mobile --rendering-driver vulkan "${args[@]}" short
done
python3 tools/run_regressions.py --skip-import --script expedition_save_test --script enemy_development_test --script expedition_resume_test
```

On hardware, omit `short` for the whole rendered route. The CSV's `draws` is the map viewport, `total_draws` covers the whole frame, and `pipeline_draw` is the cumulative counter at phase end. Render CPU excludes most game script work. `checkpoints` in the tool's JSON gives one-based sample, wall interval, cumulative calls and save time since the preceding event. Sample zero is the separately timed dispatch.

A second, temporary headless harness used the same menu flow as `profile_return.gd`, `--playtest`, tutorials skipped, ship 0 and the reported seed. It launched from the title through ship selection with real persistence, pinched through contact 1 and read back the matching contact and collision bodies. This exercises the locked flow separately from an unsaved Developer Testing launch. Several profiler runs reported two ObjectDB instances at shutdown. The standalone resume test missed the Save and Quit button on both main and the patch. The normal runner, which disables battle cinematics and HUD boot, passed on both commits. No fixture, test deadline or presentation logic changed.

## OnePlus 9 Pro verification

1. On a cool device, hold refresh, power mode, brightness, internal 1608×720, Mobile 60, glow on, shafts and adaptive off constant. Repeat still for 10 s, two-way pinch for 12 s, travel without pinch then travel with pinch for 15 s each. Restart from the same save if intercepted. Compare regular saved play separately from seeded Developer Testing, which bypasses writes.
2. Export the rolling capture. Compare p95/p99/worst, 33 and 60 ms counts, actual pinch and movement flags, viewport GPU time and draw counts. Match slow intervals with the same or preceding scope peak. Include the order tap, mid-route events and assessment attachment. Compare against recording off. Check pinch and retargeting, edge markers, labels, frozen contact, Save and Quit, suspend and Continue.
3. Separately alternate Developer Settings → Experimental lens effects on/off/off/on at fixed pacing and zoom. Restore the original setting. Compare GPU time, frame tails and cooling, including a sustained 15-minute run.
4. Use the existing [matched pacing builds](android-loading.md#matched-pacing-builds) on an isolated test installation. Alternate 0/2/2/0 from the same build and check Android FrameTimeline. Ready frames presented every second refresh only in mode 0 would implicate pacing. Late-ready frames with CPU or GPU peaks need separate attribution. Do not infer a 30 FPS cap from a travel average near 33 FPS. Check recovery after 30 seconds idle and use Mobile 30 as a positive control.
