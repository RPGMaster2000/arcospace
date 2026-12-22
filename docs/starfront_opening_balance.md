# Starfront opening balance study

Baseline `23c078d0870823b409d5403cf7be7b46adf7ea4c` (main, PR #319), Godot 4.7.2. The opening system is tested with the shipping Starfront rules and modern skill grid, without Developer Testing modifiers. The only retained balance change is the capped starting mothership statistics on newly committed enemy-development records. Existing saved encounters keep their recorded statistics.

## Method

`tests/starfront_opening_balance.gd` reuses the swept strategic clock, route planner, committed PoI and reward transactions, skill purchases and existing `six_ship_gameplay_simulation.gd` combat AI. Its full matrix contains 240 routes per revision. Thunderbolt (offensive), Titania (durable) and Ganymede (resource-oriented) each use all sixteen seeds: 1, 2, 5, 7, 9, 12, 16, 19, 23, 26, 31, 35, 38, 42, 67, 85. Endeavour, Callisto and Orion use 5, 19, 35, 67 for a six-ship sanity check. These cover conventional, crowded, unstable, asymmetric and storm-dominated layouts. Strategic speed is shared in the opening; ship differences are combat and economic characteristics.

- Rush targets the mothership immediately, handling incidental interceptions.
- Defensive targets nearby live fighters or missiles until four interventions or 36 strategic seconds, then the mothership.
- Liberation visits both occupied worlds in nearest-route order before the mothership.
- Mixed makes one threat intervention and selects one legal useful nearby PoI before the mothership.

Earlier space combats in **all route probes** assume victory with 15% maximum Hull attrition. Ground assaults assume victory with no ship Hull loss. These are optimistic route and readiness probes, not measured campaign completions. All routes can spend earned salvage on legal field repairs and purchase reachable skill nodes and card upgrades. The diagnostic stops the route at actual mothership contact and simulates its prepared battle separately using identical battle seeds (`37 * sector seed + ship index`), the committed deck, enemy draw rates, stats, physical modifier and actual Orbital Superiority. The destruction-only and EMP-enabled variants use the balanced AI and do not simulate deliberate Resource Overdrive use or human tactical planning. EMP charge, offline state and the extra mothership charge requirement are included. EMP recovery is a valid Starfront victory. Separately, one ordinary opening fighter battle is simulated for each ship/seed pair (60 per revision).

From an imported checkout:

```powershell
godot --headless --path . --script res://tests/starfront_opening_balance.gd -- res://.godot/starfront-opening.jsonl
godot --headless --path . --script res://tests/starfront_opening_balance.gd -- res://.godot/starfront-threats.jsonl --threats
```

The baseline ran the same diagnostic with unmodified gameplay rules. For isolated stat candidates, the same actual prepared boss setups were capped only in the diagnostic on the four shared seeds. The final matrix uses the production generation route. Every paired route's time, Hull, integrity, rewards, preparation, modifier and player starting stats matched exactly between baseline and final. All 60 paired ordinary-fighter results matched, and the final results matched all 96 sampled candidate-B boss outcomes and round counts.

## Strategic baseline and after (unchanged)

Means over 60 routes per strategy. Hull is the ship's remaining/maximum Hull after field repairs and skill progression at boss entry, not combat survival. All 240 route probes reached the boss in both versions.

| Strategy | Seconds | Homeworld % (minimum) | Hull / cap | Regular battles | Missiles | Liberations | PoIs | Salvage banked | SP earned | Upgrades | Repairs (Hull) | Starting Shields / total production |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Rush | 6.1 | 100 (100) | 34.6 / 34.6 | 0.1 | 0.0 | 0.0 | 0.0 | 1.2 | 0.2 | 0.2 | 0.5 | 11.8 / 6.5 |
| Defensive | 25.7 | 95.9 (87) | 38.5 / 38.5 | 3.4 | 1.2 | 0.0 | 0.0 | 41.2 | 6.8 | 6.8 | 18.0 | 13.5 / 6.8 |
| Liberation | 18.5 | 99.2 (92) | 35.4 / 35.4 | 0.05 | 0.25 | 2.0 | 0.0 | 102.6 | 2.1 | 2.7 | 0.25 | 12.5 / 6.5 |
| Mixed | 19.6 | 97.8 (87) | 35.8 / 35.8 | 1.3 | 0.3 | 0.0 | 1.0 | 16.4 | 2.6 | 2.6 | 7.1 | 13.1 / 7.5 |

Rush preserves the Homeworld and almost eliminates earlier combat risk, but enters the final encounter with little progression. Defense has the best prepared combat diagnostic and the highest skill income, at the longest travel time and greatest earlier combat exposure. Liberation supplies the existing +30% attack-card bonus and the most salvage, at the opportunity cost of winning two ground battles. Mixed accesses next-battle or production benefits and selective combat with less exposure than defense. The mixed route reached the mothership with more starting production on average. No strategy is uniformly best across time, integrity, preparation and exposure. Crowded layouts shortened average defensive routes to 23.1s, while asymmetric and storm-dominated samples took 33.4s and 37.1s respectively. The latter layout samples contain only one seed each.

The 60 independent fighter diagnostics returned 44 wins, 15 losses and 1 draw on both revisions. Thunderbolt won 16/16, Titania 13/16, Ganymede 9/16, Endeavour 2/4, Callisto 1/4 and Orion 3/4. The optimistic 15% attrition and guaranteed earlier victories therefore understate real combat risk, particularly for defensive preparation. Neither the route-completion rate nor the boss-only diagnostic represents a human campaign win rate.

## Threat timing and strategic incentives

First missile launches are 8–12s, recurring missiles 15–20s, first fighter launches 20–30s and recurring fighters 35–45s. Relative speeds are missiles 0.30, fighters 0.20 and advancing mothership 0.10 of player speed. Fighter arrival is an 8% one-off Homeworld hit, missile arrival 5%, mothership arrival and each 5s follow-up 15%. Four opening fighters and two occupied planets remain. Mothership advancement still begins after six defeats or full liberation. On the sixteen seeds the earliest opening fighter arrival was 15.8–31.0s (median 21.2), earliest planned missile impact 13.8–27.2s (median 19.9), and first additional fighter launch 20.1–24.6s (median 23.1). A stationary no-intervention probe measured Homeworld integrity minima/means/maxima of 95/99.7/100 at 15s, 66/76.8/90 at 30s, 32/43.5/53 at 45s and 22/26.7/32 at 60s. This leaves an intervention window while making prolonged delays costly.

The three-second regular combat, five-second assault and one-second direct missile interception commitments remain. Existing PoI transactions (including their operation-specific costs), repairs, liberation reward multiplier of 3, 1 SP per liberation, weighted bonus and Orbital Superiority remain. The evidence supports preserving these strategic trade-offs; the main outlier was the 55 Hull, 22 Shield opening Sentinel Dreadnought with 15 reserves per family, 3 production per family and developed boss deck/passives. Adjusting global progression would affect unrelated encounters, so the change is local to the new public opening mothership's saved enemy-development statistics.

## Candidate results (four common seeds, all six ships)

Each cell is successful destruction-only / successful EMP-enabled boss diagnostics out of 24. A destruction success includes a Systems Failure victory. The EMP-enabled column includes conventional victories and EMP recovery.

| Candidate | Rush | Defensive | Liberation | Mixed |
| --- | ---: | ---: | ---: | ---: |
| Baseline 55 Hull, 22 Shields, 15 reserves, 3 production | 0 / 10 | 2 / 12 | 2 / 13 | 2 / 11 |
| A: 44 Hull, 14 Shields | 0 / 11 | 7 / 14 | 4 / 12 | 4 / 12 |
| C: A + production cap 2 | 9 / 16 | 16 / 19 | 11 / 15 | 10 / 15 |
| B: C + reserve cap 12 (retained) | 11 / 18 | 20 / 21 | 15 / 18 | 12 / 17 |

Durability alone was insufficient for early direct fights in the sample. Production limits produced the largest improvement; the modest reserve reduction improved all four sample routes and made preparation more effective for fragile ships. The retained B caps apply after deterministic development, so the deck, card upgrades, rarity, doctrine, passive abilities, rank and RNG consumption are unchanged. Lower existing stats are never raised. No shared card, combat, AI, strategic-time or movement rule was changed.

## Full boss comparison (60 per strategy)

| Route | Destruction wins before → after | EMP-enabled secured before → after | Mean destruction rounds before → after |
| --- | ---: | ---: | ---: |
| Rush | 1 → 28 | 33 → 47 | 24.1 → 29.0 |
| Defensive | 6 → 46 | 41 → 55 | 29.1 → 24.4 |
| Liberation | 10 → 40 | 36 → 50 | 28.0 → 26.7 |
| Mixed | 5 → 34 | 37 → 49 | 29.2 → 28.9 |

The rush lasts longer on average because fewer fights end in early defeat. After tuning, the destruction-only outcomes were 148 wins, 91 losses and 1 draw. EMP-enabled outcomes were 201 secured and 39 losses. The latter includes 165 EMP recoveries and 36 destruction/System Failure victories. No unresolved result remained in the final matrix. These are AI outcomes for prepared snapshots and are not estimates of human win rates.

Final destruction / EMP-enabled success counts by ship (16 samples per route on the first three rows; 4 on the last three):

| Ship | Rush | Defensive | Liberation | Mixed |
| --- | ---: | ---: | ---: | ---: |
| Thunderbolt | 5 / 10 | 10 / 14 | 11 / 13 | 9 / 13 |
| Titania | 14 / 16 | 14 / 16 | 14 / 15 | 15 / 16 |
| Ganymede | 7 / 13 | 13 / 15 | 9 / 13 | 8 / 13 |
| Endeavour | 0 / 3 | 3 / 3 | 1 / 3 | 0 / 3 |
| Callisto | 2 / 4 | 2 / 3 | 3 / 4 | 2 / 3 |
| Orion | 0 / 1 | 4 / 4 | 2 / 2 | 0 / 1 |

Titania remains strong under this AI; Orion benefits markedly from preparation, while its short sample remains uncertain. Actual ground assault outcomes, deliberate countermeasure and Overdrive tactics, real phone UX and human difficulty remain unverified. No human win-rate claim is made. The change is deliberately confined to the opening flagship rather than adjusting ordinary enemies on preliminary per-ship samples.

## Phone playtest scenarios

Use a normal seeded Starfront run (pin `debug_seed` in a test build if needed); arbitrary Developer Testing scenarios deliberately retain their normal untuned profiles. Confirm the new mothership starts at the stated caps. Capture ship, seed, route, time, Homeworld integrity, Hull, rewards, boss outcome/cause, and whether the player felt able to change plans.

1. Seed 5, Thunderbolt, crowded sector. Compare rush and a prepared route. All four destruction and EMP diagnostics lost on this seed after tuning, making it a useful difficult case.
2. Seed 31, Titania, direct rush vs defensive. The first missile can impact around 13.8s; check whether the direct route feels fair and defensive intervention remains rewarding.
3. Seed 38, Thunderbolt, liberation-first. Tight fighter arrival window and unstable layout; check both assaults, the 30% damage bonus, and the decision to abandon liberation if Hull or Homeworld integrity becomes low.
4. Seed 35, Orion, defensive vs direct. Compare resource-disruption play, earned skill purchases and repairs, particularly when the direct battle is unfavorable.
5. Seed 23, Ganymede, mixed strategy in the storm-dominated layout. Visit one useful preparation PoI, intercept one threat and inspect actual start stats before challenging the mothership.

## Local verification

- Starfront liberation and generation: 1,369 checks each on headless and native GL Compatibility, including old and new committed boss-stat save roundtrips, unrestricted mothership entry, two occupied planets, deterministic generation and no ordinary enemy changes.
- Public vertical slice readiness: 286 checks (two ObjectDB instances reported at shutdown; cause unconfirmed).
- Enemy development, defense PoI combat advantages (12), transactions (97), PoI navigation (33), and planetary prototype (185) all passed. Prototype emitted its empty-card-tier warnings during the recovery fixture.
- All 240 paired route records and the 60 ordinary-fighter simulations agree on unchanged strategic setup and ordinary combat outcomes. Physical phone testing and human campaign outcomes remain outstanding.
