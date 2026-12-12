# Stage 06 spacecraft propulsion and reactive shields

The implementation starts from [merged main at c7f5e24](https://github.com/RPGMaster2000/arcospace/commit/c7f5e24). The benchmark uses Endeavour versus Rustjack, Tarantula Reach, seed 4702. It builds on the [workbench](developer_workbench.md), [lighting](cinematic_lighting.md), [material families](material_fidelity.md), [environment binding](cinematic_environments.md) and [shot library](camera_direction.md).

## Integrating another ship or gameplay mode

Call `ship.set_propulsion(mode, normalized_thrust, audio_level)` at presentation beats owned by the host. Pass `-1.0` for the representative thrust of a mode or supply a continuous value from 0 to 1. A host that already eases thrust can use the fourth argument, `immediate`. `engine_boost` remains compatible with existing callers. The hangar feeds its launch tween into the same controller. Strategic travel feeds acceleration, cruise and arrival through its existing feedback node. Battle introduction and victory departure use the existing director and scene timings, including the independent half-speed victory playback. Critical Hull condition can disrupt the idle glow through the existing damage input.

The propulsion controller mounts under `Body` and follows cinematics, scale and recoil. It discovers named `Engine*` and `AuxEngine*` meshes and skips `EngineAssembly*` housing geometry. The auto placement takes the aft face of the mesh's local bounds. Use a `Marker3D` with `propulsion_nozzle.gd` for an angled, recessed or split aperture. Local −Z points along the exhaust. An assigned `engine_mesh` supplies aperture emission and suppresses automatic placement for that mesh. The marker exposes radius, length, tint, relative intensity and independent activation. Endeavour's two slanted nacelle apertures use explicit markers. Ganymede uses five nozzles, Rustjack two, and Sentinel Dreadnought three. Surface binding can rebind instance-owned emissive materials without rebuilding the nozzle geometry.

Aperture detail, directed plume, glow and axial modulation use one shared procedural mesh and one transparent draw per active nozzle. Desktop idle shows a small aperture and plume. Compact idle uses the authored emissive engine material, with a plume revealed as thrust rises. The mesh casts no shadow and uses no texture or particle emitter. The authored hull list stays independent of that draw and remains the source for camera bounds, hull lights, shield fit and fragments. Small vertical corrections and pitch use hull size to vary response. Reduced motion settles the pose and shortens and simplifies moving exhaust.

An engine loop owns one dedicated SFX player and smooths both gain and pitch. The single strategic loop lives on the map feedback host. Hangar launch and FTL drive the ship-local voice. Battle idle uses quiet visual output with the loop silent. Existing startup, arrival and departure cues remain in the one-shot catalog. Muting, host cancellation, ship destruction and scene teardown release their corresponding voice.

## Shield contact and lifecycle

The Shield node remains a fitted ellipsoid. `shield_strength` supplies presentation strength and the HUD continues to read the combat state. A steady active shield renders no 3D shell. Beam endpoints use the nearest segment intersection with the defender's ellipsoid. For shield-intercepted projectiles, the effect uses its launch position and the same intersection. A piercing cue can reach the hull. The damage presentation carries the weapon contact in shield-local coordinates into its resolved feedback. Effect paths without a precise hit use a deterministic ray from the other ship, with a surface-projected fallback for degenerate rays.

The localized effect draws a curved, depth-tested patch with a white core, expanding field and radial spokes. Magnitude comes from the resolved Shield delta. Two reusable slots per ship let consecutive hits overlap. The age callbacks are guarded by per-slot revisions. The original intact collapse and fragment playback still runs on the resolved damage timeline, including the overflow commit at the burst. Restoration uses a short sweep from the existing shell shader and settles back to hidden. Strength refresh and shield activity have separate lifecycles. Disabling Shields, EMP, destruction and preview cancellation retire active effects.

Use **Presentation Lab → Stage & Audio → Engines** to audition all ten modes or edit thrust, color, dimensions, aperture, pulse, gain, pitch and nozzle offsets or activation on the selected ship. Use **Shields** to audition normal, heavy and consecutive impacts, collapse and restoration. Impact azimuth, elevation, color, gain and duration apply to the audition. The persistent shell checkbox gives a direct visual comparison. Camera shots remain available from the Camera tab, and the lab's Reduced motion and Audio preview controls apply to replay.

## Native captures

| Fixture | Native frames |
|---|---|
| Matched full HUD | [Original idle shield and engine look](spacecraft_propulsion/gl-classic-legacy-shell.webp) · [Reactive hulls](spacecraft_propulsion/gl-classic-reactive-idle.webp) · [Combat effects together](spacecraft_propulsion/gl-classic-combined.webp) |
| Over the shoulder | [Previous engine look](spacecraft_propulsion/gl-shoulder-reactive-legacy-engine-clean.webp) · [Revised idle](spacecraft_propulsion/gl-shoulder-reactive-idle-clean.webp) · [High thrust](spacecraft_propulsion/gl-shoulder-boost-clean.webp) |
| Acceleration and settling | [Idle](spacecraft_propulsion/gl-rear-idle.webp) · [Spool](spacecraft_propulsion/gl-rear-spool.webp) · [High thrust](spacecraft_propulsion/gl-rear-thrust.webp) · [Settling](spacecraft_propulsion/gl-rear-settle.webp) |
| FTL workbench | [Charge](spacecraft_propulsion/gl-rear-ftl-charge.webp) · [Departure thrust](spacecraft_propulsion/gl-rear-ftl-departure.webp) |
| Production FTL departure | [Charge](spacecraft_propulsion/gl-departure-engine_charge.webp) · [Boost](spacecraft_propulsion/gl-departure-engine_boost.webp) · [Exit](spacecraft_propulsion/gl-departure-fade_to_white.webp) |
| Rustjack normal impact | [Contact](spacecraft_propulsion/gl-normal-contact.webp) · [Expansion](spacecraft_propulsion/gl-normal-expansion.webp) · [Fade](spacecraft_propulsion/gl-normal-fade.webp) |
| Rustjack heavy impact | [Contact](spacecraft_propulsion/gl-heavy-contact.webp) · [Expansion](spacecraft_propulsion/gl-heavy-expansion.webp) · [Fade](spacecraft_propulsion/gl-heavy-fade.webp) |
| Shield lifecycle | [Fracture](spacecraft_propulsion/gl-collapse-fracture.webp) · [Fragments](spacecraft_propulsion/gl-collapse-fragments.webp) · [Restoration](spacecraft_propulsion/gl-restoration-sweep.webp) · [Settled](spacecraft_propulsion/gl-restoration-settled.webp) |
| Aureline Orbit | [Ganymede](spacecraft_propulsion/gl-orbit-player.webp) · [Sentinel Dreadnought](spacecraft_propulsion/gl-orbit-enemy.webp) · [Planetary confrontation](spacecraft_propulsion/gl-orbit-confrontation.webp) |
| Workbench | [Engine controls](spacecraft_propulsion/gl-workbench-engines.webp) · [Shield controls](spacecraft_propulsion/gl-workbench-shields.webp) |

The comparison restores the Stage 05 persistent shell and emission-only idle within the same process, then switches the shell and exhaust independently. The [Stage 05 archive](camera_direction.md#native-comparisons) also carries the original native builds' camera comparisons.

```sh
godot --path . --rendering-method gl_compatibility \
  --audio-driver Dummy --script res://tools/capture_spacecraft_propulsion.gd -- /tmp/arco-gl --captures
godot --path . --rendering-method mobile --rendering-driver vulkan \
  --audio-driver Dummy --script res://tools/capture_spacecraft_propulsion.gd -- /tmp/arco-mobile --captures --compact
```

The probe renders the same 1280 × 720 window and 1280 × 395 logical battle viewport throughout each A/B. It samples 30 consecutive presented frames after five warm-up frames per condition, repeats the three idle conditions in reverse order, and reports viewport CPU/GPU measurements, visible draws, effect nodes, material counts, global texture memory and voices. Active effects are frozen at a repeatable age for timing. The performance diagnostics toggle the existing rim overlay, mesh material passes and hull accent spotlights one at a time.

## Performance results

Godot 4.7.2, Windows, NVIDIA GeForce RTX 3080. Compatibility uses desktop 2× and the full exhaust. Mobile Vulkan uses 1.5×, the same compact panoramas selected on Android, and the compact effect policy. Each cell shows median / p95 frame time in milliseconds and visible draws from the first pass. The CSV includes the repeated passes, viewport timings and effect counters. [Raw measurements](spacecraft_propulsion/benchmark.csv)

| Fixture | Compatibility Classic | Compatibility Shoulder | Compact Vulkan Classic | Compact Vulkan Shoulder |
|---|---:|---:|---:|---:|
| Old visible bubbles, emission only | 16.67 / 16.82 · 65 | 16.67 / 16.68 · 65 | 16.66 / 16.69 · 20 | 16.67 / 16.79 · 20 |
| Reactive idle, emission only | 16.67 / 16.68 · 63 | 16.66 / 16.68 · 63 | 16.66 / 16.70 · 18 | 16.67 / 16.68 · 18 |
| Reactive idle, revised propulsion | 16.67 / 16.68 · 67 | 16.67 / 33.32 · 67 | 16.67 / 16.71 · 18 | 16.67 / 16.68 · 18 |
| High thrust | 16.67 / 16.68 · 67 | 16.67 / 16.67 · 67 | 16.67 / 19.40 · 20 | 16.66 / 16.68 · 20 |
| Shield impact | 16.67 / 16.68 · 68 | 16.67 / 16.67 · 68 | 16.67 / 16.70 · 19 | 16.67 / 16.68 · 19 |
| Thrust, shield impact and beam | 16.67 / 33.41 · 71 | 16.67 / 16.68 · 71 | 16.67 / 16.80 · 24 | 16.66 / 16.68 · 24 |

Presented medians tracked the Windows display cadence. Compatibility shoulder idle repeated at 16.68 ms p95, and a later reference repeat reached 33.40 ms p95 with the same draw count. Other rendered tests ran on the workstation during collection, so the p95 outliers and small GPU differences are descriptive. Stage 05's software-renderer results used a different machine and driver.

On compact Vulkan, hiding the two idle shells recovers two draws on both cameras. The benchmark saw a viewport GPU median of 0.12 ms with both shells on and 0.10 ms with them hidden on the shoulder camera. Active high thrust spends two draws, one impact spends one, and the simultaneous fixture adds six draws against revised idle. Capture uses the Dummy audio driver with zero engine voices at idle and one during high thrust. The fixture starts with six ship-effect geometry nodes and six effect materials, and adds one pooled patch and material after the first hit. The exhaust and shields create no runtime textures. Global texture counters remain 252.87 MiB for all isolated Vulkan passes and rise to 253.00 MiB when the beam is also active.

The desktop quality setting spends four nozzle draws at idle, for a net increase of two Compatibility draws over the old bubbles. In the Compatibility diagnostics, disabling the rim overlays reduced 67 draws to 51, disabling ship material passes reduced 67 to 39, and disabling hull accent spotlights left 67 draws. The Vulkan diagnostic count remained 18 for each toggle. The lighting and surface features remain in production. Sustained 60 FPS on a OnePlus 9 Pro-class device remains a hardware acceptance check.

## Verification

The full Godot matrix ran 253 headless cases, 99 native Compatibility cases and 73 native Mobile Vulkan cases. All cases passed across the full runs and targeted reruns. The three Mobile Vulkan input and transition failures passed on an isolated rerun. The Stage 06 propulsion and shield regression passed 80 checks, and the unchanged half-speed departure regression passed 195 checks. The final focused run covered shield fit and shatter, beam endpoints, the workbench, both render policies, and strategic audio.

The Android debug APK built and passed signature verification. Windows release export and packaged startup passed. The Web release preset produced the WASM and PCK. The automated runs used Dummy audio. Device frame pacing and the listening mix remain physical playtest items.

## Asset provenance

The new exhaust, reactive shield and loop are original ARCOspace assets under the [repository MIT license](../LICENSE.txt). The Drive catalog was reviewed for Kenney Particle Pack, Light Masks, Sci-Fi Sounds, Digital Audio and Impact Sounds, the qvantor spacecraft and machine hums, the additional sci-fi SFX archive, and Quaternius Ultimate Spaceships. Stage 06 uses procedural exhaust and original synthesized audio. It imports no archive files or placeholder music. The existing ship models retain their [Quaternius provenance](../third_party/quaternius_endeavour/README.md).

| Runtime file | Source and author | SHA-256 |
|---|---|---|
| `assets/sound/sfx/engine_loop.wav` | ARCOspace, [offline synthesis source](../tools/generate_engine_loop.py). Two-second periodic mono PCM. | `e471c0166f62163de5f60002f39008463fe7f83cb0057bf424330c7fb66d211f` |
| `assets/sound/sfx/ship_departure_01.wav` | Existing ARCOspace cue, [SFX synthesis source](../tools/generate_sfx.py). | `fbc81b3945cdd33c536731cd6069c6c50a0c88078b873b1efb81ef08ad399f91` |
| `assets/sound/sfx/ui_confirm_01.wav` | Existing ARCOspace arrival cue, [SFX synthesis source](../tools/generate_sfx.py). | `4d3354b9fef36ed893171ebc39fe5d75517c09df86173df64bbcced0e7b34359` |

Visual references were Star Trek's placement of propulsion around spacecraft geometry, EVERSPACE 2's distinct boost states and Homeworld's contrast between fighter and capital-ship scale. [Star Trek design notes](https://www.startrek.com/news/designing-the-la-sirena) · [EVERSPACE 2](https://everspace-game.com/the-game/) · [Homeworld 3 gameplay trailer](https://www.homeworlduniverse.com/homeworld-3-war-games-gameplay-trailer/) · [ARCOspace asset library](https://drive.google.com/drive/folders/1c-jf7Xsl9WuDruwr-fho8pnbPzYpdFN6)
