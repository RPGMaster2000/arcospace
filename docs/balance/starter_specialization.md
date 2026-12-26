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
| Endeavour | Missile Team | Emergency Orders · 4 Crew | Deal 1 → 1 → 2 damage. Next Offense card costs 3 → 4 → 5 less. Play Again. |
| Endeavour | Structural Reinforcement | Contingency Screen · 5 Materials | Gain 3 Shields. Prevent up to 4 → 5 → 6 Hull damage from the first Hull hit next enemy turn. |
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
Emergency Orders gives those attacks a cheaper opening with a small shield-first
suppression hit while Contingency Screen provides a defensive choice beside Adaptive Maneuver. Thunderbolt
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
Durations, remaining activations, existing protections, prior damage and
offline systems influence the ordinary tactical score. An enemy restriction
can be valued using public information about the enemy, such as missing Hull
or currently installed Reactor. Existing modifier forecasts still determine
safety and guaranteed wins, using detached snapshots and independent replay
choices. [Effect timing and authoring contract](../card_effect_contract.md#phase-2a-persistent-effects)

### Rendered examples

- [Callisto's Energy discount and active-effect drawer at 1280 × 720](../images/persistent-effects/persistent-effects-cost-1280.webp)
- [Field Scrambler debuff in compact landscape at 686 × 384](../images/persistent-effects/persistent-effects-debuff-compact.webp)

### Paired balance audit

Godot 4.7.2 ran 2,160 battles, 180 per ship per deck version. Phase 1 and
Phase 2A used the same seed, ship-specific heuristic policy, and set of
opponents in each pair. The opponents were Marauder, Marauder Vanguard and
Sentinel Dreadnought. The six combat settings were neutral, Ion Storm, Solar
Flare, Nebula, Metal Storm and Psionic Storm. The audit exercised starting
decks with ordinary draw rules and a 100-round limit. It scored Hull and
Systems Failure outcomes. EMP escape, acquired cards, progression and human
play are outside this sample. Its win rates describe these AI policies and
opponents.

```sh
godot --headless --path . --script res://tests/persistent_balance_audit.gd -- /tmp/phase-2a.jsonl 10
```

All pairs below show Phase 1 → Phase 2A. Spending includes discounts.
Installed production is the sum of Synthesizer, Reactor and Quarters at
battle end. Temporary income is resolved separately.

| Ship | Win rate | Mean rounds | Plays / discards per match | Spent per match | Final installed production |
| --- | ---: | ---: | ---: | ---: | ---: |
| Endeavour | 54.4% → 51.7% | 26.6 → 25.5 | 30.5 / 1.05 → 30.7 / 0.77 | 185.6 → 180.1 | 6.9 → 6.4 |
| Thunderbolt | 35.6% → 35.6% | 14.9 → 15.1 | 16.5 / 0.21 → 18.5 / 0.32 | 105.3 → 114.0 | 7.9 → 8.2 |
| Titania | 39.4% → 41.7% | 31.4 → 35.4 | 33.9 / 0.07 → 38.0 / 0.50 | 217.1 → 235.6 | 10.1 → 9.7 |
| Ganymede | 41.1% → 39.4% | 23.3 → 22.6 | 27.5 / 0.21 → 25.8 / 0.12 | 162.2 → 150.6 | 8.1 → 7.7 |
| Callisto | 28.3% → 23.3% | 33.9 → 29.3 | 38.0 / 0.68 → 34.8 / 0.51 | 223.7 → 200.9 | 9.6 → 9.7 |
| Orion | 39.4% → 37.2% | 17.3 → 16.5 | 18.9 / 0.34 → 18.3 / 0.31 | 121.4 → 116.0 | 7.3 → 7.2 |

Hull wins moved from 395 to 380 and Systems Failure wins from 34 to 32.
Hull losses moved from 560 to 582, Systems Failure losses from 36 to 38,
and round-limit cases from 55 to 48. Reserve accumulation can fund later
plays under the existing Hull and Systems Failure victory rules. Win rates
by rank were 85.6% → 80.0% against the regular enemy, 25.6% → 28.1%
against the elite, and 8.1% → 6.4% against the boss. Neutral battles were
40.0% → 39.4%, with gains in Ion Storm and Nebula and the largest
declines in Metal and Psionic storms.

| Ship | Status applications | Replaced / declined | Expired wholly unused | Unused at battle end | Longest action chain |
| --- | ---: | ---: | ---: | ---: | ---: |
| Endeavour | 438 | 1 / 0 | 228 | 3 | 5 → 6 |
| Thunderbolt | 453 | 7 / 0 | 215 | 22 | 4 → 5 |
| Titania | 222 | 0 / 0 | 217 | 1 | 4 → 4 |
| Ganymede | 325 | 0 / 0 | 0 | 5 | 5 → 4 |
| Callisto | 535 | 24 / 0 | 189 | 9 | 4 → 7 |
| Orion | 266 | 0 / 0 | 120 | 2 | 4 → 5 |

Each of the 13 new cards was played at least 107 times. Automated Turret
was played 172 times and resolved 1,474 points of damage across Hull and
Shields. Mass Production was played 153 times. Titania's policy played
Revenge Shot 306 times and Armored Systems 222 times. Callisto played
Field Recalibration 269 times and Capacitor Routing 266 times. It had the
largest win-rate drop, while the other common indicators point to shorter
battles and lower total spending. Test Callisto's timing and Energy budget
with human players before adjusting the ship. The longest chain was seven
consecutive plays, including its finishing action. Every match stayed within
the 100-action safety bound.

Two targeted adjustments came from the initial runs. Endeavour originally
lost Overloaded Warhead as well as Missile Team. Replacing Structural
Reinforcement with Contingency Screen kept a finishing attack in the pool.
With the same 180 scenario and seed pairs, the first Phase 2A build won 42.8% with 20
round-limit cases. The revised pool won 51.7% with eight. Titania's first
policy spent 242 actions on Armored Systems and 232 protections expired
unused. Reducing the AI's guard value when all installations are online
cut these plays to 222 and expirations to 217. Against these opponents,
production protection remains a niche play. Focused combat cases verify its
value against actual sabotage and show that subsequent hits and repairs can
resolve after a charge is spent.

### Phase 2B follow-up

Use the secondary tags to target utility without changing Power Allocation.
Compare Callisto against additional shield-heavy and shield-disabling
opponents and Titania against production-focused enemies. Track failed
qualifying actions by source when comparing marginal buff values, then use
human playtests to judge whether players can plan around an expiring effect.
Add more varied disruption within the existing action and turn boundaries.
Those boundaries leave room for future before-action and after-action
reactions once trap visibility and occupied hand slots are designed.

## Phase 3 — reactive combat

Each new expedition keeps 29 starter identities. Two existing slots per ship become Tier I traps. Power Allocation uses the normal Offense, Defense and Systems categories. Existing expeditions keep their original starter identities, upgrades and reward pool. In new expeditions, unowned traps can appear in the ordinary reward pool.

| Ship | Removed slots | New traps (printed cost, Base / I / II magnitude) | Reason |
|---|---|---|---|
| Endeavour | Shield Array, Hull Nanobots | Threat Response (5 Materials, 6 / 8 / 10)<br>Contingency Reserve (3 Energy, 8 / 10 / 12) | Retain Shield Plating and Hull Patch as immediate defenses. Add a pre-hit Shield response and discard recovery. |
| Thunderbolt | Shield Plating, Hull Nanobots | Retaliation Salvo (7 Materials, 7 / 9 / 11)<br>Pursuit Fire (5 Energy, 8 / 10 / 12) | Exchange two immediate defenses for retaliation and pressure against defensive plays. Shield Recharge remains available. |
| Titania | Shield Array, Missile Team | Reactive Plating (5 Materials, 8 / 10 / 12)<br>Emergency Reserve (4 Crew, 9 / 11 / 13) | Keep immediate Shield sources and Shield Breachers. Trade a second Shield builder and a generic missile attack for Hull protection and emergency Crew. |
| Ganymede | Missile Team, Shield Array | Salvage Crew (3 Crew, 10 / 12 / 14)<br>Reclamation Matrix (5 Materials, 10 / 12 / 14) | Trade a generic attack and overlapping Shield builder for industrial recovery. Fabrication Orders and Automated Turret remain. |
| Callisto | Shield Array, Hull Nanobots | Energy Absorption (4 Materials, 8 / 10 / 12)<br>Shield Reflection (5 Energy, 7 / 9 / 11) | Keep Shield Recharge, Hull Patch and Shield Relay. Reward holding Shields until the enemy actually hits. |
| Orion | Missile Team, Shield Array | Double Agent (4 Crew, 5 / 7 / 9)<br>Counterintelligence (4 Materials, 3 / 5 / 7) | Keep the signature, direct disruption and cheap attacks. Add counters to theft, drain and production cuts. |

Enemy pools use one reaction matching the strongest family preference. An eligible ordinary card of the same family gives up its slot. Signature and higher-tier cards are preserved.

### Paired combat study

Run `godot --headless --path . --script res://tests/trap_balance_audit.gd -- /tmp/traps.jsonl 10`. The two builds share seeds 1–10, all six ships, three opponents (Marauder, Hollow Choir and Sentinel Dreadnought), and three environments (clear, Solar Flare and Nebula). Both use the same tactical policies, unupgraded starters and EMP when available. Each build has 540 battles. A successful EMP counts as a win here.

| Ship | Previous wins / 90 | Trap wins / 90 | Previous mean rounds | Trap mean rounds |
|---|---:|---:|---:|---:|
| Endeavour | 82 | 72 | 15.0 | 15.2 |
| Thunderbolt | 66 | 62 | 10.6 | 10.3 |
| Titania | 82 | 82 | 16.7 | 17.6 |
| Ganymede | 68 | 54 | 14.3 | 14.0 |
| Callisto | 67 | 56 | 15.7 | 14.9 |
| Orion | 67 | 64 | 13.4 | 14.5 |
| All ships | 432 / 540 | 390 / 540 | 14.3 | 14.4 |

| Outcome | Previous | Trap decks |
|---|---:|---:|
| emp escape | 282 | 262 |
| loss hull | 108 | 149 |
| loss systems | 0 | 1 |
| win hull | 129 | 110 |
| win systems | 21 | 18 |

| Trap | Armed | Triggered | Disarmed | Still armed at end | Mean rounds to trigger | Paid | Realized |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| Threat Response | 49 | 40 | 1 | 8 | 0.7 | 245 | 240 |
| Contingency Reserve | 52 | 15 | 6 | 31 | 6.2 | 156 | 120 |
| Retaliation Salvo | 50 | 41 | 0 | 9 | 1.9 | 350 | 287 |
| Pursuit Fire | 162 | 113 | 0 | 49 | 2.0 | 810 | 901 |
| Reactive Plating | 54 | 42 | 0 | 12 | 1.7 | 270 | 237 |
| Emergency Reserve | 41 | 27 | 2 | 12 | 3.4 | 164 | 243 |
| Salvage Crew | 57 | 20 | 7 | 30 | 5.8 | 171 | 200 |
| Reclamation Matrix | 49 | 40 | 0 | 9 | 1.1 | 245 | 400 |
| Energy Absorption | 60 | 38 | 5 | 17 | 1.3 | 240 | 236 |
| Shield Reflection | 37 | 27 | 0 | 10 | 3.4 | 173 | 132 |
| Double Agent | 142 | 62 | 17 | 63 | 3.5 | 568 | 268 |
| Counterintelligence | 51 | 13 | 0 | 38 | 2.0 | 204 | 35 |

Players armed 590 traps and enemies armed 214. Across both sides, 478/804 fired, 38 were disarmed and 288 occupied their slot at the end. Mean time occupying a slot was 3.7 rounds. Reactive Plating prevented 0 otherwise lethal damage packets in the sample. The targeted lethal-hit regression exercises this boundary independently.

Paid totals count effective resource costs. Realized totals use the units of the individual reaction (damage, prevention, Shields, gained reserves or protected production). Double Agent counts Crew transferred and excludes the value of the blocked theft. These units have different tactical values.

In the initial countermeasure study, protection limited to production sabotage fired in 7 of 48 armings. Counterintelligence now covers direct resource drains with the same shared budget. Discard reactions also have long waits. Their lower arming costs reflect that risk. Compare these specialist cards against opponents that attack their triggering system before committing a hand slot.

These are automated matchups, with fixed decks and AI controlling both sides. A heuristic that values protection poorly can lose an action even when the trap later activates. Human testing should focus on whether a face-down threat changes the next play, whether it is worth spending a turn to disarm, and how easily players can inspect and remove an armed card on a phone.

[Unarmed hand](../images/traps/hand.webp) · [Armed slot on ultrawide](../images/traps/armed.webp) · [Reaction on compact landscape](../images/traps/revealed.webp)

## Phase 2B — hand tactics

Every starting pool retains 29 identities, its signature, both Phase 3 traps and the previous family counts. Existing expeditions retain their prior starter and reward pools. The enemy roster retains the merged Phase 3 pools.

| Ship | Card | Cost | Base / I / II | Prior slot |
|---|---|---|---|---|
| Endeavour | Adaptive Planning | 4 Crew | Replace a chosen hand card. +2 Materials. Play again (2 / 4 / 6) | Cargo Raid |
| Endeavour | Tactical Requisition | 4 Energy | Seek a Crew replacement. +3 Energy (3 / 5 / 7) | Plasma Strike |
| Thunderbolt | Assault Preparation | 5 Materials | Seek an Offense replacement. Next damaging card: +3 damage (3 / 5 / 7) | Shield Disruptor |
| Thunderbolt | Weapons Requisition | 4 Energy | Seek an Offense replacement. 5 damage (5 / 7 / 9) | Plasma Strike |
| Titania | Damage Control Orders | 5 Materials | Seek a Repair replacement. +3 Hull (3 / 5 / 7) | Structural Reinforcement |
| Titania | Defensive Mobilization | 5 Materials | Seek a Defense replacement. +5 Shields (5 / 7 / 9) | Crew Capture |
| Ganymede | Industrial Requisition | 4 Materials | Seek a Systems replacement. +4 Energy (4 / 6 / 8) | Structural Reinforcement |
| Ganymede | Logistics Network | 4 Crew | Replace a chosen card with Materials. +3 Materials (3 / 5 / 7) | Cargo Raid |
| Callisto | Capacitor Routing | 2 Energy | Spend 5 Shields. Seek an Energy replacement. +3 Energy (3 / 5 / 7) | Plasma Strike |
| Callisto | Shield Frequency Scan | 4 Crew | Reveal one enemy card. +5 Shields (5 / 7 / 9) | Cargo Raid |
| Orion | Signal Intercept | 4 Energy | Reveal one enemy card. +2 Crew. Play again (2 / 4 / 6) | Plasma Strike |
| Orion | Communications Jam | 4 Crew | Jam one enemy card. +3 Shields (3 / 5 / 7) | Energy Siphon |
| Orion | Supply Embargo | 4 Materials | Enemy’s next play costs +2 (next turn) (2 / 3 / 4) | Shield Plating |
| Orion | Electronic Infiltration | 4 Crew | Replace one enemy card. +3 Energy (3 / 5 / 7) | Desperate Conversion |

**Endeavour.** Generalist replacements improve access to affordable choices and keep the ship’s signature plus its direct defense and attack staples.

**Thunderbolt.** Weapons Requisition retains immediate damage. Assault Preparation trades simple Shield removal for a planned follow-up.

**Titania.** Direct Hull repair and new defensive draws retain the defensive role while keeping the existing reactive traps.

**Ganymede.** The new commands provide access to Systems and Materials while leaving permanent production upgrades in the deck.

**Callisto.** Capacitor Routing spends Shields for an Energy option. Shield Frequency Scan gives new value to a defensive turn.

**Orion.** Preserves Torpedo Salvo, Phase Lance and the signature. Four commands trade generic effects for information and controlled interference.

[Card selection at 1280 × 720](../images/hand-tactics/desktop-selection.webp) · [Scanned and jammed card at 686 × 384](../images/hand-tactics/compact-intel.webp)

### Paired combat study

Run `godot --headless --path . --script res://tests/hand_tactics_audit.gd -- /tmp/tactical-study.jsonl 10`. This study replays all six ships against the Marauder, Hollow Choir and Sentinel Dreadnought in clear space, Solar Flare and Nebula. Each deck configuration runs 540 battles with the same seeds, policies and enemy decks. The baseline reproduces all 540 Phase 3 outcomes and durations.

| Outcome | Phase 3 | Phase 2B |
|---|---:|---:|
| Hull victory | 110 | 91 |
| Systems victory | 18 | 14 |
| EMP escape | 262 | 287 |
| Hull defeat | 149 | 148 |
| Systems defeat | 1 | 0 |
| Draw | 0 | 0 |
| Mean rounds | 14.43 | 14.87 |
| Maximum rounds | 37 | 37 |

| Ship | Phase 3 wins including EMP / 90 | Phase 2B wins including EMP / 90 |
|---|---:|---:|
| Endeavour | 72 | 69 |
| Thunderbolt | 62 | 64 |
| Titania | 82 | 86 |
| Ganymede | 54 | 52 |
| Callisto | 56 | 63 |
| Orion | 64 | 58 |
| Total | 390 / 540 (72.2%) | 392 / 540 (72.6%) |

The new cards cost 3,083 effective resource points across the sample. All 359 seeks found the requested group. Of 124 chosen replacements, 103 produced a card that met immediate payment and combat requirements. The AI played Tactical Requisition most often (102 plays) and Weapons Requisition least often (5). The longest player action chain rose from four to five actions. Trap activations fell from 478/804 (59.5%) to 452/785 (57.6%) while mean slot occupancy increased from 3.73 to 4.19 rounds.

The first version required a scan for both hostile hand effects. It yielded one jam and one forced enemy replacement across 540 battles. Giving those commands a random eligible target when no scan is present raised them to 36 jams and 24 forced replacements. Three of the 60 used a live scan. The AI took 156 scans, and taxes consumed on payment represented 36 points of surcharge. No simulated victim chose to discard its jammed card. Automated value for advance knowledge remains limited to the explicit follow-up commands, so the small overlap between scans and targeted disruption deserves manual playtesting.

No card selects a whole hand or exposes an armed trap. The design uses one announced scan, at most one jam on a victim, and one qualifying taxed play. It leaves out free-action searches that could repeat indefinitely and targeted removal without a scan.

Combined automated success is roughly level, with more EMP escapes and fewer conventional wins. Callisto improved. Ganymede and Orion still warrant human playtesting, including whether Orion can use the revealed threat to choose between attack, defense and disruption. Test Weapons Requisition against Shields and check the opportunity cost of a long-held discard trap or Counterintelligence. The study uses unupgraded starters and AI on both sides. Desktop and compact landscape rendering and input were exercised. Physical Android testing remains outstanding.
