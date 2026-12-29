# Running regression tests

## Required test review for every behavior change

Treat test impact analysis as part of implementation, **before the first push/CI run**.
For each gameplay, animation, UI, save, or system change:

1. Search `tests/` and rendered test scripts for affected assertions, fixtures,
   timing assumptions, deterministic hashes, and hard-coded counts.
2. Define the new behavioral contract and which existing guarantees remain.
3. Update affected tests **in the same change as the implementation**. Add focused
   positive and negative coverage for the new behavior; preserve unaffected checks.
4. Prefer observable event/state boundaries to brittle fixed step counts or sleeps.
   For intended timing changes, explicitly test the new sequence and durations.
5. Before opening/updating a PR, review the implementation diff and test diff together;
   identify any tests not run locally and use CI to validate them.
6. Do not weaken/delete a failing assertion just to make CI green. Establish whether
   it checks an obsolete expectation or exposes a real regression, and document why
   any assertion is revised.
7. Merge only after required checks pass. If a failing test is unrelated, investigate
   it separately rather than silently changing its expectations.

This is a default development requirement, including narrow one-line changes.
A docs-only change does not require new behavioral tests.


The headless runner is shared by local development and GitHub Actions. It requires
Python 3.9+ (standard library only) and the project's pinned Godot 4.7.2 executable.
From the repository root:

```sh
python3 tools/run_regressions.py --godot /path/to/godot --workers 3
python3 -m unittest discover -s tools -p 'test_*.py' -v
```

On Windows, use `python` and a path to the console Godot executable. Quote paths
containing spaces. `--project` can point to another checkout; `--results` selects
the output directory (default: `test-results` relative to the working directory).
Use a separate results directory for concurrent runs.

Use `--workers 1` for sequential execution (the local default). Each headless CI
shard runs two independent Godot processes concurrently, retaining separate logs, user-data
paths, test timeouts and all assertions. The import remains serialized. Completed
results are saved as tests finish, and the final summary follows discovery order.
Newer commits cancel older runs of the same pull request or branch to save CI time.

The runner imports the project first (180-second timeout), then runs each
`tests/*_test.gd` in its own headless process with Dummy audio and a 120-second
timeout. Override these bounds with `--import-timeout` and `--timeout`.
`--skip-import` is only for an already imported checkout. Progression milestones
run first, once. Balance simulations are not part of this regression selection.
`enemy_models_visual_test.gd` is excluded because it waits for a rendered frame;
the workflow runs it separately with the existing rendered UI checks.

Nonzero exits, timeouts, launch errors, engine/script errors and reported assertion
failures make the command fail. A failed import stops execution; a failed test
does not prevent collecting the remaining test results. Shutdown leak warnings
are retained in logs and listed separately, not suppressed or treated as proof
of a first-party memory leak. Audio playback quality is not verified by Dummy audio.

Ordinary regression fixtures use immediate battle entry via
`ARCOSPACE_BATTLE_HUD_BOOT=0`. The battle interface motion suite explicitly enables
entry animation and checks the boot timeline, camera handoff, skip, inputs, exact
hand and RNG restoration, and draw geometry. It runs in headless, GL Compatibility,
and Mobile Vulkan. Replacement visuals and feedback remain enabled by their
ordinary presentation settings in the other fixtures.


Each process has a combined stdout/stderr `.log` and a separate `.engine.log`.
`summary.json` is replaced after each result and records the currently running
process, elapsed times, exit codes, errors and shutdown warning lines. If a job is
cancelled, completed results remain available and `complete` stays false. A true
`complete` means every selected test ran, not that every test passed. CI uploads
partial logs even when the job fails. These generated files are not source files.

Godot 4.7.2's shader importer emitted a `ShaderFile` UI-thread error during clean
CI import. The project disables parallel resource import via the editor-only
[`editor/import/use_multiple_threads` setting](https://docs.godotengine.org/en/stable/classes/class_projectsettings.html#class-projectsettings-property-editor-import-use-multiple-threads).
This leaves runtime threading unchanged and keeps import errors fatal instead of
adding an error-message exception. Reassess this workaround when upgrading Godot.

The workflow runs on pull requests as well as its existing push/manual triggers.
Rendered tests default to 120 seconds. See `TIMEOUTS` in each runner for the
existing longer budgets. The rendered Starfront presentation fixture has a 240s
process budget because both pre-optimization main and its zoom candidate hit
120s after 54–62s of initial setup and three screenshot sizes on hosted Mobile
Vulkan (runs 51949071036 and 51976913554). Stage timestamps distinguish setup,
actual travel, combat, FTL, defeat and PoI from engine shutdown. All gameplay
assertions, 20s internal readiness checks, completion marker, exit-code and
aggregate coverage requirements are unchanged. The longer process budget is
not a claim that a real gameplay failure has been fixed; inspect any failing
stage. The angle-entrance fixture has a similarly recurring first frontal
assessment failure on llvmpipe (pre-balance run 51927874179, candidate run
51996865363). Run 52002962552 independently confirmed actual contact in 2.167s
and assessment readiness in 29.877s, then reached the 240s process cap after
seven of eight fixtures without assertion failure. On Mobile the original
script runs animated front/flanks/fallback and trajectory checks;
`starfront_angle_rear_mobile` isolates the actual rear maneuver, and
`starfront_angle_controls_mobile` runs mid-animation skip, reduced-motion and
immediate skip cases. The additional split follows two 240s timeouts in
run 52547682994; the second reported only 5.471s of rear timeline within the
20s wall-clock sample, before the final 5.85s reveal marker. The rear observation
allows 45s only on Mobile llvmpipe, keeping every stage and visibility assertion.
All three retain the 240s process cap; each first cold llvmpipe case retains
the 20s actual contact bound and 45s assessment window. All other deadlines,
completion/exit checks and aggregate matrix requirements remain. GL/headless keep the combined fixture
(with headless-only hull tests). The Mobile cost weights are conservative
estimates until measured. Exported-startup validation remains a separate job.

## Performance runner and CI shards

| Suite | Hosts | Concurrent test processes per host |
| --- | ---: | ---: |
| Headless | 2 | 2 |
| GL Compatibility | 3 | 1 |
| Mobile Vulkan | 4 | 1 |

Every shard runs the editor import and checks diagnostics. A successful first
headless shard on a main push can populate the optional texture cache. Jobs
restore only matching JPG, WebP and PNG import products and checksums. The key
covers Godot, project settings, texture sources, their import settings and model
inputs. Bump both restore keys when changing Godot. Exported startup always
imports from a clean checkout.

Linux rendered runs share only Godot's compiled
`shader_cache` between sequential processes in that invocation. Saves, settings
and logs stay in separate profiles. The first test starts cold. A pre-existing
local shader directory is left alone. A cache miss requires no setup changes.

The cost table uses per-suite medians of passing process times from Actions
runs #1197, #1200, #1203 and #1204. New tests use the suite median until measured.
To refresh, extract recent shard artifacts into separate directories under a
common folder outside the project. Run
`python3 tools/update_regression_costs.py /path/to/extracted-runs` and review the
diff. The tool ignores partial and focused shards, imports and failed samples.
Unmeasured active tests retain their previous estimates. Costs affect scheduling
only. Source discovery and the rendered lists define coverage.

Use `--script <test_stem>` (repeatable) for focused validation. On Mobile,
`--script command_camera_test` selects four required processes. Each comparison
keeps its control, directed exchange and deterministic state checks together.
Headless and Compatibility run the combined fixture. The Mobile camera weights
apportion the previous combined median using local phase timings until fresh
hosted artifacts are available.

Both runners accept
`--shard-index 1 --shard-count N`. Use the host count above for N and run every
index for a complete suite. Pass the same `--shard-count N` to the validator. Focused
runs cannot satisfy the full CI aggregate validator. `tools/check_regression_matrix.py`
requires complete, disjoint selections matching source discovery, successful runs
and completion messages for every script. Existing aggregate check names remain.
Exported-pack lens checks run once per renderer; source/export startup remains an
independent required job. CI retains per-shard logs and screenshot artifacts.

Every suite records `summary.json` atomically and writes `timing.md`, published to
Actions summaries. Times distinguish import, test-process sum, wall time, first
output, completion and post-completion overhead. The first output includes launch
and early initialization; it is not a precise engine-startup measurement. HUD
layout metrics are aggregate nested timings, not additional disjoint CPU costs.
Missing completion messages, diagnostics, crashes, timeouts and inherited open
stdout fail the run. POSIX timeout cleanup kills the whole process group. Windows
uses taskkill `/T`; an already-exited parent whose descendant retains stdout remains
a cleanup limitation, but lingering stdout is always a failed run. Windows cleanup
has not been exercised in this Linux environment.

`docs/.gdignore` excludes documentation screenshots from resource import. Source
FileAccess reports/JSON baselines remain on disk; export/startup tests verify packed
runtime resources. Documentation images remain committed and readable in GitHub.

Title handoff checks separate acceptance of the actual New Expedition control
(ordinary 25s interaction bound) from the cold covered destination build
(60s on rendered checks, still 25s headless). Mobile run 52025836824 failed its
first cold guided launch at the former combined 25s deadline. The new stage
logs distinguish the two boundaries without skipping a launch, relaxing any
subsequent tutorial wait, or changing the whole-process cap. The cinematic
launch test additionally exercises a sub-frame fade: scene ownership must be
observable while still paused even when a render frame exceeds fade duration.
