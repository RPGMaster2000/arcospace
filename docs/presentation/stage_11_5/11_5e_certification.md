# 11.5E · Final integration and certification

The original measured baseline is main at `1777cef593d0b7a56f995db65ba9f85805c25ede`. PR #214 integrated the audit and CPU work. PR #216 integrated the sky shader. The lifecycle and certification work starts at `631ad786553a0f24c351dc3071dbfe8b3f9b1b1f`, including PR #217's HUD and Close Pursuit revisions. The final code and captures are at PR #220 checkpoint `c169ee24bfa6a6a7c982de92808e01aa72d2739d`.

The rerun uses the original serial fixture commands on Windows with Godot 4.7.2, RTX 3080 and i7-10700K. It uses both native renderer paths, 1280 × 720 Full and 686 × 384 Compact windows, the existing independent 3D render scale, the same deterministic encounters, disabled benchmark VSync and an uncapped engine setting. Stable scenarios warm for 36 frames and collect 120. The render scopes and transient effect windows follow the baseline. Both production modes exercise the same route inputs. A Vulkan viewport timing measures the selected viewport work. Whole-process intervals include rendering, scheduling, and the rest of the application.

PR #217 changed the Close Pursuit lens, card plane and console appearance. Those changes are visible in the production rerun. Use the same-process pairs in [the shader report](11_5c_rendering.md) for controlled before/after GPU timings at the same camera pose. Use [the CPU report](11_5b_architecture.md) for the isolated HUD comparison.

```text
godot --headless --path . --editor --import --quit
python tools/run_presentation_baseline.py --godot <godot> --results test-results/stage11-5/e-final/native
python tools/run_regressions.py --godot <godot> --skip-import --shard-index <1-or-2> --shard-count 2 --results <headless-shard-folder>
python tools/run_rendered_regressions.py --godot <godot> --skip-import --renderer <mobile-or-gl_compatibility> --shard-index <1-or-2> --shard-count 2 --results <rendered-shard-folder>
```

Run the performance capture independently of the regression jobs. Its SFX voice counter observes the scoped one-shot pool, and its tracked effect count observes the active battle effects owner. Use separate audio and memory tooling to measure the whole mix and process heap.

## What changed

- The board reuses unchanged display inputs, and the preference service caches the presentation reads used during combat.
- The sky shader skips star shading outside the existing visible contribution threshold. Cloud sampling, star distribution, lighting, and the world-ray projection use the existing treatment.
- The Combat Bench restores host music on an explicit return. Scene replacement keeps the successor's soundtrack in control. Music releases stopped streams, and the standalone lifecycle fixture retires those streams before process shutdown.
- The platform builds ship their runtime resources and current notices. The startup and lens tests run against the actual packs from outside the source checkout.
- The publisher's free archive and CC0 listing resolve the inherited BeamFX provenance gap. The source subset retains the existing animation and compatibility behavior. [Publisher listing](https://binbun3d.itch.io/beam-vfx) · [Project provenance](../combat-vfx.md)

## Performance and production route

| Workbench CPU probe, µs/call | Mobile baseline → final | Compatibility baseline → final |
|---|---:|---:|
| Display snapshot | 187.66 → 165.12 | 186.77 → 158.96 |
| Unchanged HUD refresh | 1,527.60 → 1,010.40 | 1,507.97 → 997.57 |
| Active drift step | 25.35 → 24.89 | 25.40 → 25.04 |
| Battle VFX preference | 180.14 → 0.43 | 176.76 → 0.45 |

The end-to-end rerun measured approximately 34% less time per unchanged HUD refresh. The earlier isolated Stage B run measured about 25–26%. The final number includes the intervening HUD revision. Drift remains within about 1 µs of the initial measurement.

| Viewport GPU, ms | Mobile baseline → final | Compatibility baseline → final |
|---|---:|---:|
| Classic | 0.271 → 0.240 | 1.496 → 1.482 |
| Low Telephoto | 0.288 → 0.255 | 1.485 → 1.432 |
| Over the Shoulder | 0.292 → 0.259 | 1.519 → 1.445 |
| Close Pursuit, new lens | 0.278 → 0.252 | 1.458 → 1.463 |
| Confrontation with drift | 0.291 → 0.258 | 1.458 → 1.486 |
| Confrontation with glow | 0.323 → 0.290 | 1.481 → 1.477 |
| Compact Low Telephoto | 0.154 → 0.136 | 1.494 → 1.403 |
| Cutting beam | 0.294 → 0.262 | 1.600 → 1.428 |
| Missile swarm | 0.293 → 0.261 | 1.472 → 1.498 |
| Shield contact | 0.296 → 0.263 | 1.479 → 1.527 |
| EMP | 0.081 → 0.076 | 0.102 → 0.097 |
| Destruction sample | 0.076 → 0.071 | 0.097 → 0.093 |
| Starfront overview | 0.276 → 0.276 | 1.490 → 1.452 |
| Starfront travel | 0.281 → 0.280 | 1.536 → 1.506 |
| Hangar | 0.151 → 0.151 | 0.386 → 0.377 |

Mobile Low Telephoto viewport CPU/GPU measured 0.080/0.288 ms before and 0.079/0.255 ms after. Its whole-application median, p95 and p99 were 3.04/45.82/46.00 ms before and 2.80/45.94/46.16 ms after. Compatibility stayed near a 16.67 ms median. The GPU gain reduces the cost of the scene but the frame tails remain. Compatibility performance varies between shots and events. Its missile and shield-contact GPU samples rose by 0.026 and 0.048 ms respectively, with the same draw and primitive counts and a near-flat p95. The matched shader comparisons likewise include gains and losses on GL. The reproducible Vulkan improvement is the basis for retaining the change.

Full Low Telephoto peaked at 22 Mobile or 49 GL draws and 32,620 visible primitives. Compact peaked at 20 Mobile or 43 GL draws and 19,888 primitives. Full Mobile texture allocation changed from 261.68 to 261.85 MiB after the HUD merge. The six Workbench rebuilds reached stable counts. Strategic memory remains resident where the mounted map requires it. This pass prioritizes CPU reuse and shutdown stability over reducing the shared texture cache.

In the Mobile production route, the hangar-to-map transition measured 15.70 → 15.65 s. Encounter entry to the first turn measured 6.27 → 6.28 s and the return to Warzone measured 8.30 → 8.32 s. These intervals include authored playback. The dense overview peaked at 274 draws and 151,716 primitives. A short travel window sampled a higher primitive peak while fleet positions changed. The seeded event trace is the better comparison for gameplay outcomes.

All twelve native capture processes completed. The two Warzone runs each matched all 123 baseline entries for approach, combat, card plays, weapons, feedback and final state after omitting the camera and screenshot entries. Both returned with three victories, 32 Hull and 24 Salvage. The Full and Compact Workbench captures, repeated rebuilds, and production Warzone routes exited without the earlier ObjectDB warning. The separate combat and Starfront benchmarks initially logged warnings on both backends. Verbose GL reproduced the same retained MP3 stream and playback objects. The standalone tools now release music during scene retirement. All four follow-up processes exited cleanly on the two backends. The retained performance samples come from the original serial batch.

The native contact sheets show the intended framing and HUD changes from PR #217, along with preserved background detail, shield response, ship coverage, and strategic marker readability. See the [camera comparisons](certification/battle-cameras.webp), [production route comparisons](certification/production-route.webp), [native counters](certification/native_samples.jsonl) and the [Mobile route](certification/mobile-warzone-route.csv) and [Compatibility route](certification/gl_compatibility-warzone-route.csv) traces. Full-resolution source frames remain available by rerunning the benchmark.

The 1680 × 720 supplemental fixture renders Titania versus Sentinel in Aureline on both renderers. The expanded foreground hull, status drawer, discard layout, beam aperture and shield-offline state are shown in the [ultrawide contact sheet](certification/ultrawide.webp).

## Final exported builds

The final Windows and Web packs each measured 133,985,344 bytes, a saving of 2,714,252 bytes with the BeamFX notice included. The Android debug APK measured 190,316,040 bytes, a saving of 2,382,067 bytes. The Windows executable reached ordinary startup. The external fixture drove 100 assertions, including real battle entry and expedition resume, against each final Windows and Web pack. Both renderers passed the packed lens check at the lifecycle checkpoint. The final Web build also booted its WASM application in Edge using a fresh browser profile over localhost. Independent Android tools verified the debug APK's v2 and v3 signatures and read its landscape manifest. [Web title screen](certification/web-startup.webp)

Android installation, sustained performance, thermal behavior, and fallback frame pacing are pending physical hardware. The Windows Mobile- and Compatibility-renderer results describe that workstation and its driver.

## Regression status

| Local suite | Passed | Fixtures with ObjectDB shutdown warnings |
|---|---:|---:|
| Headless | 264 / 264 | 120 |
| Mobile Vulkan rendered | 83 / 83 | 40 |
| Compatibility rendered | 106 / 106 | 70 |

All six shards passed the original assertion, timeout, completion and process-exit checks. Matrix verification confirmed exact, disjoint coverage. The runner's unit suite completed with 23 passes and one POSIX-specific case skipped on Windows. The archived results preserve warning lines and per-test timing. [Regression matrix](certification/regression_matrix.json)

The two largest headless warnings each listed ten retained objects at exit. Verbose reruns of `battle_hud_test` and `player_hand_test` identified MP3 and WAV stream/playback pairs. Those runs completed their assertions and exited normally. The production route and repeated Workbench fixtures supply the separate in-session evidence. Keep the remaining exit warnings visible and use additional verbose runs to attribute other fixtures individually.

## Stage 12 handoff

Attach an ordered read-only presentation result to the existing authoritative `CombatExecution.resolve` outputs. Let the board keep its payment, damage, trap, commitment and turn-settlement boundaries. Give the sequence distinct payment, gain, prevention, transfer and replacement events with source and target attribution. Preserve the existing staged shield overflow boundary. The presentation adapter should supply those values to the current camera owner, VFX contact playback, scoped audio, and contextual readouts. Keep projectile and beam count cosmetic and retain the independent checkpoints verified by the state and RNG parity tests.

Budget added effects through the existing Full and Compact profiles and separately expose choreography duration and Reduced Motion. Retain the current early exit from legacy spatial defense projection under the console profile. Next candidates are static lattice batching in a matched dense Warzone fixture, broader process-exit diagnostics for the remaining warning sites, and a physical Android thermal and frame-pacing run using the [baseline protocol](11_5a_baseline.md#physical-android-procedure). Dense fleet geometry, new asset imports, and repeated effect pools need isolated allocation or rendering evidence before further changes.
