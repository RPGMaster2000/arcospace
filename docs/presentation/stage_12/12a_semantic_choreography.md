# 12A · Semantic architecture and production pilots

The board still owns the action lock, copies the combat state, resolves each exchange once, and commits it at the existing impact boundary. It applies the deferred hand tactic at that boundary, and the pending-Hull timeline owns any overflow. The presentation director receives immutable records of the authoritative operations and advances visual cues. Its reserve overlays affect the HUD snapshot only. Forecasters and simulated matches use the original resolver path without allocating an observer.

The observer travels through CombatExecution, CombatModifier and CardEffects. Its ordered records distinguish payment, misses, observed shield restoration, shield absorption, Hull damage, prevention, conditional results and explicit reserve gains or transfers. Records carry an exchange ID, index, source identity, upgrade, actor, affected side, before and after values, and relevant provenance. Private trap arming publishes a redacted identity. Screen and Plating insert a reveal record at their actual trigger points. The existing trap reporting and cinematic reveal continue to own presentation for those exchanges.

## Playback

| Pilot | What the sequence communicates |
|---|---|
| Laser Burst | Payment and an aimed pulse volley precede the shield or Hull contact. The conditional hit remains a separate resolved record. |
| Adaptive Command | Defensive emitter and field reinforcement precede the Materials recovery. Upgraded Energy recovery receives its own beat. |
| Power Siphon | Energy payment appears before the exotic shot. The committed shield collapse stays readable before the actual Energy recovery reaches the reserve. |
| Energy Siphon | Luminous packets travel from the depleted reserve's vessel to the receiving vessel. The readouts show the two actual changes together on arrival. The delivery creates neither a weapon impact nor damage. |

Rapid, Standard and Cinematic set the command's anticipation, delivery and consequence timings. Cinematic uses a longer charge and a slightly larger weapon envelope. The independent speed control scales the shared command clock, and Minimal Interface Motion retains the semantic reserve changes with localized feedback in place of transfer travel. The existing CardMotion reveal, heavy camera choreography, shield overflow and terminal timelines retain their ownership and timing.

The launch gate uses the existing canonical card identity. It checks observed reserve operations against the confirmed exchange before enabling overlays. An uninstrumented passive, a triggered trap, or a terminal exchange uses established playback. This checkpoint carries four production pilots. Other card families, the complete trap counterattack sequences, income and environmental events, persistent consumption, and new ship-motion and camera recipes enter in later checkpoints.

## Combat Bench

In the Choreography tab, select the profile and speed or toggle Stage 12 choreography to compare established playback. In Cards, select the upgrade, install it, select the acting side and slot, and play the command. Repeat last Bench command restores the in-memory state, hands and RNG for the same action. Pause / resume beat and Finish choreography act on the current command clock. The inspector shows ordered committed events. Ship identity, viewport and preference overrides remain local to the bench.

```text
godot --headless --path . --editor --import --quit
godot --headless --path . --script res://tools/capture_command_presentation.gd -- <output> --audit
godot --path . --rendering-method mobile --rendering-driver vulkan --script res://tools/capture_command_presentation.gd -- <output>
godot --path . --rendering-method gl_compatibility --script res://tools/capture_command_presentation.gd -- <output> --evidence --compact --wide
python tools/run_regressions.py --godot <godot> --skip-import --script command_presentation_test
```

The [catalogue](evidence/catalogue.csv) inventories the actual executable roster. The faction catalogue supplies Counter Volley in addition to the 172 entries in the main card library. It lists 173 identities and 517 authored variants, including authored conditional branches. Rows identify pilot eligibility and the existing Stage 10B weapon profile. The inventory records authored coverage separately from finished choreography.

## Asset sources

The pilots reuse the authored Stage 10B pulse and exotic projectile profiles, the production shield response, and the existing transfer model, resource palette, and scoped sound catalogue. The transfer uses the existing Siphon style's bounded packet geometry with the direction taken from the resolved endpoints. See the [Stage 10B VFX source decisions](../expanded_combat_vfx.md) and [verified BeamFX provenance](../combat-vfx.md).

## Verification and native evidence

The eight focused headless suites passed. Combat Trace matched 72 existing exchanges and Card Effect Parity matched 2,220 cases. The expanded command fixture passed 562 checks, including comparisons with and without the event observer for all 517 authored card variants. The command fixture also passed under native Mobile Vulkan and GL Compatibility. The four live Workbench pilots matched established playback on final ship state, hands, RNG, turn continuation and committed events in both native renderers.

The [native choreography comparisons](evidence/native-choreography.webp) show matched shots with the initiating card hidden. The [ultrawide Compact transfer comparison](evidence/compact-transfer.webp) shows the directed transfer. The [Mobile Vulkan samples](evidence/mobile-commands.jsonl) and [GL Compatibility samples](evidence/gl-commands.jsonl) include each exchange trace, declared viewport settings, and timing counters.

The paired Full runs used seed 4702, 1280 × 720, Godot 4.7.2, Windows, an RTX 3080, and a Core i7-10700K with VSync and the engine frame cap disabled. Each number below is established playback → new choreography. Command duration includes hand and turn settlement. Viewport counters describe the sampled battle viewport.

| Pilot | Mobile duration, s | Mobile p95 interval, ms | Compatibility duration, s | Compatibility p95 interval, ms |
|---|---:|---:|---:|---:|
| Laser Burst | 1.93 → 2.69 | 45.92 → 45.56 | 1.93 → 2.68 | 16.75 → 16.70 |
| Adaptive Command | 1.45 → 2.23 | 45.30 → 45.75 | 1.46 → 2.23 | 16.68 → 16.70 |
| Power Siphon | 2.11 → 3.14 | 45.99 → 46.02 | 2.08 → 3.10 | 16.72 → 16.68 |
| Energy Siphon | 1.50 → 2.05 | 45.83 → 45.71 | 1.45 → 2.03 | 16.68 → 16.69 |

Each pair retained its peak draw and tracked battle-effect counts. Mobile viewport GPU samples rounded to 0.26 ms in all eight runs. Compatibility samples ranged from 1.47 to 1.66 ms. These are short Windows samples. They establish the cost and pacing of the pilots on this fixture, with no basis for a throughput or Android performance claim.

The full regression and export matrices, physical Android testing, and the final visual-recognition reel remain open. Start Stage 12B with the [pre-hit Screen sequence](trap_resolution_audit.md), then exercise terminal retaliation and simultaneous destruction before enabling the ordered director for trap exchanges.
