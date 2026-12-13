# Stage 01 developer workbench

Use **Combat Bench → Interface** to compare Stage 09 and Stage 09B, tune stabilized leader lines and aerospace cards, and audition the Confrontation camera, aspect ratios and Cinematic Drift. [Interface workbench and native evidence](presentation/visual_interface_convergence.md)

The same Interface tab auditions Full and Compact with scene-local glow overrides. [Stage 10 production route, commands and measurements](presentation/presentation_cohesion.md)

Open **Settings → Developer Testing → Presentation Lab**. The editor and the
`arcospace_dev` export feature enable the existing developer gate. In other
builds, use **Settings → Developer Access** to unlock the existing tools.
**Lock Developer Settings** hides them again. Loading the lab or combat console
directly also checks the gate.

## Combat and scenario controls

- **Combat Bench** starts the production combat board in a private viewport.
  Use **Scenario** to select a ship, enemy, battlefield, and seed. **Endeavour
  benchmark** selects Endeavour against Rustjack in Deep Space with seed 4702.
  **Restart / replay entry** recreates the configuration, including both hands
  and their random streams.
- **Stats & outcomes** reads either ship and applies edited Hull, Shields, or
  reserves. Victory and defeat zero the corresponding Hull and run the real
  outcome check. Systems Failure goes through the normal production threshold
  check. EMP uses the board's normal activation and result path.
- **Cards** searches registered identities by name or resource path. Install a
  card in a free-to-replace slot, then play or discard through normal combat
  validation. Slots are numbered 1–6. Target 0 means no target. Turn on manual
  enemy control before advancing to an enemy turn to issue its actions yourself.
  Armed traps remain in their slots.
- **Store checkpoint** snapshots a settled player turn and its scenario in
  memory. **Restore checkpoint** can reload it after edits, defeat, or a
  different scenario. Closing the bench discards this checkpoint.
- Collapse the inspector with **Console** to see the battlefield. **Capture
  battle** writes the viewport alone to a timestamped `user://developer-bench-…webp`.
  **Skip** advances the active production camera, HUD boot, or results sequence
  with its original skip handler.

Use **Launch Test** in Developer Testing for a seeded unsaved expedition and
system-stage jump. The existing progression overrides support starting Skill
Points, card upgrades, and Salvage. **Replay hangar departure** under Environment
& Seed uses the title screen's production departure and arrival presentation.
Real encounters in the unsaved expedition also exercise combat departure and
strategic return. Map Settings can commit a five-second strategic span, release
a due Starfront reserve subject to active caps, grant progression currency,
restart the seed, or replay the strategic FTL camera in place. Visible strategic
activity adds developer speed, pause, and single-slice step controls. These
control playback of the same committed span. Ordinary strategic time remains
tied to normal actions.

## Presentation modules

| Component | Owned inputs and lifecycle |
|---|---|
| `presentation_stage.gd` | Owns an independent battlefield, replaceable ship profiles, camera, environment, lights, and local effect registrations. Mount it under an isolated viewport for a new tool. |
| `BattleEffects` and `combat_feedback_profile.gd` | Ship targets, cue artwork, colors, duration, scale envelope, audio, and hardpoint names. Command scripts feed only resolved visual inputs. |
| `ship_3d.gd` | Ship material state, engine boost, Shields, and destruction. The destruction method accepts a caller-owned Tween and an optional audio flag. |
| `developer_combat_console.gd` | Adapter for full-fidelity combat and the existing checkpoint codec. It owns its sandbox board and never mounts expedition persistence. |
| `combat_presentation_lab.gd` | Developer-facing controls for the stage, including orbit views, Hull and Shield look, light and surface settings, effect replay, and one-voice catalog audition. |

Register a new preview with `stage.register(id, playback)`. The callback
receives a local dictionary with target side, magnitude, duration override, and
whether audio should play. Stage-level options also set playback rate and the
reduced-motion override. Use the same effect callback in a future scene with an
explicit target transform and an owning Node or Tween. Call `prepare_playback()`
before replacing a preview, and `cancel()` on teardown. Destruction rebuilds the
isolated assembly after it changes the model. The stage restores camera and
lighting when replacing that assembly. The authoring controls modify
instance-owned resources.

The existing weapon façade still derives direction from the two mounted ship
hardpoints. The production board still owns its full cinematic choreography,
masking, combat timing, result commitment, and strategic handoff. The workbench
uses those paths for full sequences and shares the lightweight isolated effects
for iteration. Extracting a production cinematic for use in a new gameplay mode
will require a small scene adapter for that mode's camera and HUD.

## Benchmark capture

Run on a desktop with a rendering driver and the repository's pinned Godot
4.7.2. Supply a writable capture prefix. The script captures the isolated
playground, the full production battle HUD, the open console, and one weapon
cue. It reports frame pacing over a short idle sample and battle viewport
draw calls. It bypasses the opening animation for repeatable capture. Interactive
replays honor the normal gameplay preferences.

```sh
godot --path . --rendering-method gl_compatibility \
  --script res://tools/capture_developer_workbench.gd -- /tmp/arcospace-stage01-gl
godot --path . --rendering-method mobile --rendering-driver vulkan \
  --script res://tools/capture_developer_workbench.gd -- /tmp/arcospace-stage01-mobile
```

## External asset library

The connected Drive account listed six categories in the library, including the
ship, VFX, audio, and environment collections. Stage 01 uses repository
assets. Future imports should keep archives outside the Godot project and log
the original URL, author, license, required attribution, checksum, and imported
files. Check the archive's published or recorded hash, unpack it into a staging
folder, review each asset's license, and import only the approved runtime files.
[ARCOspace asset library](https://drive.google.com/drive/folders/1c-jf7Xsl9WuDruwr-fho8pnbPzYpdFN6)

## Stage 02 handoff

The Lighting tab shares profiles and resources with production combat. It can
switch between the original setup, Deep Space and Cold Orbit, audition hidden
HDRIs and adjust the key, fill and environment. Preserve the same fixture for
hull and engine comparisons. [Stage 02 lighting guide](cinematic_lighting.md)

The Surfaces tab auditions production material presets and backdrops. Use the
Stage tab for close, low, rear-quarter, telephoto, or confrontation views of the
same ships. The fidelity capture applies five looks at matched transforms.
[Stage 03 material and fidelity guide](material_fidelity.md)

Checkpoints are process-local and the reserve action operates on existing
Starfront reinforcement slots. Cross-mode fleet authoring and individually
addressable cinematic stage presets remain future work.

## Native baseline

The same seed-4702 scenario was rendered at 1280 × 720 on Linux using software
GL and Vulkan. Compatibility and Mobile also ran the workbench regression at
686 × 384. The capture hides the console for the benchmark and weapon frames.

| Renderer | Playground | Combat benchmark | Console | Beam |
|---|---|---|---|---|
| GL Compatibility | [Stage](developer_workbench/gl-playground.webp) | [Battle](developer_workbench/gl-benchmark.webp) | [Controls](developer_workbench/gl-console.webp) | [Weapon cue](developer_workbench/gl-beam.webp) |
| Mobile Vulkan | [Stage](developer_workbench/mobile-playground.webp) | [Battle](developer_workbench/mobile-benchmark.webp) | [Controls](developer_workbench/mobile-console.webp) | [Weapon cue](developer_workbench/mobile-beam.webp) |

| Software renderer | Median frame | p95 frame | Battle viewport draw calls |
|---|---:|---:|---:|
| GL Compatibility | 114.50 ms | 146.95 ms | 65 |
| Mobile Vulkan | 134.95 ms | 163.96 ms | 20 |

Frame times are a 24-frame Cloud software-rendering sample, including the
viewport and UI. Both captures had the independent lab viewport disabled while
the bench was active. Physical Android performance remains unmeasured.

## Stage 06 propulsion and shields

The **Engines** and **Shields** tabs share the production effects. The
[Stage 06 guide](spacecraft_propulsion.md) covers nozzle mounts, effect lifecycle,
workbench controls and the matched native comparisons.
