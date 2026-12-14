# 11.5A · Profiling baseline

## Confirmed ownership and priorities

The supplied source audit matches merged main. The line counts below include comments and whitespace. They are inventory figures.

| Owner | Lines | Primary responsibility |
|---|---:|---|
| `scripts/expedition.gd` | 2,929 | Expedition scene, progression, navigation, persistence, battle entry and return |
| `scripts/board.gd` | 1,994 | Combat input and authoritative actions, result commitment and display dispatch |
| `scripts/presentation/star_system/star_map_3d.gd` | 1,828 | Map scene, gesture routing, camera, marker projection and strategic visuals |
| `scripts/board_3d.gd` | 1,321 | Presentation adapter, battle environment, cameras, visible combat phase and HUD layout |
| `scripts/battle_effects.gd` | 1,029 | Weapon and feedback playback, contact provenance, effect and audio retirement |
| `scripts/ui/battle_hud.gd` | 938 | Snapshot binding, panels, controls, readouts, animations and result display |
| `scripts/presentation/battle_cinematic_director.gd` | 736 | Cinematic camera ownership, holds, restoration and staged exit |
| `scripts/ships/ship_3d.gd` | 690 | Ship materials, fitting, silhouettes, anchors, propulsion and shield visuals |

| Priority | Concrete finding | Stage and evidence needed |
|---|---|---|
| P1 | The battle panorama performs a separate star distribution and two cloud-noise layers inside the existing pass. `battle_space_sky.gdshader:38`, `:90` | C. Isolate with the two-round Low Telephoto ablation on both backends. Compare native detail at all environment and quality profiles. |
| P1 | `Board._resolve_card` coordinates authoritative resolution, predicted weapon ownership, trap windows, delayed commitment and HUD refresh. `board.gd:952`, `:1415`, `combat_execution.gd:29` | B. Preserve the existing resolver, trap report, damage stages and checkpoint boundary. Introduce a clearer read-only presentation handoff only where it reduces duplicated state projection or ownership. |
| P1 | Presentation state is frequently assembled broadly. `Board._display_snapshot` re-reads both ships and recomputes card affordance and inspection data. `BattleHUD.refresh_panels` regenerates row data even though the drawer already reuses equal rows. `board.gd:1578`, `:1639`, `battle_hud.gd:568` | B. Measure settled refresh cost. Prefer narrowly scoped reuse across identical inputs and preserve mechanics, enemy trap privacy and checkpoints. |
| P1 | Recent runs have ObjectDB warnings at exit. A count alone cannot identify an accumulating runtime leak. `BattleEffects.cancel_preview`, `BattleCinematicDirector._begin`, `ExpeditionBattle` and Workbench rebuilds are separate ownership points. | D. Record object IDs and types using verbose Godot, then compare settled snapshots across iterations and scene exits. Preserve the mounted strategic world. |
| P2 | Drift projects both hulls against the rest camera and can test six trial poses per frame. `board_3d.gd:854–905` | B. Measure the active step. Reuse camera invariants and world hull corners within the current step. Retain all clipping and hold rules. |
| P2 | Presentation getters repeatedly create and load `ConfigFile` for several keys. `menu_preferences.gd:35`, `:71`, `:101` | B. Quantify a real getter used by effects. Cache only where there is a measured benefit and preserve successful-write invalidation and shared audio keys. |
| P2 | Map placement recomputes projected layout, potential collisions, and emphasis during idle frames. `star_map_3d.gd:511`, `:659` | B/C. Examine idle and traveling maps separately. Preserve pan, second-tap targeting, moving convoy placement and objective readability. |
| P2 | The animated console arc invalidates the static backing draw path. `command_console.gd:81–119` | C. Separate drawing only if same-size rendering and motion behavior match. |
| P2 | Broad export presets bundle resources whose entry points include development tools, tests and captures. The Windows and Android presets intend to exclude `docs/*`. `export_presets.cfg:3–75` | D. Inspect actual pack entries before changing filters or asset dependencies. Keep Workbench access and document unresolved BeamFX redistribution rights from the prior review. |

### Stage 12 insertion points

`CombatExecution.resolve` is the authoritative boundary for payment, damage, prevention, transfer and status outcomes. `Board._resolve_card` translates the resolved exchange and controls commitment, pending damage and card/turn settlement. The current before/after display projection loses some causal detail, including separate payment and gain to the same reserve. The future ordered stream belongs at the existing resolved-effect boundaries, with a copy passed through the board's presentation adapter. Use the existing effect catalog, camera owns-and-restores path, cancellation token and bounded world readouts. Cosmetic salvo multiplicity belongs to weapon playback and consumes no combat RNG.

## Reproduction

Import the project with Godot 4.7.2 before profiling. Run the existing Workbench, production route and Starfront capture tools through the serial runner. The runner uses the regression process contract, fresh preference storage per capture, renderer-specific arguments, and durable logs.

```text
godot --headless --path . --editor --import --quit
python tools/run_presentation_baseline.py --godot <godot-executable> --results test-results/stage11-5/native
python tools/run_presentation_baseline.py --godot <godot-executable> --results test-results/stage11-5/paced --case battle --normal-pacing
python tools/run_presentation_baseline.py --godot <godot-executable> --results test-results/stage11-5/verbose --renderer gl_compatibility --case lifecycle --verbose
```

- `battle` and `compact` profile the authored camera variants, stable shields, drift and glow. The Full probe alternates angular detail and resting fields in the same process. `lifecycle` rebuilds the production Workbench board six times and waits for playable input before each settled checkpoint. The 686 × 384 case is a desktop Compact simulation.
- `combat` follows the production weapon playback and workbench cue paths. It captures settled viewport counters at a paused shot phase and first-render intervals for each weapon profile. The trap cue measures presentation only. The production route and combat regressions exercise authoritative trap resolution.
- `starfront` uses seed 19 for the overview, inspection, turret construction UI, travel and encounter entry. `warzone` uses seed 4702 with battle seed 1077239821 and drives the production hangar, navigation, battle and return.
- `orbit`, `veil`, `belt` and `combat-compact` are supplemental renderer and quality comparisons for Stage C and certification.

The JSONL rows expose whole-application elapsed intervals, a coarse process monitor, viewport CPU/GPU timings, peak draws, primitives, tweens, scoped one-shots and tracked effect nodes where available. Stable scenes use 36 warm-up frames and 120 sampled frames. Live route effects use shorter windows and may change phase during sampling. The pinned Workbench CPU loops measure wall time per call without waiting for rendering. Cold-process first-frame and loading timestamps may include caches outside the application. Viewport timings do not capture all application GPU work. Stage E must compare identical fixtures, render scales and pacing.

## Measured desktop baseline

Windows, Intel Core i7-10700K, RTX 3080, Godot 4.7.2. The Mobile Vulkan adapter reports Vulkan 1.4.341 and Compatibility uses OpenGL 3.3. The Full duel runs at 1280 × 720, 2× 3D scale. The fixture requests VSync disabled and engine limit zero. Compatibility still settles at a ~16.67 ms cadence. Mobile has a wide gap between median and tail intervals. Compare viewport counters and whole-application intervals separately.

| Settled duel | Vulkan median / p95 / p99 | GL median / p95 / p99 | Vulkan viewport CPU / GPU | GL viewport CPU / GPU | Vulkan / GL peak draws |
|---|---:|---:|---:|---:|---:|
| Classic | 3.02 / 45.75 / 46.29 ms | 16.67 / 16.70 / 16.75 ms | 0.082 / 0.271 ms | 0.343 / 1.496 ms | 22 / 49 |
| Low Telephoto | 3.04 / 45.82 / 46.00 ms | 16.67 / 16.71 / 16.75 ms | 0.080 / 0.288 ms | 0.339 / 1.485 ms | 22 / 49 |
| Over the Shoulder | 2.60 / 45.85 / 46.30 ms | 16.67 / 16.70 / 16.75 ms | 0.081 / 0.292 ms | 0.348 / 1.519 ms | 22 / 49 |
| Close Pursuit | 3.05 / 45.93 / 46.06 ms | 16.67 / 16.68 / 16.71 ms | 0.081 / 0.278 ms | 0.338 / 1.458 ms | 22 / 49 |
| Confrontation with drift | 2.99 / 45.70 / 45.95 ms | 16.67 / 16.69 / 16.82 ms | 0.084 / 0.291 ms | 0.333 / 1.458 ms | 22 / 49 |
| Confrontation with glow | 3.00 / 45.84 / 46.01 ms | 16.67 / 16.68 / 16.71 ms | 0.094 / 0.323 ms | 0.395 / 1.481 ms | 22 / 49 |
| Compact Confrontation, same window | 3.23 / 46.24 / 46.38 ms | 16.67 / 16.68 / 16.79 ms | 0.077 / 0.154 ms | 0.322 / 1.464 ms | 20 / 43 |

The Full duel peaks at 32,620 visible primitives. Compact Confrontation peaks at 19,888. On Vulkan, the two same-process Low Telephoto rounds both measured **0.160 → 0.279 → 0.288 ms** viewport GPU as angular detail, then resting fields, were enabled. The fields added two draws and 2,176 primitives. GL did not reproduce a consistent panorama cost of the same magnitude. The Vulkan result supports shader work before removing shield geometry.

| Explicit CPU probe | Vulkan µs per call | GL µs per call |
|---|---:|---:|
| Build display snapshot | 187.66 | 186.77 |
| Refresh unchanged display | 1,527.60 | 1,507.97 |
| Active drift step | 25.35 | 25.40 |
| Read Battle VFX preference | 180.14 | 176.76 |

The unchanged HUD refresh is the largest measured CPU call in this group. The preference read cost also warrants intervention because combat presentation checks it repeatedly. Drift is comparatively small in the measured camera pose. Retain its safety search unless a later trace shows a materially heavier branch or a straightforward exact reuse.

The production Warzone route reaches 274 Mobile or 510 Compatibility draws and 151,716 visible primitives at overview. Both runs log real trap reactions in both combat directions, the same sampled card choices, and return with three victories, 32 Hull and 24 Salvage. On Mobile, the hangar → map transition took 15.70 s, the wait after encounter entry to playable battle took 6.27 s, and reward continuation to map took 8.30 s. These include authored transitions. On the Starfront fixture, the Mobile overview peaks at 90 draws, construction inspection at 31, and travel at 98. The map and combat counters use different viewports.

## Lifecycle baseline

| Backend | Initial Workbench and duel texture allocation | Settled rebuild nodes / objects / resources | After Workbench removal |
|---|---:|---:|---:|
| Mobile Vulkan | 261.68 MiB | 2,050 / 9,378 / 1,299 | 20 nodes, 0 orphans, 204.82 MiB textures |
| GL Compatibility | 278.86 MiB | 2,050 / 9,372 / 1,299 | 20 nodes, 0 orphans, 219.06 MiB textures |

Both backends returned to the same settled object and resource counts in the first and sixth rebuild. Initial and warmed measurements include the Workbench. Warm synchronous construction was approximately 125–133 ms in the recorded first and sixth rebuilds. The app retained substantial resources at scene retirement. These counters do not distinguish persistent engine caches from all long-lived gameplay resources.

The verbose Compatibility lifecycle run traced its two shutdown warnings to one `AudioStreamMP3` and one `AudioStreamPlaybackMP3`, each with one remaining reference. This narrows the next investigation to MP3 lifetime and stop/quit ordering. The six-run series did not show continuing node growth. Stage D still needs long-session battle/map and cancellation tests. A verbose Vulkan attempt also surfaced a failing third-party ReShade layer on this workstation. The normal Vulkan captures and the separate verbose GL diagnostic completed successfully.

[Raw baseline data and native route logs](baseline/) include the frame, viewport and memory counters, along with completion status for the twelve profiling runs. Native images are reproducible through the same fixture commands.

Nine focused headless suites completed successfully for combat trace and card effect parity, shield shatter, battle cinematics, battlefield console, Stage 09D interface, Warzone simulation, preferences and expedition resume. The checkpoint changes only tooling and evidence.

## Initial export inventory

The preceding PR head passed [Godot regression run #820](https://github.com/RPGMaster2000/arcospace/actions/runs/49223395000) and [Windows playtest export #149](https://github.com/RPGMaster2000/arcospace/actions/runs/49223395008). Merged main produced successful [Android debug #90](https://github.com/RPGMaster2000/arcospace/actions/runs/49226768616) and [Web #364](https://github.com/RPGMaster2000/arcospace/actions/runs/49226768642) builds.

| Published artifact | Bytes as reported by Actions | Baseline context |
|---|---:|---|
| Windows playtest | 128,959,934 | PR integration export, with executable and PCK |
| Android debug | 149,051,696 | Merged main, APK artifact archive |
| Web playtest | 70,570,319 | Merged main |
| Web development | 100,293,483 | Merged main |

These are workflow artifact sizes. Stage D should compare same-preset local payloads and packed paths because each artifact has different constituents and compression. Android and Windows use broad resource selection with an intended docs exclusion, while the Web preset leaves its exclusion list empty. The Windows workflow loads startup tests from the playtest pack. Removing those scripts or dynamically loaded Workbench assets would therefore require an explicit build-profile distinction and exported route verification.

## Linux software-rendered CI context

The passing PR matrix recorded 93.56 s for the Mobile Vulkan cinematic fixture and 67.47 s for the Mobile battle layout fixture. Compatibility recorded 93.87 s and 90.12 s respectively. The Compatibility allocation fixture completed in 133.77 s with the existing screenshot-only battlefield updates. These are elapsed test-process times. The cited 223.4 s cinematic run and previous layout timeout capture variability on other CI attempts. Use assertions, completion, diagnostics and process exits together when comparing reliability. [Mobile job](https://github.com/RPGMaster2000/arcospace/actions/runs/49223395000/job/151429993070) · [Compatibility cinematic](https://github.com/RPGMaster2000/arcospace/actions/runs/49223395000/job/151429993052) · [Compatibility allocation and layout](https://github.com/RPGMaster2000/arcospace/actions/runs/49223395000/job/151429993061)

## Physical Android procedure

Install the debug APK on a physical Android device and record the hardware, Android build, renderer, display refresh rate, render scale, device temperature and profile. Use the same Endeavour/Marauder workbench scenario at seed 4702, then the seeded Warzone route. Capture the target platform's frame timeline with Android Studio System Trace or Perfetto for the initial launch, a settled combat window and a sustained session of repeated encounters. Repeat with the same renderer, brightness, cooling conditions and display mode for the revised build. Check pacing after the device warms up, including a lower frame-rate mode if the hardware offers one. Retain the trace and application plus device logs. No Android device was attached for this baseline.
