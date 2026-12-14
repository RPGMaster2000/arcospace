# Trap resolution audit for Stage 12B

Use `CardEffects._apply_effects`, `CardEffects._opposing_hit`, `Traps.after_discard`, `Traps.after_card` and `CardEffects.resolve_trap_reaction` as the ordering authority. A single exchange can consume one opposing trap. Its benefit can happen inside the triggering operation, with retaliation resolved at the end of the card. The board keeps its exact-once commit, pre-hit Shield preview, trap reveal privacy and terminal deferral.

| Kind | Observed resolver boundary | Required next playback |
|---|---|---|
| Screen | Restores after initial stripping and immediately before eligible incoming damage. | Reveal and restoration, incoming hit, then return strike. |
| Plating | Enters the Hull path after existing Hull guard. | Shield absorption, armor activation and actual prevention, remaining Hull result, then return strike. |
| Salvo | Triggers after confirmed effective attack, including absorbed damage. Compound retaliation uses half penetration. | Confirm incoming result and then show the opposed salvo with absorption and penetration. |
| Pursuit | Triggers after a landed Defense command. The compound trap strips Shields just before its own strike. | Show the Defense effect, shield stripping and then retaliation. |
| Emergency | Triggered by actual shield break. Legacy form gains Crew at trigger. Compound form restores shields after the return hit. | Keep these two branches distinct and preserve the result of the restore suppression rules. |
| Reserve | Rule hook on discard and qualifying compound Supply actions. Collects the lowest reserve. | Use the actual chosen reserve. Follow the gain with a verified strike where the trap has one. |
| Salvage | Materials gain at the eligible trigger. Synthesizer disruption for supported compound retaliation follows contact. | Gain, return hit, then measured production loss. |
| Reclaim | Only triggers after positive Hull damage in the triggering report. | Hull hit, own-ship Materials recovery, then return fire where applicable. |
| Absorb | Requires positive absorption and pays Energy at trigger. Legacy form caps the award by the absorbed amount. | Show absorbed energy feeding the defending ship before return fire. |
| Reflect | Uses accumulated absorption to derive actual return damage, bounded by the resolved version. | Establish absorption and reflect from the defending field. Use the actual return report. |
| Agent | Intercepts theft inside effect execution. Legacy may move Crew back to the defender. Compound return and Quarters change follow. | Present the blocked theft and only the actual legacy transfer or compound consequence. |
| Counter | Activates at the first qualifying drain or production reduction. Its prevention budget can be consumed in later components of the same exchange. | Mark first interception, then show each actual remaining loss and the return strike and Reactor consequence. |

For Stage 12B, capture each trap benefit at its actual mutation or prevention site. Identify the trap holder as the source of the return strike and re-use the shared contact and impact timeline. Retain the old aggregate report for the Board's refill, overflow and victory handling until those callers can consume equivalent data. Test screen restoration before impact, guarded or plated Hull damage, reflection, resource interruption, lethal retaliation, and simultaneous termination on both actor sides.
