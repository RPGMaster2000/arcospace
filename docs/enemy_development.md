# Enemy progression and major boons

The player skill grid, card acquisition, trade prices and upgrade rewards are unchanged. Enemy development reads the system, enemy rank and profile, faction doctrine, and authored deployment. The existing environmental, pressure and fleet preparation systems still own their respective modifiers.

## Enemy development

The previous live resource applied Hull +3, Shields +2 and +1 in each reserve every two systems, starting at System 3. It also added one point to **each** production system every four systems. The new cumulative table adds a **total production budget**. Encounter rank determines deck development and upgrades independently of that budget.

| System | Hull | Shields | Each reserve, proposed → tuned | Production points | Upgrades proposed S/E/B | Upgrades tuned S/E/B | Standard Tier I/II/III |
|---|---:|---:|---:|---:|---|---|---|
| 1 | 0 | 0 | 0 | 0 | 0/4/8 | 0/3/6 | 90/10/0% |
| 2 | 3 | 3 | 2 | 1 | 6/10/16 | 3/7/10 | 85/15/0% |
| 3 | 6 | 5 | 4 | 2 | 12/18/24 | 6/11/16 | 75/25/0% |
| 4 | 9 | 7 | 6 | 3 | 20/26/34 | 10/15/22 | 65/30/5% |
| 5 | 12 | 9 | 8 → 7 | 4 | 28/36/44 | 15/21/28 | 60/30/10% |
| 6 | 15 | 11 | 10 → 8 | 5 | 36/46/54 | 20/28/36 | 55/35/10% |
| 7 | 18 | 13 | 12 → 9 | 6 | 44/54/62 | 26/35/44 | 50/35/15% |
| 8 | 21 | 15 | 14 → 10 | 7 | 52/62/70 | 32/42/52 | 45/40/15% |

Tuning lives in [Enemy Development Rules](../scripts/expedition/enemy_development_rules.gd) and its [Godot resource](../resources/enemy_development.tres). Each of the next four systems adds +2 Hull, +1 Shield, +1 in each reserve, +1 production point and up to three card levels. Development caps at that extension. Elites develop decks one stage ahead and bosses two stages ahead. Both use the next row of draw rates, with the original round gates, Temporal Rift modifiers and missing-tier fallback.

Production follows actual deck demand, faction or doctrine affinities, the profile's family weights and diminishing returns from existing output. Individual profiles can specify a preferred order. Bastion Frigate favors Energy even under an Iron doctrine focused on Materials. AXIOM Scout, Choir Guardian and Clan War Barge also declare role-specific preferences. The authored ship and card resources stay immutable.

System 1 standard encounters use their authored cards and existing basic traps. Later stages replace identities within the same family, protecting cheap Tier I cards, Hull recovery and offensive representation. Doctrine-specific persistent effects, tactical cards and traps enter in stages. Tier III threats enter the candidate list at effective development stage 5. Each level spends one entitlement. The priority uses profile preferences, doctrine cards and operations, affordability, and a small seeded variation. An identity's capacity comes from its actual base resource and upgrade definitions.

The deployment system projects the Starfront role, formation reserves and strategic support first. The new development record applies once to that base. Existing Starfront rarity tables remain in the legacy deployment path. Convoy punitive fleets receive a committed development record when the convoy is generated. Warzone applies committed fleet preparation after enemy development. Exploration pressure continues to add Hull and Shields as a separate strategic modifier. There is no dependency on the current player build or combat reserve.

## Doctrines

One doctrine per faction is chosen from an isolated seed stream and saved as a stable ID. The [definitions](../scripts/expedition/faction_doctrines.gd) hold family and effect priorities, candidate identities per stage, tactical weights and once-per-battle passives.

| Faction | Doctrine | Representative development | Preferred passives |
|---|---|---|---|
| Iron Directorate | Siege Warfare | Siege Driver, Antimatter Lance, Siege Assembly | War Industry, Improvised Ordnance |
| Iron Directorate | Armored Counterfire | Reactive Armor, Shield Capacitor, Shield Reflection | Counterfire Protocol, Improvised Ordnance |
| Iron Directorate | Industrial Supremacy | Reactive Foundry, Automated Assembly Line, Industrial Supremacy | War Industry, Counterfire Protocol |
| AXIOM Collective | Systems Sabotage | Reactor Interference, Supply Embargo, Total Infiltration | Network Interference, Improvised Ordnance |
| AXIOM Collective | Precision Warfare | Phase Lance, Execution Beam, Overload Sequence | Predatory Instinct, Improvised Ordnance |
| AXIOM Collective | Predictive Intelligence | Shield Frequency Scan, Signal Intercept, Communications Jam | Predictive Analysis, Network Interference |
| Hollow Choir | Adaptive Regeneration | Structural Reclamation, Damage Control, Fortress Protocol | Adaptive Tissue, Improvised Ordnance |
| Hollow Choir | Predatory Assault | Breach Charge, Pursuit Fire, Siege Lance | Predatory Instinct, Adaptive Tissue |
| Hollow Choir | Parasitic Consumption | Salvage Cannibalization, Boarding Raid, Double Agent | Plunder, Adaptive Tissue |
| Scavenger Clans | Resource Theft | Cargo Raid, Power Siphon, Total Infiltration | Plunder, Improvised Ordnance |
| Scavenger Clans | Explosive Assault | Overloaded Warhead, Cataclysm Protocol, Retaliation Salvo | Improvised Ordnance, Counterfire Protocol |
| Scavenger Clans | Salvage Economy | Salvage Strike, Industrial Conversion, Salvage Blitz | War Industry, Improvised Ordnance |

Passives reuse the same combat-local consumption records as player skills. Counterfire adds 3 damage to the first damaging trap retaliation. War Industry grants 4 Materials on the first successful production increase. Network Interference adds 3 damage on the first actual enemy production reduction. Predictive Analysis grants 4 Energy on the first successful scan. Adaptive Tissue repairs 5 Hull on the first surviving hit that crosses below half capacity. Predatory Instinct adds 3 damage to the first card attack with penetration or an exposed Hull. Plunder grants 3 Crew on the first actual theft. Improvised Ordnance adds 3 damage to the first damaging card. The authored two-effect packages are further limited by system and rank.

Enemy AI combines existing forecast and legal-action filters with reduced scoring variance, reduced value for already-abundant resources, and a bounded evaluation of up to three known follow-up attacks for each eligible current action. Uncertain actions and future draws are outside the search. Targeted interferences use the existing scan and hand-tactics API. Briefings show doctrine names and tendencies, and the enemy effect drawer shows public doctrine passives. Developer Test Launch offers doctrine, environment, system, rank and battle setup options. Its briefing can inspect the committed deck.

## Resource Overdrive

[Major Boons](../scripts/expedition/major_boons.gd) uses stable IDs and system-completion milestones. Resource Overdrive is the only defined reward. It is awarded as part of successful System 1 completion, alongside the existing system reward. Confirm a permanent link to Synthesizer/Materials, Reactor/Energy or Quarters/Crew. A pending assignment can be saved and must be completed before the next new ordinary battle.

Both modes cost **45** of the linked resource. Devastating Attack deals **40** Shield-first damage. Shield Surge restores **45** Shields. Activation pays immediately and ends the current ordinary player turn. The opponent takes its normal turn. After the following normal player turn's entry effects and income, the boon discharges. The player can take their ordinary action if the fight continues. Both modes share a cooldown of **10 completed player turns**, counting the turn on which the boon discharges. Play Again and enemy turns leave the counter alone. Charge and cooldown reset between battles.

The payment, mode and cooldown are owned by the battle state. The resolver uses shared damage, Hull protection, Shield absorption, restoration and eligible trap reactions. Attack bonuses tied to a card play, tax, Storm family multipliers and Nebula card misses are outside the boon contract. General Shield amplification and suppression apply to Shield Surge. A Solar Flare blocks Shield Surge activation. If Shields go offline after payment, the Surge releases for zero and the cooldown begins. Offensive Overdrive bypasses offline Shields for the duration of the exchange and restores the stored Shield values afterward. Ordinary Hull damage leaves charge intact. A defeated ship cannot discharge. Lethal trap retaliation remains part of the same exchange.

The charge checkpoint commits payment before cosmetics or enemy actions. Resuming that checkpoint completes the spent turn without charging again. A resolved release commits its ship snapshots, trap changes and cooldown before returning control. A save during the pre-impact animation restores the last authoritative checkpoint and replays the still-uncommitted exchange deterministically.

## Save compatibility

- Legacy expeditions retain their enemy rules and the developer-gated immediate Overdrive prototype.
- Existing skill-grid expeditions retain all encounters in the current system, including active battle checkpoints. Their next generated system uses the new development model. Existing grid runs past System 1 receive the linked-resource choice once, with an already committed battle allowed to finish first.
- New skill-grid runs persist their doctrine choices and development version from System 1. Each generated battle records stable card IDs and levels, committed stats, draw rates, passives, rank and the development seed. Store reload reconstructs the deck in a consistent identity order. Player deck, skill, economy and reward records retain their existing formats.
- Major Boon acquisition stores ownership and pending assignment separately from battle-local charge and cooldown. Developer Test Launch uses the existing unsaved test flow.

## Balance validation

The initial paired pass ran **2,304 matches** across eight treatments. The tuned pass ran **864 matches** with matched encounter seeds across the previous enemy baseline, the tuned enemies, and the tuned enemies plus Overdrive. Both use all six starting ships, all 19 historical profiles, three ranks, several environmental combinations, and legal 0-, 4-, 10-, 20-, 40-, 60- and 96-node configurations. See the [audit driver](../tools/enemy_development_audit.gd). The earlier [player progression report](expedition_skill_balance.md) remains useful for interpreting the number of earned upgrades.

| Treatment, 288 encounters each | Player wins | EMP escapes | Defeats | Draws / round limits | Mean / median rounds | Enemy damage per round |
|---|---:|---:|---:|---:|---:|---:|
| Previous enemies | 105 | 67 | 104 | 0 / 12 | 20.77 / 14 | 2.67 |
| Proposed values, full development | 44 | 46 | 194 | 1 / 3 | 15.33 / 11 | 4.38 |
| Tuned enemies | 43 | 49 | 192 | 0 / 4 | 17.04 / 12 | 4.12 |
| Tuned enemies with Overdrive | 66 | 47 | 172 | 0 / 3 | 16.86 / 12 | 4.04 |

In the initial treatments, stats lowered wins from 105 to 75. Applying card levels dropped the count to 41, and most later treatments remained in the mid-30s before Overdrive. The baseline uses the historical deck constructor, while early treatments use the new authored-pool construction. Those intermediate differences are directional. Lowering upgrade budgets and late reserve gains was the primary tuning response. Doctrine upgrade preferences were also adjusted to recognize the actual sabotage, theft, and penetration operations.

| Sample | Wins previous → tuned with boon | Mean rounds previous → tuned with boon |
|---|---:|---:|
| System 1 Standard, 24 matches | 9 → 10 | 19.08 → 19.79 |
| System 1 Elite, 24 matches | 4 → 4 | 13.83 → 13.17 |
| System 1 Boss, 24 matches | 4 → 2 | 25.71 → 21.88 |
| System 2, 36 matches | 12 → 9 | 22.75 → 24.50 |
| System 3, 36 matches | 10 → 6 | 22.72 → 17.56 |
| System 4, 36 matches | 12 → 6 | 23.25 → 17.08 |
| System 5, 36 matches | 18 → 8 | 15.75 → 11.67 |
| System 7, 36 matches | 16 → 6 | 19.86 → 13.39 |
| System 9, 36 matches | 20 → 15 | 22.78 → 14.17 |

Enemy turns with no affordable card fell from 338 to 158. Advanced draws rose from 561 to 818 and advanced plays from 330 to 574. The tuned run with Overdrive recorded 239 doctrine passive activations and 11 Systems Failure activations across both sides, compared with seven Systems Failure activations in the baseline. The raw report also records per-side production, spending, draw and affordability counters, traps, Hull recovery, Shield deltas and tactical commands.

The fixed-cost boon spent **5,175 resources** on 115 activations in 78 battles. It released 111 times, with 3,172 resolved damage and 1,308 restored Shields. The modeled policy passed on 21 available activation opportunities. In the 36 later-system Callisto fights, the matched boon treatment changed wins from **0 to 6** and average held Energy per sampled turn from **70.1 to 23.5**. Callisto spent 1,080 resources across 24 activations. The treatment supports surplus spending and still leaves significant difficulty. Later elites and bosses, especially with minimal exploration, need human route playtesting. The audit uses isolated matches and scripted policies. Strategic pressure, preparation and route pacing need end-to-end trials.

Run the study with Godot 4.7.2.

```sh
godot --headless --path . --script res://tools/enemy_development_audit.gd -- .godot/enemy-audit.json 2
godot --headless --path . --script res://tools/enemy_development_audit.gd -- .godot/enemy-audit-tuned.json 2 baseline,passives,overdrive
```

## Rendered validation

Windows Godot 4.7.2 rendered the native expedition UI and battle scenes on GL Compatibility and Mobile Vulkan. The sample uses Callisto, a seeded developed opponent and a funded power source to exercise the two modes. Captures include the actual controls and combat effect drawers.

- [Doctrine briefing](enemy_development_captures/03-doctrine-briefing.webp), [enemy passives](enemy_development_captures/04-enemy-passives.webp) and [developed card](enemy_development_captures/06-developed-card.webp)
- [Boon acquisition](enemy_development_captures/01-major-boon.webp) and [permanent resource selection](enemy_development_captures/02-reactor-selected.webp)
- [Ready control](enemy_development_captures/05-overdrive-ready.webp), [mode menu](enemy_development_captures/05b-overdrive-modes.webp), [charge](enemy_development_captures/07-charging.webp), [offensive discharge](enemy_development_captures/08-offensive-release.webp), [defensive surge](enemy_development_captures/10-defensive-release.webp) and [cooldown](enemy_development_captures/09-cooldown.webp)
- [686 × 384](enemy_development_captures/combat-686x384.webp), [960 × 540](enemy_development_captures/combat-960x540.webp), [1920 × 1080](enemy_development_captures/combat-1920x1080.webp) and [2560 × 1080](enemy_development_captures/combat-2560x1080.webp) alongside the 1280 × 720 main captures

The focused [enemy development](../tests/enemy_development_test.gd) and [Overdrive](../tests/resource_overdrive_test.gd) tests cover encounter and battle checkpoints, production and deck development, Warzone preparation stacking, saves, terminal outcomes and mode rules. The existing layout, transition, gameplay and release workflows remain in the regression matrix. Physical Android performance and whole-expedition human playtesting remain manual review items.
