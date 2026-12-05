# Combat audiovisual foundation

## Audit and design

Ordinary attacks already used a beam and a fixed contact boundary, but the beam appeared without a distinct muzzle buildup or weapon sound. Shield breaks, Hull hits, ship recoil, major cinematics, card movement, numerical deltas and EMP already had useful feedback. Resources and production primarily reacted at the HUD. Rapid updates could also let an older count animation overwrite a more recent one.

The new sequence uses a short, readable anticipation at the firing ship, a separate discharge cue, then impact at the established contact boundary. It follows the anticipation and payoff of card-based games such as Balatro and Slay the Spire, and the distinction between firing unit, travel and target response in ship combat. These are pacing and readability references for Arcospace's existing artwork.

## How it works

- `BattleEffects` owns the shared cues. The board supplies attack context or actual committed deltas. Weapon anticipation uses 85 ms by default inside the existing travel window. Ordinary beam travel remains 450 ms. Fully piercing authored attacks use an amber projectile with the same contact timing. The reserve tile can signal an impending spend while the numeric payment still follows the authoritative result.
- Shield and Hull hits have distinct color and shape. Existing ripples, animated recoil, Hull repair, destruction, Shield shatter and EMP cinematics remain in place. Fabrication uses angular geometry, Energy uses nested rings, Crew rises as green light, and resource transfers move toward the opposite ship. Production changes, resolved traps, tactical commands, Overdrive and Systems Failure each have a localized cue. Compatibility and Mobile use the same lightweight geometry.
- Supplemental effects run on cosmetic tweens. They overlap with existing jobs and never extend the action lock, mutate combat state or take draws from combat RNG. An overlapping counter continues from the value on screen and settles to the last authoritative value. Minimal motion keeps gentler cues and omits the secondary rings and rays. Disabling battle VFX clears cosmetics and preserves timing.
- The default cue envelope is 120–780 ms. Existing major-event sequences retain their own settings. The profile exposes cue colors, durations, scale and audio event IDs, along with per-cue scene overrides and optional `WeaponMuzzle` and `ImpactAnchor` paths. Missing anchors use the live ship geometry. Geometry is shared and the number of active cosmetic cues is capped at 16 by default.
- The existing 12-voice SFX pool, settings and limiter now mix synthesized charge, three shot variants, Shield restoration and trap cues with the previously authored procedural catalog. New sounds were generated offline by `tools/generate_sfx.py`. Replacement clips use the same catalog IDs and inherit their priority, cooldown and voice controls.

## Presentation Lab

Open **Developer Testing → Presentation Lab**. It uses the chosen player model and an authored enemy model in the battle scene. Choose the cue and ship, set magnitude, speed, reduced motion and audio, then replay an individual cue or a combined shot, break, impact and repair. The lab previews the combat cue system without an expedition or ship-state transaction. Speed and motion overrides are local to the preview.

## Native evidence

- [Continuous combat before](./before.mp4)
- [The same combat after](./after.mp4)

The Movie Maker recording uses real Board actions with fixed opening inputs and seeded replacement draws. It covers both firing directions, Shield absorption and breaking, Hull damage, Shield restoration, a piercing attack, resource transfer, Play Again and repair. The clips contain the native game audio mix with music disabled for comparison. To repeat, launch Godot with the shipping GL Compatibility renderer and `ARCOSPACE_BATTLE_HUD_BOOT=0`, then use `--script res://tools/combat_feedback_recording.gd --fixed-fps 24 --write-movie combat.avi`. The same script can be supplied by absolute path on main for the baseline.

Both captures ran 506 frames at 24 FPS (21.08 s). All ten action durations and Hull and Shield results matched frame for frame, including the final victory. Both AAC tracks contain the in-game mix. Peaks were −12.8 dBFS before and −13.1 dBFS after.

Movie Maker reported 13.83 → 28.35 ms of CPU render time per frame and 24.47 → 35.71 ms of GPU render time per frame under llvmpipe. The revised recording overlapped a separate software-rendered validation run. Encoding also rose from 13.69 to 19.14 ms per frame, so this is a shared-host measurement and cannot isolate the effect cost. Physical Android frame time, thermal behavior, speakers and headphones still need manual verification. The lab's replacement slots accept authored art and sound while retaining the procedural defaults.
