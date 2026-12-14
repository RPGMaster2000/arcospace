# 12B • Trap choreography

Stage 12B starts from merged main at `041fcf1`, including Stage 12A and the HUD and Starfront refinement in PR #224.

## Resolution and playback

`Traps.consume()` records a confirmed reveal at the point where the resolver removes the armed record. Before that boundary the stream contains no trap identity. The observer remains optional. It records actual affordable payment, conditional damage, shield absorption, plating prevention, theft and disruption prevention, reserve recovery, retaliation, and follow-up production or restoration. Reaction entries carry the trap card, upgrade and holder as their source. A Counter exchange can publish several prevention beats against the same budget with one reveal.

The Board determines the command once using its existing deferred commit and hand transaction. The Command Presentation Director plays that result using projected HUD values and shield strength. Weapon delivery never applies damage. For a terminal exchange the definitive outcome, replacement policy and destruction timeline remain Board-owned and follow the final reaction. This lets a legitimately lethal return strike launch before the defender's ship is destroyed. Overflow still uses the authoritative pending-Hull timeline. Playback uses each traced operation to avoid duplicate impact and shield feedback at commit.

Offensive Resource Overdrive also uses the ordered trap path when it triggers a reaction. Normal commands retain their existing choreography coverage. The established trap path remains available through the Workbench comparison control and when battle effects are disabled.

## Treatments

| Family | Ordered presentation |
|---|---|
| Screen | Prior stripping, confirmed reveal, shield emitters and field restoration, incoming contact, return pulses where present. Suppressed restoration reports the zero result. |
| Plating | Actual shield absorption, concentrated metallic armor response, the amount prevented, remaining Hull loss, then the return rail strike. |
| Salvo | Incoming contact first. A return volley shows each resolved shield or Hull consequence and preserves half penetration for the compound variant. |
| Pursuit | Observe the resolved Defense effects before the hunter reveals. Compound Pursuit strips the available field before launching its interceptor. |
| Emergency | The shield break precedes the emergency system alert. Legacy saves gain Crew. Compound saves retaliate and then restore the actual field. |
| Reserve | The resolver's selected lowest reserve receives a local logistics packet flow. Compound Reserve can trigger on Supply and deliver a precision shot. |
| Salvage | Materials converge on the holder. A compound strike is followed by the resolved Synthesizer disruption. |
| Reclaim | Material fragments converge from the registered Hull contact after the Hull loss. The ship receives Materials and may return fire. |
| Absorb | A shield contact feeds an inward Energy stream. Legacy recovery is capped by the absorbed amount. Compound Absorb can fire a return ion orb. |
| Reflect | The saved shield contact is the origin of the reversed phase pulse. Both endpoints remain visible in the selected resting composition. |
| Agent | A communications signal is interrupted by localized interference and short, stopped packets. Blocked quantities and any actual legacy Crew transfer or compound Quarters disruption appear separately. |
| Counter | The first prevention reveals the trap. Each protected reserve or system receives its own interference cue and exact amount. Partial losses, return electricity and Reactor disruption follow their resolved order. |

Rapid, Standard and Cinematic give the reveal approximately 0.26, 0.62 and 0.91 seconds at 1×. Standard uses around 0.25 seconds between ordinary consequences and up to 0.68 seconds for initiating delivery. Compatible reveal and response cues share the same beat. Playback speed scales the shared clock independently of quality. Cinematic adds an optional sub-two-degree orientation accent to selected return shots. It checks both hull and active shield envelopes against the current framing, preserves the lens and hands the exact pose back to Cinematic Drift. Minimal Motion uses a static card reveal, localized telemetry and no transfer travel or camera accent.

## Audition and reproduction

Use the **Traps** tab in the production Combat Bench to choose the trap, upgrade, holder, matching or custom card, discard, suppression or guard, and terminal starting conditions. Use the existing **Stats** tab for exact reserves, production, Hull and Shields. Legacy saved traps can be auditioned alongside authored variants. Prepare and play the exchange, then use **Choreography** to compare established and ordered playback, pause or finish the beat and inspect the committed records. Replays restore the same in-memory combat checkpoint and hand and modifier RNG state.

```text
python tools/run_regressions.py --godot <godot> --skip-import --script trap_choreography_test
godot --path . --rendering-method mobile --rendering-driver vulkan --script res://tools/capture_command_presentation.gd -- <output> --traps --evidence
godot --path . --rendering-method gl_compatibility --script res://tools/capture_command_presentation.gd -- <output> --traps --evidence --compact --wide
godot --path . --rendering-method mobile --rendering-driver vulkan --script res://tools/capture_command_presentation.gd -- <output> --traps --family screen,plating,reflect,counter,simultaneous
```

The capture route uses native production renders with the initiating card hidden during the exchange to expose the causal beats. Include `--cinematic` for the camera accent or `--legacy` to use saved trap records with the selected families. Omit `--evidence` to avoid including screenshot readbacks in frame timing.

## Assets and reuse

The implementation reuses the Stage 10B weapon catalog, shared projectile and beam layers, scoped audio, the existing localized shield contact, emitter and shatter stack, and the ship-event readout pool. Return fire uses the existing Counter Salvo, pulse, railgun, guided missile, kinetic, ion, phase and branch-lightning profiles. The metallic Plating and electrical interception accents reuse the bounded impact geometry and Stage 10B shader optics. Absorb, theft and local resource collection share the Siphon packet renderer. There are no new vendor redistributions, full-screen render passes or dynamic lights. Source and derivative notices remain with the [existing weapon catalogue](../expanded_combat_vfx.md) and [asset provenance](../combat-vfx.md).

## Native evidence and performance

The matched capture uses the Stage 11.5 measurement utilities and a seeded Endeavour–Rustjack encounter. The full sequence was exercised with Mobile Vulkan at 1280 × 720 Full and GL Compatibility at 1680 × 720 Compact. Both runs matched the established outcome for all twelve families and both terminal scenarios. The card-hidden review shows the actual field emerging before contact, partial Plating prevention and remaining Hull loss, purple phase reflection from the field, two separate Counter interceptions, and Emergency restoration after retaliation.

- [All twelve families at a glance](evidence/traps/all-families.webp)
- [Matched Screen sequence](evidence/traps/screen-order.webp)
- [Plating, Agent, Counter and Emergency](evidence/traps/ordered-consequences.webp)
- [Matched lethal retaliation and simultaneous destruction](evidence/traps/terminal-exchanges.webp)

The timed pairs ran at 1280 × 720 Full and Standard 1× on Windows with Godot 4.7.2, an RTX 3080 and a Core i7-10700K. VSync and the engine frame cap were disabled. Benchmark intervals include hand and turn settlement. The benchmark excludes screenshot readbacks. Figures are established playback → ordered playback.

| Exchange | Mobile elapsed, s | Mobile p95 interval, ms | Compatibility elapsed, s | Compatibility p95 interval, ms |
|---|---:|---:|---:|---:|
| Screen | 5.48 → 4.44 | 45.73 → 45.31 | 5.40 → 4.46 | 16.73 → 16.68 |
| Plating | 5.02 → 4.64 | 45.44 → 45.59 | 4.99 → 4.63 | 16.68 → 16.70 |
| Reflect | 5.02 → 4.17 | 45.72 → 45.51 | 5.00 → 4.14 | 16.69 → 16.68 |
| Counter | 4.84 → 4.81 | 45.57 → 45.49 | 4.82 → 4.77 | 16.69 → 16.69 |
| Simultaneous destruction | 4.62 → 3.97 | 45.65 → 45.54 | 4.42 → 3.84 | 16.69 → 16.69 |

Mobile sampled viewport GPU medians remained between 0.252 and 0.256 ms. Compatibility GPU medians ranged from 1.52 to 1.74 ms. Compatibility Counter's sampled viewport CPU median rose from 0.419 to 0.448 ms while its p95 interval held at 16.69 ms. Its peak visible draws increased by one on each renderer. The four other exchanges had unchanged or lower draw peaks. Tracked effects never exceeded three in these samples. This is a short Windows comparison with background headless testing. It measures the sampled battle viewport separately from whole-application intervals and does not establish a sustained throughput gain. [Mobile Vulkan measurements](evidence/traps/mobile-timings.jsonl) · [Compatibility measurements](evidence/traps/gl-timings.jsonl)

## Verification

The dedicated trap fixture compares resolver state, damage reports and RNG with and without observation for the 36 authored variants and 12 legacy records in both directions. It also checks Counter's shared budget and Overdrive reflection. Live fixtures exercise all families, shield suppression, cancellation during a confirmed reveal, skipped playback, and terminal and simultaneous damage on both sides. The matched native benchmark also compares final ship and hand state and hand and modifier RNG.

All 266 local headless fixtures passed. The five focused tests passed on each native renderer. These cover trap choreography, trap input and privacy, command playback, card/VFX timing and the existing battle camera. The final trap fixture passed 522 checks on each renderer, including Screen saving a critically damaged defender. Legacy Reserve, Emergency and Agent also matched established playback in native Compatibility. Combat Trace and Card Effect Parity matched their existing reference cases. Verbose shutdown traced older reactive-trap fixture warnings to audio stream playback, reproduced on the Stage 12A checkpoint. The trap hand and Overdrive fixtures now retire their audio before process exit and passed the focused headless rerun without warnings. Some other headless fixtures still reported shutdown warnings under the established runner.

Windows release export and executable startup passed, and the Windows and Web packs passed the production menu-to-battle route. The exported WebAssembly application also loaded in a fresh headless Edge profile. The Android debug APK exported and passed v2 and v3 signature verification. Physical Android performance and the complete hosted regression matrix remain separate certification checks.

## Stage 12C handoff

Extend the same event choices and display overlays to routine multi-effect cards. Reuse the delivery marker before affected operations, the two-endpoint transfer, resource and subsystem contact accents, and the reversible camera accent. Preserve the source-side distinction for reactions. Skills and other uninstrumented mutations can still appear in the established settlement delta. Stage 12C should move those causes, persistent operations and income into explicit events before relying on them for choreography.
