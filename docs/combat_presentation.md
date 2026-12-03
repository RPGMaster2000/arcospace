# Combat presentation

## Reactive traps

The family color remains at the top of a trap card. The frame and background blend into purple toward the footer, and all armed backs use the same purple holographic treatment. The enemy indicator uses a 0.57 scale and shows a generic back until the resolver confirms a reaction.

A triggered exchange retains the armed slot while the rings expand from its displayed center. The back moves into the reveal, turns over, and holds the face for 1.35 seconds. Reduced motion and disabled battle VFX use a static announcement and the same readable reveal. The board keeps ownership of combat input through the reveal and action. Settings pauses that presentation, and Android Back returns to the same reaction.

The resolver determines damage and reaction values once. The board uses detached stats for the reveal and the pre-hit Shield restoration, commits the exchange at impact, then waits for the effects before refilling the trap slot and advancing the turn. Retaliation uses the reacting ship's existing beam effect. Prevention of Hull damage, theft and production loss highlights the affected readout. A simultaneous lethal exchange remains a draw and skips the refill. Leaving the battle frees the presentation with its scene. Existing restart and settled checkpoint behavior still applies.

Played cards and trap reveals use separate presentation lanes sized for the enlarged trap face. The shockwave starts at the armed slot, and the card back enters its own lane before flipping. The played card stays readable through the reveal. When the available width only fits one lane, the trap and played card take turns in it.

## Card wording

The face tries natural wording first, followed by compact wording with full terms where they fit and the shortest version where they are needed. It measures the bundled font with the same width, wrapping and line spacing as the card label. A 198 × 294 card keeps its 170 px, 16 px description area and the existing landscape touch footer.

- Reactive Armor now says “If still below half Hull” after repair and Shield gain. Laser Burst checks for no enemy Shields after the first hit.
- Card faces and upgrade details distinguish damage from Shield removal, Hull damage from Shield-first damage, and a resource drain from theft of up to a stated amount.
- Seek identifies the refill for the played card. Inspection and Game Reference explain eligibility, rarity, and the fallback to an ordinary draw.
- The Energy-search card is now **Capacitor Search**. Its resource path and save identity are unchanged. The discount card keeps **Capacitor Routing**.

The layout audit shapes all 172 identities, their supported upgrades, and storm-amplified previews, for 1,000 variants. It reports the measured height, available height, and whether compact wording was necessary at each of the five requested widths. At 1,280 px, 228 variants across 38 identities use the fallback. Examples include Targeted Infiltration with its Reactor comparison and multiple outcomes, Shield Collapse with its original threshold, probability and backlash, and Assault Preparation with the damage bonus, expiry and typed refill. Compact faces may keep comparison symbols or concise expiry phrasing. Full descriptions are available in inspection.

The original 2,220 combat parity hashes are unchanged. They include two historical text fields. `tests/card_effect_baseline_copy.json` supplies the exact old strings for changed rows so that the original hashes still verify the live combat, AI, forecast and RNG fields. The wording and layout tests cover current text separately.

## Combat effect drawers

Both resource handles open the same two scrollable sections. Active card effects come from the battle ledger, armed trap record, scan and jam state. Rows show charges or the turn boundary that applies. Enemy trap details stay private, and scans display only the legitimately revealed card. Resource Overdrive remains at the top of the player drawer when available.

Other effects include weather timing, allied support, preparation, beam charging and disruption, EMP restrictions and Systems Failure. Known starting grants, penalties and production changes use **Applied**. Expedition entry stores this display information alongside the prepared stats and reconstructs it from the entry checkpoint. The existing bonus ledger combines some PoI rewards and penalties by attribute. Those rows show the applied adjustment under its aggregate source because the ledger has no individual source names. Base profile and general difficulty scaling are already shown in the ship’s current stats. There is no separate provenance for every historical source of those values.

## Godot captures

| View | Capture |
| --- | --- |
| Ordinary cards and traps from all three families | [Card faces](combat_presentation/trap-hand-1280.webp) |
| Same hand rendered with the previous and current effect copy | [Before](combat_presentation/combat-copy-before.webp) · [After](combat_presentation/combat-copy-after.webp) |
| Purple player back and larger unknown enemy back | [Player armed](combat_presentation/trap-armed-1280.webp) · [Enemy armed](combat_presentation/trap-enemy-armed-1280.webp) |
| Shockwaves from the two armed slots | [Player shockwave](combat_presentation/trap-player-1280-shockwave.webp) · [Enemy shockwave](combat_presentation/trap-enemy-1280-shockwave.webp) |
| Confirmed faces and pre-impact Shield restoration | [Player reveal at 686 × 384](combat_presentation/trap-player-686-revealed.webp) · [Enemy reveal](combat_presentation/trap-enemy-1280-revealed.webp) · [Shield gain](combat_presentation/trap-enemy-1280-shield-restored.webp) |
| Applied bonuses and active card effects | [Player drawer](combat_presentation/persistent-effects-cost-1280.webp) · [Enemy drawer at 686 × 384](combat_presentation/persistent-effects-debuff-compact.webp) |
