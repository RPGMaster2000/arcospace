# Battlefield command console

The production `battle_interface.tres` enables the console. The Interface workbench can switch between this profile and the earlier spatial treatments. Battle snapshots and presentation settings stay separate.

- `BattleLayout` fits all hand slots into a shared responsive region. `BattleHUD` uses that same geometry for both defense lanes, reserves space for the rails and fits the tactical drawers above the console. The native `CommandConsole` draws the mount and shield arcs without accepting input. Existing controls still source their values from the battle display snapshot.
- Resource symbols and production values stay in the top corners with EMP directly underneath. Resource names and production terminology remain available in the tactical controls and tooltips. The enemy EMP readout is passive and indicates 0% with an unavailable tooltip when a scenario has no enemy EMP charge data. The existing player action remains on the EMP control and retains its lock and activation checks.
- Hull numbers and segmented bars mirror across the middle of the console. Shield numbers and blue symbols sit on the inside. The arc disappears at zero shields and stays steady in Reduced Motion.
- `ShipEventReadouts` projects committed hit positions and cosmetic system feedback into native 2D labels. Its six slots share one short lifetime. Screen-space placement reserves both hulls, the console and other active labels. The battle effect controller still owns when feedback plays.
- The lower keys use the same mounted style, with separate menu, systems, boon and discard accents. Tactical drawers open from resource latches. Card corners use the shared resource glyphs. Card affordability darkens the interior and art while keeping an illuminated border and readable text.

## Fields, lenses and backgrounds

**Settings → Resting shield fields** controls the faint idle shell. The fitted shield mesh and interception geometry still own gameplay contact, restoration and collapse. Ship rendering applies a tighter visual fit to the resting surface only. Contact flashes still play when resting shells are off. Battle VFX can disable the resting draws. No new lights or shadow maps are used.

Close Pursuit uses a 49° lens and a bounded rear-quarter search against both authored hull bounds and the flight region. The existing Over the Shoulder shot resource stays intact. The small camera picker is developer-only in the production HUD. Cinematic camera ownership and drift use the existing paths.

The four curved backdrops use smaller angular focus spans and separate procedural star, dust and haze detail in the existing panorama pass. Their orientation and grade still come from the backdrop profile. `angular_detail` controls the three strengths. Compact reduces the star and dust contribution and omits the second cloud layer. The shader adds no textures or background draw calls.

## Native comparisons

The paired captures use Endeavour versus Marauder, seed 4702, in Tarantula Reach. They use the actual battle scene in the Developer Workbench. Merged main at `545da7c` supplies the baseline, with the same capture harness used on both revisions. The camera button is visible because the harness enables developer controls.

| Fixture | Baseline | Revised |
|---|---|---|
| 1280 × 720, Mobile Vulkan, Classic | [Before](battlefield_console_evidence/classic-before.webp) | [After](battlefield_console_evidence/classic-after.webp) |
| 1280 × 720, Mobile Vulkan, Low Telephoto | [Before](battlefield_console_evidence/telephoto-before.webp) | [After](battlefield_console_evidence/telephoto-after.webp) |
| 686 × 384 window, Compact Compatibility, Classic | [Before](battlefield_console_evidence/compact-before.webp) | [After](battlefield_console_evidence/compact-after.webp) |
| Close Pursuit | [Existing Over the Shoulder](battlefield_console_evidence/shoulder.webp) | [1280 × 720](battlefield_console_evidence/pursuit.webp) · [Titania vs Sentinel, 1680 × 720, Aureline Orbit](battlefield_console_evidence/pursuit-ultrawide.webp) |

[Compact drawer clearance](battlefield_console_evidence/compact-drawer.webp) · [Discard Mode](battlefield_console_evidence/discard.webp) · [Unaffordable cards](battlefield_console_evidence/affordability.webp) · [World-space Hull feedback](battlefield_console_evidence/hit-readout.webp) · [Reactive shield contact](battlefield_console_evidence/shield-contact.webp) · [Depleted field and arc](battlefield_console_evidence/shield-offline.webp)

```text
godot --path . --rendering-method mobile --rendering-driver vulkan --script tools/capture_developer_workbench.gd -- test-results/battlefield-console/desktop --spacecraft --enemy=marauder --console-states --console-compare --actions
godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 --script tools/capture_developer_workbench.gd -- test-results/battlefield-console/compact --spacecraft --enemy=marauder --size=686x384 --compact --console-states
godot --path . --rendering-method mobile --rendering-driver vulkan --script tools/capture_developer_workbench.gd -- test-results/battlefield-console/ultrawide --spacecraft --player=2 --enemy=sentinel --wide --orbit
```

Create the capture output directory before running. For the baseline revision, copy the capture harness and omit `--console-states` and `--console-compare`. The latter runs two rounds of three configurations at the same camera pose, changing angular detail and resting-shell visibility. The action frames use scoped auditions of the production audiovisual paths.

## Rendering cost

Windows, RTX 3080, Godot 4.7.2. Each row samples 32 settled frames. GPU and CPU are the scene viewport counters. Frame intervals come from the whole application and are sensitive to background load, especially the desktop Vulkan p95. The compact window is a desktop simulation and preserves the independent 1286 × 720, 1.48× viewport used by that fixture.

| Settled fixture | Frame median / p95, before → after | Viewport CPU, before → after | Viewport GPU, before → after | Draws, before → after |
|---|---:|---:|---:|---:|
| Mobile Vulkan Full, Classic, 1280 × 720 at 2× | 16.67 / 44.94 → 16.66 / 45.73 ms | 0.13 → 0.16 ms | 0.14 → 0.27 ms | 20 → 22 |
| Mobile Vulkan Full, Low Telephoto | 16.67 / 45.47 → 16.67 / 44.69 ms | 0.13 → 0.17 ms | 0.16 → 0.29 ms | 20 → 22 |
| Compatibility Compact, Classic | 16.67 / 16.72 → 16.66 / 16.70 ms | 0.41 → 0.49 ms | 1.86 → 2.03 ms | 41 → 43 |
| Compatibility Compact, Low Telephoto | 16.66 / 16.69 → 16.67 / 16.71 ms | 0.42 → 0.66 ms | 1.90 → 2.81 ms | 41 → 43 |

With shield sweeps suppressed, same-process Mobile Vulkan Telephoto GPU medians were 0.16 ms with angular detail and fields disabled, 0.28 ms with angular detail alone, and 0.29 ms with both active in both rounds. Resting fields added two draws and 2,176 visible primitives with both ships shielded. The Full steady texture allocation stayed at 261.68 MiB. The Compact GPU result varied between runs. On a separate matched run the revised Compact Telephoto GPU time measured 1.70 ms with the same 43 draws. Physical Android timing remains unverified.

The headless and rendered suites register `battlefield_console_test`. It covers mirrored bounds, camera clearance on differently sized hulls, panel stability, Reduced Motion, full and depleted fields, interception with the field toggle off, EMP, Boons, drawer clearance and snapshot parity. The existing shatter assertions continue to guard contact and overflow commit boundaries.
