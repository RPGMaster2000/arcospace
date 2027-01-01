# Starfront strategic play and economy · iteration 4

[Public Siege A](A.md) · [Experimental Hull B](B.md) · [Matched comparisons](comparison.md) · [All space cards](cards.csv)

**Keep Siege public pending playtests. Take Hull 36 and a 34-Hull midpoint into the next test.** On the same 350 Titania scenarios, Siege reached FTL 276 times and Hull 36 reached it 240 times. The gap to the next ship, Endeavour, shrank from 21.7 to 11.4 percentage points. Hull 36 still led overall. It trailed Endeavour under the guard pilot (88% versus 92%). In these simulations, the deck accounts for most of the change.

This is an offline System 1 experiment at main `3778265a88fa2be19d8cb10e2f970ec876f4c6ad`. No gameplay data, progression, saves, developer settings or visuals change. It extends the [combat depth study](../combat-depth.md) and [salvage review](../salvage-economy.md) under [opening relief](../opening-relief.md). The earlier boss-entry endpoint and individual battle results answer different questions.

## Decisions for the next build

1. **Keep the Hull trade visible.** A → B was −10.3 percentage points (approximate 95% interval −15.2 to −5.4). Switching decks at 40 Hull gave −11.4 points. Within Hull Doctrine, 40 → 36 gave +1.1 points [−1.7, +4.0]. That small reversal could be sampling noise or a policy threshold. Dropping to 32 cost another 11.7 points from 36, bringing completion to 56.9%. Test 34 on new seeds and check low-Hull decisions under pressure before setting a target. Smaller capacity also changes repair targets, disruption exposure and the below-half repair threshold.
2. **Test Hull Reclamation separately.** B spent 3,838 Hull in 1,089 space battles. Reactor Overload saw 895 plays and Bulkhead Reconstruction 707. Hull Reclamation saw only 86 despite 164 grid upgrade selections. The upgrade heuristic favors its category more than the combat scorer values the exchange. Compare the current 3 Hull for 5 Materials with 2 for 5, keeping Crew cost and upgrade increments fixed. Check whether it becomes a useful way to fund repairs or an automatic exchange. Track the spent Hull and ending Materials as well as FTL. The cost change is a proposal.
3. **Give defense a reason to matter.** In A no Homeworld fell and integrity never dropped below 50. Under the counter budget, deploying portable gear versus holding it changed nine failures to successes and nine successes to failures, while adding 3.9 integrity on average. Buying the gear versus skipping those purchases cost 4.0 FTL points [−7.2, −0.9] but preserved 4.2 integrity. Try a 3-Salvage bounty on the first two turret missile kills, then independently test Ion range 14 → 18. The first rewards successful placement but can favor already strong routes. The second risks reducing timing decisions. Of 439 Ion charges bought or found in A, 188 remained unused. Tests should allow mid-leg stops before changing range.
4. **Preserve repair choices while testing the weaker alternatives.** Field repairs give two Hull per Salvage, station repairs one, plating one per two above capacity. Repair-first led A at 56.4%, with 39.5% for reserve. In the matched repair budget, allowing plating improved FTL by 2.4 points [0.3, 4.5]. In the investment budget, spending grid upgrade entitlements gave +1.7 points [−1.0, 4.3]. Only 156 of 347 market acquisitions saw space play. Test one guaranteed eligible acquired-card draw by turn 4 against existing weights. Check signature access, upgrade competition and whether the draw crowds out a needed repair. No individual purchase looks mandatory. Selection and short exposure prevent calling unused cards worthless.
5. **Test resource conversion before ship buffs.** In A, engine pilots ended contacts with 17.8/31.6/17.8 Materials/Energy/Crew on average and reached FTL 29.0% of the time. Guards retained 8.7/19.4/14.6 and reached 64.3%. Try halving the pilot's marginal supply weight above 12 in a family, then compare spending and lethal opportunities. Test Ganymede (8% engine, 50% guard), Orion (4% beginner, 54% adaptive) and Callisto (10% Home defense, 51.4% liberation) before changing enemy AI. The studies do not identify a specific AI defect.

## Why the endpoint matters

A reached FTL in 977/2,100 expeditions (46.5%), B in 941/2,100 (44.8%). A recorded 1,331 mothership victories, **354 of which did not reach FTL**. Command Collapse still leaves fighters and missiles. Stopping at the boss would materially overstate completion. Death also truncates time, spending and incoming damage. High terminal integrity in a fast-loss group is weak evidence of good defense.

In A, liberation-first (55.2%) and mixed (54.8%) led rush (36.4%). Liberation generated 94.7 Salvage per run versus 17.6 on rush and took 31.6 strategic seconds versus 16.3. Income includes secured rewards and the extra play available to survivors. The route contrast bundles those effects with ground success, skill access, contact orders and encounter difficulty. A won 784 of 1,123 assaults. Guard led the aggregate, but adaptive led on Orion and Callisto. Repair-first led five ships, while Endeavour did best with adaptive spending. Compare the per-ship tables before using fleet averages.

## Design and verification

- Study version 4.1. Fresh normal skill-grid Defense, no developer flags. [StudyState](../../../tools/strategy/study.gd) substitutes a detached copy of [the #379 profile](../../../ships/experimental/titania.tres) before initialization only for experimental Titania. Its starting discipline remains Titania. The three private cards use production payments and ground equivalents. A uses the public resource. The harness asserts starting deck, signature, base stats and entry profile, tracks upgrades and verifies the battle pool against current equipment. Materials production stays 3.
- Seed 78101 was held out for validation. A preliminary 210-row sweep checked all tactical and route combinations. The final validation runs 42 rows per main arm on that same map. Scored seeds are 81250–81299 inclusive, distinct from the opening probe and validation seeds, spanning seven layout archetypes. The same 50 maps are reused for the exploratory follow-ups. No holdout claim is made for tuning after observing them.
- Every map runs six ships × seven tactics per main arm. With zero-based indices in the order below, route is `(seed + tactic) % 5` and budget is `(floor(seed / 5) + 2*tactic) % 5`. Each ship sees each tactic/route/budget triple twice on different maps. That gives 2,100 rows per arm and 350 paired Titania observations. A and B run independently. All 1,750 control rows matched exactly after removing the arm label. The report rejects missing, duplicate, mismatched and invalid rows. The seed fixes initial opponent generation and deployment. Comparisons check the opponent roster. Contact selection and development can diverge after decisions.
- The [shared combat harness](../../../tests/six_ship_gameplay_simulation.gd) seeds by `101*sector_seed + encounter_index` with its existing separate streams for hands, drive, modifiers and AI. Planetary Assault uses the post's deck and seed. The beginner uses a separate stream seeded by sector XOR 919. Policies see the current hand, public target, revealed tactical options and active modifier. They score simulated effects on detached copies. Live payment, resolution, jams, traps, EMP disruption, turret fire and enemy AI remain authoritative. EMP resolves as a Starfront recovery with the actual reward restrictions. On ground the existing lane harness uses the real shared supplies, local Health, volleys and substitutions with opening relief and collapse flags.
- Only `can_jump()` counts as success. The loop records real battles and assaults, follows player paths and fuel segments, handles interruption, forced contacts, remaining waves and missile interceptions, and sums elapsed defense events. Strategic operations use the state's activity clock. Bounds are 120 map decisions, 100 rounds, 100 actions per space turn and the inherited eight ground orders per turn. Limits count as non-completions. A had four round limits and B two. Hull+ includes systems losses with surviving Hull. Card counts use display names pooled over upgrade levels. Income is reconstructed from all debits plus the terminal balance, including late rewards.
- Follow-ups add 2,380 runs. C and E repeat all 350 Titania cases at 40 and 32 Hull. D, F, G and H each repeat 420 relevant A cases with the single policy change described in [comparison](comparison.md). Total scored runs are 6,580. Differences use matched FTL indicators, with approximate 95% intervals from seed-clustered standard errors. Intervals describe sampled map variation under these policies. Small subgroups, multiple comparisons, seed-dependent budgets and only two maps per exact combination limit inference. Strategy rankings are descriptive. Paired interventions estimate effects within this simulator, including later changes of path.

## Policy definitions

[Combat pilot weights](../../../tools/strategy/pilot.gd) and [purchase and skill rules](../../../tools/strategy/economy.gd) are the versioned configuration. Order matters.

| Tactical policy | Space priorities | Ground |
| --- | --- | --- |
| burn | Offense, rapid spending and finishing damage. Delay EMP when damage looks viable. | Focus |
| emp | Preserve shields, sustain charge, fire immediately when ready. | Pair |
| guard | Repair, traps, defense allocation and safe EMP. | Support damaged lanes |
| engine | Production, efficient gains, reserve three before spending freely. | Spread |
| combo | Extra actions, playable follow-ups and hand tactics, keep a reserve. | Pair |
| adaptive | Switch allocation for low supplies, threats and finishers. | Pair |
| beginner | Balanced draws, noisy scores, first available discard, expensive upgrades, late EMP. | Spread |

Routes are **rush** (boss when available), **home** (prioritize nearby missiles and threats to home through four resolutions), **liberate** (up to two assaults), **explore** (up to three discoveries), **mixed** (up to one of each when near, plus close contacts). Urgency overrides optional detours. Budget trips can interrupt routes, with at most two dockings. Outbound travel counts time spent heading to the station, including interrupted attempts. It is not incremental time relative to an optimal path.

| Budget | Field target | Minimum Salvage for trip | Priorities |
| --- | --- | --- | --- |
| repair | 100% | 12 | Permanent repairs, plating, shield preparation |
| invest | 55% | 10 | Research SP, Black Market, Random Arsenal, upgrades |
| counter | 60% | 8 | Kinetic turret, Disruption and Ion, then repairs |
| reserve | 48% | 35 | Hold 12 if above 10 Hull, repair and buy supplies |
| adaptive | 85% | 16 | Repair, research, slow hostiles and adjust to integrity |

The first investment or counter choice rotates by seed and visit. Real service quotes, revision checks, caps, merchant stock, supply selection and skill eligibility govern purchases. Legacy production and legacy card services are hidden on the grid. Strategic PoIs can grant items without purchase, including decoys. Turrets go on approaches to home. Ion targets the first legal moving hostile, Disruption fires when available, and decoys require an attractable unit. Uses and unused totals include free finds. Shields are counted in points, turrets in placements, pulses in activations. Grid upgrades include earned and purchased entitlements. A dash means no separate use attribution.

## Reproduce

From the repository root with the Godot 4.7.2 standard editor executable on PATH as `godot` and Python 3.10+ (standard library only), run in order.

```sh
godot --headless --path . --editor --import
godot --headless --path . --script res://tests/strategy_study_test.gd
godot --headless --path . --script res://tests/combat_audit_parity_test.gd
python tools/strategy/run.py --godot godot --validate
python tools/strategy/run.py --godot godot --arms AB
python tools/strategy/run.py --godot godot --arms CDEFGH
python tools/strategy/report.py
```

Use a debug-capable editor for GDScript assertions. Check for the strategy success marker and zero script errors. Do not use Python optimization flags. `--workers 1` reduces memory use. Raw JSONL and logs go under `.godot/strategy4`. The report regenerates both arm tables, the comparison and card CSV. Rows include policy keys, contact order, outcomes, resources, ground results, purchases, deployment and unused inventory. Only compact reports are tracked.

## Limits and player checks

The route policies act at decision boundaries and do not continuously replan, stop mid-leg for Ion, or optimize every merchant offer, swap, trap or lane. They accept contacts and omit manual withdrawals. Equipment follows default auto-equip. Card draws can miss hand replacements in the audit counters. Different lane priorities and forced-contact responses accompany tactical changes. A pilot that chooses a weak allocation or undervalues an effect can make the card or ship look weak. There is no modeled human reaction time, enjoyment, campaign carryover or actual device performance.

Use the following as reproducible starting situations in a seeded test build. The current developer toggle supplies 40 Hull and different opening rules. A direct 36-Hull human comparison needs an isolated build with normal opening relief.

- **81269, Titania, mixed and reserve.** Play aggressively, then repeat while saving Hull. In the simulation A secured FTL and B fell after the boss. Note the last safe opportunity to pay for Overload.
- **81253, Thunderbolt, mixed and counter.** Compare immediate deployment with holding gear. A turret killed a missile in the successful deployment run. Check whether the player can anticipate where to place it.
- **81251, Ganymede, liberation and counter.** Buying defenses lost the run despite a missile kill. Compare spending the same funds on repairs and watch the next hostile approach.
- **81259, Titania, home and repair.** Compare plating with saving the money. Record whether the plating decision and permanent Hull boundary are legible.
