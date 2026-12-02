# Starter specialization — Phase 1

18 new Tier I cards, three per ship. No new effect keys, hand rules, traps or turn timing. All previous card IDs and enemy pools are retained. Historical saves retain their old starting pool; new expeditions use these replacements. Numerical values are initial tuning, not measured balance results.

| Ship | Removed identity | New card | Cost | Base effect |
|---|---|---|---|---|
| endeavour | boarding party | Adaptive Maneuver | 5 crew | If your Shields are lower than enemy Shields, gain 7 Shields. Else deal 6 damage. |
| endeavour | supply diversion | Tactical Resupply | 4 crew | Gain 3 Materials and 3 Energy. Play again. |
| endeavour | salvage strike | Crossfeed | 5 materials | If Energy is lower than Crew, gain 6 Energy. Else gain 6 Crew. Play again. |
| thunderbolt | boarding party | Flanking Strike | 5 crew | Deal 3 Hull damage, bypassing Shields. Play again. |
| thunderbolt | supply diversion | Assault Orders | 6 crew | If enemy Shields are 5 or less, deal 9 damage. Else remove 10 Shields. |
| thunderbolt | shield collapse | Capacitor Breach | 7 energy | Deal 7 damage. If this hit breaks enemy Shields, gain 4 Energy. |
| titania | boarding party | Damage Control Drill | 4 crew | Below half Hull, restore 6 Hull. Else gain 5 Shields. |
| titania | salvage strike | Armor Conversion | 5 materials | Spend 3 Shields. Restore 6 Hull. |
| titania | overloaded warhead | Fortress Salvo | 7 materials | Below half Hull, deal 10 damage and restore 3 Hull. Else deal 7 damage and gain 4 Shields. |
| ganymede | boarding party | Fabrication Orders | 4 crew | Gain 5 Materials. Play again. |
| ganymede | salvage strike | Kinetic Salvage | 5 materials | Deal 6 damage. Gain Materials per Shield damage, up to 4. |
| ganymede | crew capture | Production Dividend | 6 materials | If Synthesizer is 3 or higher, gain 5 Energy and 4 Crew. Else Synthesizer +1. |
| callisto | boarding party | Shield Relay | 5 crew | Spend 3 Shields. Gain 6 Energy. Play again. |
| callisto | shield collapse | Shield Discharge | 4 energy | Spend 5 Shields. Deal 7 damage. |
| callisto | salvage strike | Shield Dividend Array | 5 materials | If your Shields exceed enemy Shields, deal 7 damage. Else gain 7 Shields. |
| orion | boarding party | Infiltration Strike | 4 crew | Deal 3 Hull damage, bypassing Shields. Steal up to 2 Energy. |
| orion | supply diversion | Supply Intercept | 4 crew | Steal up to 2 Materials and 2 Energy. Play again. |
| orion | system disruption | Targeted Infiltration | 9 crew | If enemy Reactor exceeds yours, reduce it by 1. Else steal up to 4 Energy and deal 3 damage. |

Phase 2: persistent modifiers, hand manipulation, card cost modifiers, scheduled effects and intelligence. Phase 3: armed-slot trap system. Run the existing full regression suite and paired balance studies before tuning. Existing motifs reused.

## Phase 2A — Persistent effects

New expeditions keep the 18 Phase 1 specializations and replace 13 remaining
generic starter slots. Each addition is Tier I with two upgrades. Costs below
are printed values at all three levels. Only new starting decks use these
slots. Prior expeditions retain their exact deck order and owned/upgraded
identities. The existing reward catalogue and enemy pools retain their prior
composition. Secondary tags appear in inspection and leave the primary Power
Allocation categories intact.

| Ship | Removed from starter pool | Card and cost | Base → Upgrade I → Upgrade II |
|---|---|---|---|
| Endeavour | Missile Team | Emergency Orders · 4 Crew | Next Offense card costs 3 → 4 → 5 less. Play Again. |
| Endeavour | Overloaded Warhead | Contingency Screen · 5 Materials | Gain 3 Shields. Prevent up to 4 → 5 → 6 Hull damage from the first Hull hit next enemy turn. |
| Thunderbolt | Missile Team | Target Lock · 4 Crew | Next damaging card gains 4 → 5 → 6 damage. Play Again. |
| Thunderbolt | Shield Exchange | Flanking Orders · 4 Energy | Next eligible damaging card gains 25 → 35 → 45 percentage points of Shield penetration. Play Again. |
| Thunderbolt | Cargo Raid | Incendiary Breach · 7 Energy | Deal 4 → 5 → 6 damage with 50% Shield penetration. Block the first enemy Hull repair next turn. |
| Titania | Desperate Conversion | Armored Systems · 5 Materials | Gain 3 Shields. Prevent up to 2 → 3 → 4 production loss from the first sabotage card next enemy turn. |
| Titania | Laser Burst | Revenge Shot · 5 Energy | Deal 4 damage, plus one per Hull lost to enemy fire last turn, capped at 4 → 6 → 8 bonus damage. |
| Ganymede | Supply Diversion | Mass Production · 5 Crew | Gain +2 Synthesizer income for 2 cycles → +2 for 3 → +3 for 3. |
| Ganymede | Overloaded Warhead | Automated Turret · 7 Materials | Deal 3 → 4 → 5 damage after production on each of the next 3 turns. |
| Callisto | Structural Reinforcement | Field Recalibration · 4 Materials | Next Shield restoration gains 5 → 6 → 7 extra Shields. Play Again. |
| Callisto | Supply Diversion | Capacitor Routing · 4 Crew | Next Energy card costs 2 → 3 → 4 less. Play Again. |
| Orion | Cargo Raid | Reactor Blackout · 5 Crew | Steal up to 2 Energy. Remove up to 2 → 3 → 4 Energy from the enemy's next Reactor income. |
| Orion | Shield Breachers | Field Scrambler · 5 Energy | Remove 4 enemy Shields. Reduce the first Shield restoration next enemy turn by up to 4 → 6 → 8. |

Endeavour already has heavy attacks in Torpedo Salvo and Missile Barrage.
Emergency Orders gives those attacks a cheaper opening while Contingency
Screen provides a defensive choice beside Adaptive Maneuver. Thunderbolt
trades a flat attack, a Shield swap and generic raiding for attack chaining
and recovery suppression. Titania keeps its plating and repair staples.
Revenge Shot rewards accepting a measured Hull loss, while Armored Systems
answers production attacks. Ganymede trades a burst of resources and damage
for predictable industrial output. Callisto trades more generic plating and
resource exchange for field restoration and Energy sequencing. Orion keeps
its Phase 1 boarding and infiltration tools, using specific income and Shield
restriction windows to exploit enemy vulnerabilities.

Preparation effects are available on the current action chain through the
end of the next own turn. Thunderbolt can combine Target Lock and Flanking
Orders with a non-piercing Capacitor Breach to amplify one hit. Callisto can
pair Capacitor Routing with Shield Recharge and use Field Recalibration
for a stronger return. Ganymede can fund Automated Turret from Mass
Production. Titania's retaliation counts actual Hull loss after Shields and
prevention. Full prevention can weaken Revenge Shot, so the two tactics have
different favorable situations.

AI compares the marginal value of new effects over the public active ledgers.
It checks its own remaining hand and near-term production for qualifiers.
Cooldowns, remaining activations, existing protections, prior damage and
offline systems influence the ordinary tactical score. An enemy restriction
can be valued using public information about the enemy, such as missing Hull
or currently installed Reactor. Existing modifier forecasts still determine
safety and guaranteed wins, using detached snapshots and independent replay
choices. [Effect timing and authoring contract](../card_effect_contract.md#phase-2a-persistent-effects)

### Rendered examples

- [Callisto's Energy discount and active-effect drawer at 1280 × 720](../images/persistent-effects/persistent-effects-cost-1280.webp)
- [Field Scrambler debuff in compact landscape at 686 × 384](../images/persistent-effects/persistent-effects-debuff-compact.webp)
