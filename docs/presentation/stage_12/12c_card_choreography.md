# Stage 12C card choreography

The implementation starts from merged main at `d90622a`, including Stage 12B and the CAM/LGT refinement in PR #228.

## What plays in the battle

The Command Presentation Director shares the Stage 12B playback clock, contact tracking and per-beat telemetry with ordinary cards. Adaptive Command +2 raises the fitted shield field before Materials and Energy arrive. Emergency Discharge reinforces its own ship, recovers Materials and then strips the opposing field. Power Siphon delivers its strike before the actual Energy recovery. Fortress Salvo uses either the Hull repair or shield reinforcement outcome from the resolver, followed by its strike. Sabotage Operation can take the recipient's Reactor offline before delivery and reserve drain.

The transfer scene separates direction, transit and receipt. Materials use angular cargo packets, Energy uses a converging stream, and Crew uses spaced communications pulses. Both reserves update on the same arrival beat. A depleted reserve can report an unsuccessful acquisition without sending packets. Local resource generation routes to or from the affected subsystem. Production changes use an authored `Body/Subsystems/{Synthesizer,Reactor,Quarters}` mount when present and otherwise find a position in the measured ship envelope. Physical repair, temporary Hull plating, shield restoration and hostile disruption use separate treatments. The payment readout stays beside its reserve inside the battle bounds.

Persistent application, refusal, consumption and expiration carry the actual effect identity and original source. During an ordered card the persistent summary and localized cue follow the corresponding beat. Turn-boundary recording also covers base and modified income and scheduled operations. Its workload is limited to the Combat Bench or a battle with relevant live effects. Turn income keeps the existing pulse and turn cadence, with brief localized cues for effect use or expiry. No effect adds a continuously running ship overlay.

## Authority and coverage

The resolver records requested and resolved amounts at the mutation sites. The director first checks the authored effect vocabulary, then verifies that the observed Hull, Shields, resource, production and persistent state changes connect from the initial snapshot to the resolved result. Read-only records include actor, affected side, source, upgrade, status provenance, branch and actual quantity. The presentation reader has no combat calculations.

The Board still resolves once and commits an ordinary offensive exchange at its first weapon contact. The director projects later operations until their visual beats. Utility exchanges settle after their ordered actions. Staged shield overflow still commits through the original pending-Hull timeline. The director waits for that cue before presenting associated Hull damage and the Board skips a duplicate aggregate animation. Card motion invokes the same production callback, so the director does not assume a raised card, card-face layout or particular activation animation.

The [catalogue](evidence/catalogue.csv) lists 173 identities and 517 authored variants. Its Stage 12C route marks 427 ordinary variants as eligible for the runtime coverage check, 54 hand-tactic variants for established playback and 36 trap variants for the Stage 12B path. The native fixture column records the authored variants exercised in the matched render suite. An existing weapon profile alone indicates neither complete instrumentation nor native choreography coverage.

Established playback remains available for unnamed and unsupported effects, deferred hand tactics, a pending Coordinated Action bonus, offline solar-flare fields, terminal ordinary exchanges, heavy shots that claim the existing scripted camera, and any exchange whose observed values cannot account for the settled state. Stage 12B remains responsible for confirmed trap reactions and terminal retaliation. Disabling battle effects or selecting established playback in the Bench also uses the existing presentation path.

## Pacing and testing the production path

Rapid, Standard and Cinematic continue to share the independently adjustable speed control. Standard uses around 140 ms for payment, up to 680 ms for delivery and around 250 ms between ordinary outcomes. Simultaneous endpoints share a transfer beat. Minimal Motion keeps the causal updates and readouts with localized effects in place of travelling packets. Full and Compact preserve the same events.

Use **Choreography** in the production Combat Bench to prepare a semantic fixture for the selected acting side and slot. The fixtures cover both Fortress Salvo branches, partial transfers, persistent placement or use, and an Industrial Reserve skill award. **Cards** and **Stats** still support arbitrary cards, upgrades and starting values. The command inspector includes requested amounts and provenance, and the turn inspector shows income, consumption and expiry. Compare established and ordered playback, pause or finish a beat and replay the identical saved command.

```text
python tools/run_regressions.py --godot <godot> --skip-import --script semantic_choreography_test
godot --path . --rendering-method mobile --rendering-driver vulkan --script res://tools/capture_command_presentation.gd -- <output> --ordinary --evidence
godot --path . --rendering-method gl_compatibility --script res://tools/capture_command_presentation.gd -- <output> --ordinary --evidence --compact --wide
godot --path . --rendering-method mobile --rendering-driver vulkan --script res://tools/capture_command_presentation.gd -- <output> --ordinary --family adaptive,power,theft,sabotage,repair-block,skill
godot --headless --path . --script res://tools/capture_command_presentation.gd -- <output> --audit
```

## Assets and rendering

The card sequences reuse production beams and projectile profiles, fitted shield materials and emitters, Hull-repair shaders, scoped audio and the existing ship-event readout pool. The QZForge projectile and trail derivatives, verified Binbun assets and Kenney masks remain in their established profiles. Resource signals vary the shared Siphon packet mesh and route, rather than loading effect demos. The new cargo shape and communications rings use shared Godot meshes within the existing per-quality packet budget. [Stage 10B effect provenance](../expanded_combat_vfx.md) · [Combat VFX licensing](../combat-vfx.md)

## Matched performance

The benchmark ran Standard 1× at 1280 × 720 Full on Windows and Godot 4.7.2 using an RTX 3080 and Core i7-10700K. It used the same seeded Endeavour–Rustjack state, camera, hand and conditions for both modes. The timed runs exclude screenshot readbacks, while the separate native evidence runs include them. VSync and the engine frame cap were disabled. Command duration includes hand and turn settlement.

| Exchange | Mobile elapsed, s | Mobile p95 interval, ms | Compatibility elapsed, s | Compatibility p95 interval, ms |
|---|---:|---:|---:|---:|
| Adaptive Command +2 | 1.47 → 2.52 | 45.66 → 45.66 | 1.45 → 2.52 | 16.71 → 16.73 |
| Power Siphon | 2.13 → 2.81 | 45.88 → 45.87 | 2.08 → 2.78 | 16.70 → 16.68 |
| Energy Siphon | 1.48 → 1.98 | 45.54 → 45.67 | 1.46 → 1.95 | 16.68 → 16.72 |
| Sabotage Operation | 1.95 → 2.82 | 45.75 → 45.98 | 1.93 → 2.82 | 16.69 → 16.68 |
| Blocked Hull Patch | 1.44 → 2.01 | 45.86 → 45.80 | 1.42 → 2.00 | 16.70 → 16.69 |
| Industrial Reserve | 1.47 → 2.12 | 45.74 → 45.53 | 1.45 → 2.08 | 16.72 → 16.70 |

These six Standard exchanges take about 0.49–1.07 seconds longer end to end as the distinct outcomes become readable. The largest measured draw peak increase was three draws, with no increase in peak tracked effects. Viewport GPU medians remained near 0.256 ms on Mobile Vulkan and 1.38–1.60 ms on Compatibility. CPU viewport medians ranged from 0.078–0.102 ms and 0.325–0.383 ms respectively. The individual measurements are desktop samples. Viewport counters describe the battle viewport and physical Android performance remains pending. [Mobile Vulkan timing data](evidence/cards/mobile-timings.jsonl) · [Compatibility timing data](evidence/cards/gl-timings.jsonl)

## Native evidence and verification

Thirteen matched scenarios on each renderer produced identical final ship, hand and turn state, hand and modifier RNG, and committed command and turn records in established and ordered playback. They cover eleven authored identity-and-upgrade combinations, with additional fixtures for the second Fortress Salvo branch and for an active player skill. The Mobile Vulkan captures use Full presentation at 1280 × 720, and the Compatibility captures use Compact at 1680 × 720.

- [Compound shield, resource and stripping beats](evidence/cards/defense-and-recovery.webp)
- [Conditional branches, production, persistent use and skill recovery](evidence/cards/branches-and-systems.webp)
- [Energy, Materials and Crew transfer paths in Compact](evidence/cards/transfer-paths.webp)

The 17 focused headless suites passed. Five focused suites also completed on each native renderer. These cover the new semantic route, Stage 12B traps, the Stage 12A command pilots, card/VFX timing and the existing CAM/LGT console. The dedicated semantic suite passed 195 checks headless and 196 on each renderer, including live paired playback, trace validation, confirmed persistent expiry, consecutive actions and ordinary terminal fallback. The existing command fixture retains pause, finish, cancellation and repeated Workbench checks and compares all 517 authored variants with and without observation. Exact combat traces, Shield overflow, skill, persistent-effect and hand-tactic checks also passed headless. Some existing fixtures still report nonfatal shutdown warnings.

The Windows release executable started, the packed Windows and Web menu-to-battle checks passed, and the exported WebAssembly application started in a fresh headless Edge profile. The Android debug APK exported with valid v2 and v3 signatures. Physical Android play and performance and full hosted CI are still separate verification steps.

## Stage 12D handoff

Use the existing delivery marker and contact callback for art-direction changes to weapon travel and ship reaction. The director exposes resolved shielding, penetration and actual source separately from the packet renderer. Keep heavy camera ownership and the same fallback boundary until the dedicated sequence has its own matched tests. Full choreography for hand tactics, turn-boundary storytelling and solar-flare exchanges remains open.
