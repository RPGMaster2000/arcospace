# Stage 12D weapon delivery and ship reactions

The branch starts at main revision `f15f3016`, which includes the Stage 12A–C choreography and PRs #229 and #230. The five baseline fixtures passed before the production edits. They cover command presentation, semantic choreography, weapon profiles, beam contact and card-to-VFX timing.

## Playback and authority

The Command Presentation Director reads the existing attack and consequence events. Its delivery marker still waits for the weapon to reach the fitted surface before invoking the existing contact callback. The first ordinary attack commits the command once. Shield overflow still runs through the pending-Hull timeline, and subsequent attacks, trap reactions and resource or subsystem changes retain their recorded ordering.

`WeaponAttachments` binds a shot to an authored muzzle or to the facing Hull boundary. A reflected shot keeps its point on the source shield. The renderer follows the recipient's fitted shield and traces the solid Hull once per directed attack. It carries that Hull point in local coordinates so it stays attached as the target moves. Shield and Hull contact data remain separate until the corresponding resolved events.

The shared renderer uses the authored weapon catalogue and the director's delivery window. Stage 12D profiles add charge pacing, launch impulse and an optional beam release. A viewport can use the same sequence in Full or Compact. Compact bounds packet and impact geometry and omits the pooled surface light. Minimal Motion keeps contact feedback and resolved readouts while suppressing ship displacement and lighting pulses.

| Delivery | Motion and visual treatment |
|---|---|
| Light kinetic and pulses | Short charge and recoil, narrow tracers and staggered pulses. Multi-packet volleys fan out in flight and converge on one resolved surface. |
| Heavy rail | Longer spool, a single fast sabot and a stronger firing impulse. Narrow wake and directional hot fragments make Hull contact readable. |
| Energy packets | Compact emissive heads with softer wakes. The lighter projectile profile preserves the separation between flight and contact. |
| Sustained, phase and electrical beams | The leading edge reaches the tracked surface at the delivery marker. Core and envelope fall away after contact. |
| Guided weapons and boarding | Powered heads follow the tangent of their route. Guided wakes grow as the salvo accelerates. The existing impact and breach profiles supply the contact treatment. |

Shield absorption produces a localized surface response and a shallow push. Shield collapse adds a stronger field impulse and retains the fitted surface through the start of fragmentation. A later Hull consequence snaps into its own localized impact, flash and longer recovery. Resolved Hull loss controls the reaction amplitude. A fully prevented hit uses the mitigation cue. Production changes continue to use their existing localized subsystem cues.

A single mass-scaled, directional impulse drives the Hull, weapon mounts and Shield together. It eases back to the idle pose, with bounded overlap when successive contacts arrive before recovery. Full presentation can briefly reuse one shadowless, Hull-layer light per ship. Beam tails, impact nodes and reaction tweens retire with the existing effect jobs. Cancelling restores the pose and disposes of pending presentation. The director pauses the launch clock and the associated reaction and release jobs together.

## Production Combat Bench

Open **Choreography** in the Combat Bench. Choose a combat fixture and acting side, prepare it, then use **Play prepared command**. Store the exchange start or use **Repeat last Bench command** for a paired comparison. The **Weapon delivery and ship reactions** switch controls Stage 12D while the Stage 12 choreography switch keeps the ordered card exchange active. The Bench continues to use the normal ship selectors, pacing, speed, pause, finish and replay controls.

Fixtures cover fully absorbed light rail fire, heavy rail with overflow, direct Hull damage, a sustained beam, a guided enemy salvo, a two-shot laser exchange, a projectile followed by reserve recovery, and a fully prevented Hull hit. The [coverage inventory](evidence/catalogue.csv) identifies the seven authored card variants used across these eight fixtures.

```text
python tools/run_regressions.py --godot <godot> --skip-import --script weapon_choreography_test
python tools/run_rendered_regressions.py --godot <godot> --skip-import --renderer mobile --script weapon_choreography_test
godot --path . --rendering-method gl_compatibility --audio-driver Dummy --script res://tools/capture_command_presentation.gd -- <output> --weapons --compact --evidence
godot --path . --rendering-method mobile --rendering-driver vulkan --audio-driver Dummy --script res://tools/capture_command_presentation.gd -- <output> --weapons
```

The `--weapons` harness uses the production board with the same seed, model, hands, stats and camera for each comparison. With `--evidence` it takes sequential frames. The timing runs omit image readback. The harness compares final ships, hands, combat RNG, resolved command events and turn records.

## Assets and boundaries

The muzzle, wake and contact layers reuse the existing QZForge derivatives, Godot meshes, fitted Shield materials and scoped audio. The vendor beam and hit scenes remain on their established routes. [Weapon catalogue and provenance](../expanded_combat_vfx.md) · [Imported combat effects and licenses](../combat-vfx.md)

Terminal ordinary exchanges, heavy shots that acquire the existing camera, unsupported card effects and deferred hand tactics keep their established fallback. Confirmed traps keep the Stage 12B route. The new presentation owns delivery geometry and reactions inside these existing boundaries.

## Matched performance and native evidence

The eight comparisons per renderer used Standard at 1×, 1280 × 720 Full, seed 4702, Godot 4.7.2 and an Intel Arc 140V on Windows. The Bench used the same ship pairing and setup within each pair. The capture harness verified exact gameplay parity in all 16 comparisons. Times below are wall-clock command duration in seconds and application p95 frame interval in milliseconds, from Stage 12C to Stage 12D.

| Exchange | Compatibility duration | Compatibility p95 | Mobile Vulkan duration | Mobile Vulkan p95 |
|---|---:|---:|---:|---:|
| Light rail / absorption | 3.73 → 3.62 | 7.10 → 7.08 | 2.96 → 2.89 | 3.08 → 2.96 |
| Heavy rail / overflow | 3.28 → 2.87 | 7.71 → 7.30 | 2.71 → 2.64 | 2.99 → 2.95 |
| Plasma / direct Hull | 3.07 → 2.63 | 7.20 → 7.97 | 2.46 → 2.40 | 3.08 → 2.62 |
| Sustained beam | 2.87 → 2.65 | 8.35 → 7.91 | 2.65 → 2.65 | 3.18 → 2.97 |
| Guided enemy salvo | 2.62 → 2.55 | 7.71 → 7.10 | 2.54 → 2.54 | 2.96 → 2.94 |
| Pulse / second attack | 3.49 → 3.50 | 6.99 → 7.36 | 3.48 → 3.48 | 2.98 → 3.00 |
| Power Siphon / follow-through | 3.05 → 2.79 | 6.87 → 6.88 | 2.79 → 2.78 | 3.32 → 2.79 |
| Prevented Hull impact | 2.26 → 2.27 | 7.02 → 8.23 | 2.26 → 2.26 | 2.94 → 2.94 |

Peak tracked effects remained at three. The largest draw-call increase was one. Median viewport GPU timings show mixed results on Compatibility and small changes on Mobile Vulkan. Timing samples describe desktop rendering and physical Android performance is still open. [Matched timing CSV](evidence/weapons/matched-timings.csv)

- Siege Lance on Mobile Vulkan Full. [Anticipation](evidence/weapons/beam-charge.webp) · [Launch](evidence/weapons/beam-launch.webp) · [Travel](evidence/weapons/beam-travel.webp) · [Contact](evidence/weapons/beam-contact.webp) · [Settled](evidence/weapons/beam-settled.webp)
- Siege Driver on Mobile Vulkan Full. [Shield collapse](evidence/weapons/rail-shield.webp) · [Hull overflow](evidence/weapons/rail-overflow.webp)
- Other exchanges. [Light kinetic absorption](evidence/weapons/light-shield.webp) · [Direct plasma Hull impact](evidence/weapons/plasma-hull.webp) · [Enemy missile travel in Compatibility Compact](evidence/weapons/missile-compact.webp) · [Mitigated attack in Compatibility Compact](evidence/weapons/blocked-compact.webp)

## Stage 12E handoff

Use the existing delivery marker to coordinate camera cuts, and the resolved Shield and Hull beats to time any framing or impact emphasis. The mounted origin and surface bindings already follow the ship pose. Carry the matched Bench fixtures into camera testing to check each composition against the same combat and RNG records, including compact playback and heavy-shot fallbacks.
