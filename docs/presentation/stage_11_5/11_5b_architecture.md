# 11.5B · Combat presentation inputs and CPU work

## Ownership

The board continues to validate and resolve actions through `CombatExecution`, maintain the action lock and commit delayed Hull damage through the existing timeline. The 3D board adapts that state for the cinematic director, visual effects and HUD. The director owns camera capture/restoration and staged departure. `BattleEffects` owns its visual jobs, audio dispatch and contact provenance. The HUD still consumes a display snapshot and applies visible stats, affordability and contextual information.

Before this change, the display snapshot could copy player state and rebuild modifier context for every slot and take a second copy of both ships for systems warnings. The display builder now takes one ship pair and one modifier context for the refresh. Per-card previews use those read-only inputs for shared legality, and systems warnings read the authoritative view before presentation-only shield masking. Single-card replacements still use the same display-card builder. The gameplay and forecasting entry points continue to own their original inputs and do not consume cached display results.

## Removed repeated work

- Battle VFX, resting shield fields, highlight glow and Cinematic Drift use process-local boolean caches in the existing preference service. Setters update the cache and notify listeners only after the save succeeds. They load the latest shared file first so music, audio and unrelated preferences survive. External edits to those presentation keys are read when a new game process starts. In-game controls still update active scenes immediately.
- Reapplying an equal ion-glow state preserves its existing card style. Discard button fitting only changes theme metrics when the values differ. Cursor, touch, availability, cancellation and redraw behavior still use the native controls.

The measured drift step was about 25 µs on both hardware backends. Its exact-frame hull safety checks remain in place. The Stage 09, 09B and tactical preview profiles are retained for deliberate Workbench comparisons and compatibility coverage. The legacy spatial readout retains its existing early exit under the production command console. Starfront and Warzone marker, timing and simulation ownership stay with their existing controllers.

## Stage 12 entry points

- The resolved exchange at `CombatExecution.resolve` and the existing delayed Hull commit at `Board._arm_pending_damage` are the sources for future semantic outcomes. Keep payment, shield absorption, prevention, transfer and subsequent gains as separate resolved facts. Existing snapshot differences remain useful for aggregate HUD reconciliation.
- Preserve `Board._act` as the command/turn owner. A future playback coordinator can consume ordered outcomes inside that lock. Trap reveal, contact timelines and the exact-once settlement tests define the current phase boundaries.
- Keep camera shots with the existing director and cosmetic launch count with weapon profiles. Feedback can present each visual contact without resolving another hit. Expose animation detail and speed through presentation preferences separately from graphics quality and Reduced Motion.

## Matched performance and verification

The same Endeavour/Marauder workbench case, seed 4702, Godot 4.7.2, RTX 3080, and 1280 × 720 Full viewport at 2× were used before and after. The CPU probes report the median of five repeated batches.

| CPU probe | Mobile Vulkan baseline → revised | GL Compatibility baseline → revised |
|---|---:|---:|
| Display snapshot | 187.66 → 161.47 µs, 14% lower | 186.77 → 156.34 µs, 16% lower |
| Unchanged HUD refresh | 1,527.60 → 1,142.47 µs, 25% lower | 1,507.97 → 1,112.77 µs, 26% lower |
| Warm Battle VFX preference read | 180.14 → 0.45 µs | 176.76 → 0.41 µs |
| Active drift step | 25.35 → 26.07 µs | 25.40 → 24.70 µs |

Low Telephoto retained its authored composition and peak count of 32,620 visible primitives. The Vulkan viewport measured 0.288 ms GPU in both runs with 22 draws. GL measured 1.485 → 1.528 ms with 49 draws and a similar whole-application p95 of 16.71 → 16.70 ms. These comparisons establish lower CPU cost per refresh. They do not establish a frame-rate change. [Revised native samples](architecture/)

All fifteen focused headless suites completed successfully. Combat trace parity matched 72 seeded traces. Card effect parity matched 2,220 checkpoints and verified live state and RNG preservation. The suites also covered reactive traps and privacy, shield shatter, beam presentation, cinematic ownership, HUD motion and card theme, persistence, Starfront, Warzone and settings. The settings fixture warms all four switches, changes the persisted music preference, and verifies that the presentation saves preserve audio and emit exactly one notification with the updated value.
