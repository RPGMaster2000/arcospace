# Combat depth and balance after #364

[Paired tables](combat-depth-tables.md) cover 3,552 scenarios per build. The main gain is fewer protracted battles, with a deliberate change in where the difficulty sits. None of the percentages below are estimates of human difficulty.

## Results and decisions

- **Space pacing.** Across 1,200 paired encounters, player wins moved from 599 to 587, rounds from 28,795 to 25,504 (−11.4%), median length from 17 to 16 and battles over 40 rounds from 165 to 125. Unresolved 100-round cases fell from 34 to 20. The opening sample went from 175 to 176 wins in 240. The weather matchup remained at 166 wins.
- **Sentinel.** The standard defensive opponent went from 36.44 to 23.38 rounds. Non-damaging enemy shield builds at 20+ Shields fell from 648 to 142 and limits from 18 to 2. That speed costs the player wins, 118 → 85 of 240. In a draw-only screen with the new AI, damage weight 1.65 and the original 18 Shields produced 83 wins and 3 limits. A milder 1.25 produced 93 wins and 11 limits over the same seeds. Keeping 1.65 and trimming initial Shields had little effect on that first sample, but improved wins in the separate growth sample from 140 to 142 stock and 159 to 169 upgraded compared with 18 Shields. Treat this opponent as a harder standard encounter.
- **Vanguard.** Reducing damage and steal draw weights to 1.4 and 1.3 only raised upgraded wins from 59 to 63 of 240. Keeping the original draw and reducing starting protection instead produced 86 wins. On growth seeds, stock wins rose from 53 to 72 of 360 and upgraded wins from 60 to 89. This still looks like a spike for a weak opening hand.
- **Boss risk.** The Dreadnought still averages 38.37 rounds. Its limits actually rose from 14 to 16, including 14 Titania encounters. Titania won 136 of 200 across the entire sample, but accounted for 18 of 20 limits. Thunderbolt averaged 12.6 rounds, with no limits. Orion won only 68 of 200. Try these extremes before making further ship or boss changes.
- **Choice of pilot.** Attack won 155 of 240, mixed 131, trap 126, defense 106 and supply 69. The attack advantage persists. The supply policy overvalues raw income and has no explicit plan for converting production into a finish. Two offline systems must persist until the failure clock expires. Production superiority earns a post-battle bonus. It does not by itself win the fight. Systems victories fell from 94 to 74, a tradeoff to watch as fights shorten. Turns with no payable card fell from 1,049/28,789 to 885/25,499. That small rate change is weaker evidence than the change in battle length.

## Cards and counters

The CSV groups by identity and displayed upgrade name. It covers the main space matrix, with 98 player and 86 enemy identities observed on the candidate. A blank is an absent counter. Draws are recorded openings and refills. Free replacements and slot changes can bypass a draw counter. Holding and affordability count turn-start opportunities, not unique draws. A play count divided by draws is not a probability.

- Phase Lance, Torpedo Salvo and Laser Burst accounted for 5,079, 4,610 and 4,562 of 34,904 player card-resolution Hull damage. Their advantages differ against intact Shields, low Hull and exposed targets. Check Phase Lance’s 10 damage at 50% bypass scaling to 16 at 75% bypass before increasing access. None of these counts controls for inclusion in the deck.
- Shield Recharge (1,395 plays) delivered 8,643 gross Shields. At maximum upgrade, 12 Shields and a 2 Energy refund on a 3 Energy cost could prolong recovery loops. Emergency Repairs (899 plays) registered 4,344 Hull and 1,380 Shields. Recharge and repairs overlap in the protective role but differ in resource and Hull recovery. Energy Siphon (791 enemy plays) can deny at most the available stock. Pairing theft with extra actions merits testing when Energy is scarce. The longest observed player action chain was five on both builds. These finite samples cannot rule out every exploit.
- System Disruption (12 plays, 109 recorded draws) costs 9 for a random production hit. The player scorer assigns no lucky target in preview. Mass Production (28 plays, 166 draws) trades 5 Crew for 4 Materials over two future cycles at base. A resource conversion can rescue a blocked hand even when an aggregate income heuristic rejects it. Capacitor Search (33 plays, 180 draws) demands both an affordable play and 5 Shields. Check the opportunity cost of these cards manually. No universal discount follows from these policies.
- The trap pilot armed 392 and triggered 313 reactions compared with 341 and 272 for mixed. The extra reactions did not produce more wins. Across all players 1,306 of 1,599 armed traps fired. A spent resource and occupied slot are real costs. No card definitions, rarity, chaining limits or descriptions were changed. The library regression covers all 172 identities and both upgrade definitions. Text and effect checks do not establish that people will anticipate every interaction.

## Ground tactics

The four active policies won 422 → 360 out of 576 and averaged 10.71 → 11.15 rounds. Passing won 0/144 on each build. Pure Health or Armor orders wasted on full posts fell from 52 to zero across all 720. A first scoring pass discouraged almost all pure production investment. Allowing full authored production preference early and accounting for random supplies fixed the early-investment fixture.

Spread won 95, pair 92, support 90 and focus 83 of 144. Pair previously won 117. There is little separation between the top three in this sample. Of 360 wins, 178 conceded a lane. Focus sent 1,125 combined Health and Armor to allied fronts versus 816 for spread, but enemy transfers were also higher (371 versus 358). More reinforcement alone did not offset neglected lanes. A formation’s weakening Health reduces autonomous fire even before the lane is lost. No scripted lane sacrifice is necessary.

The Hollow Choir fell from 49 to 24 active-policy wins out of 96 while Rustjack moved from 82 to 77. Two ground seeds per opponent are too few to attribute the full gap to faction strength. Expand those seeds before targeting individual ground decks. The score estimates a nominal volley, not a sampled future. The preview ignores possible random sabotage gains, and there is no multi-turn search or exact trap prediction.

## Progression and readiness

146 of 192 attempts reached the mothership on each build. Both lost 45 en route to Hull damage and had one mutual destruction. On the candidate, the direct rush reached 48 times and won 12 boss fights. Defensive runs won 17, but only 26 even reached the boss. Those survivors purchased or earned many upgrades, so comparing only survivors would exaggerate the value of interceptions. The planner restored 1,183 Hull points across defensive attempts by taking the maximum affordable repair. Real players may save salvage or choose different cards. Liberation secured 64 planets versus 70 and required 142 versus 110 repair points. Boss wins on this route rose from 15 to 18. The sample does not establish a universally best route.

Three upgrades at fixed opponent and seed increased candidate wins against Sentinel from 142 to 169 of 360 and against Vanguard from 72 to 89. In ground combat they moved wins from 176 to 184 across 288 active runs per level. Neither change made encounters automatic. Prioritize Orion (37 wins out of 96 active ground attempts) and Callisto (45) for human testing. Keep the existing opening pressure, repair prices, reward rates and skill economy pending that evidence.

## What changed

- Space opponents with a tactical profile now rank a complete, single-outcome modifier forecast when one is available. The safety checks already built that forecast. This prevents a shield restoration suppressed by a flare, or a storm-halved +1 production card rounded to zero, from winning on its printed value. Uncertain branches retain the existing heuristic. The existing kill, self-damage and recovery checks still apply. The enemy has no player-style power allocation switch and gains no extra draws or resources.
- Enemy shield scoring keeps full value up to half rated Hull, then values only the excess gain at 25%. A 32-Hull Sentinel at 14 Shields values a +6 as 2 + 4 × 0.25 = 3 before applying its tactical weight. Losses keep their full penalty. This is a soft preference, with no shield cap or change to what a card does.
- Sentinel starts with 14 Shields (was 18). Its draw preferences for damage, Hull and Shields move from 1, 1.8 and 2 to 1.65, 1.4 and 1.7. The strongest matching effect weight multiplies the family weight. Its defensive scoring, energy bias, production and disruption preferences remain intact. Vanguard starts with 7 Shields (was 12), still above the ordinary Marauder’s 5. Vanguard retains 38 Hull, 18 Energy, Reactor 4 and its aggressive damage and theft preferences. These edits affect new profiles. Existing saved development records retain their stored stats. No Dreadnought profile edit.
- Ground command previously picked a lane before asking the ship AI to choose an order. It now compares at most six slots across three active lanes. It uses legal payments, public state, the existing hand-tactic options and one detached effects preview per candidate. Local Health and Armor gains stop at checkpoint caps. A visible second formation kill takes priority. A post saved from nominal incoming fire earns 3 points plus 2 per completed checkpoint. Pressure values Armor loss at 65% of Health damage and support values Armor at 75%. These scores use existing damage and survival preferences.
- Shared production gets its authored weight early, declining to one third as rounds pass. Resource denial looks ahead at most three incomes. Random supplies receive their mean value without rolling. Global orders are scored once. Variation is drawn once per positive slot and shared across lanes. No future draws, unscanned card faces, hidden trap identities or live volley rolls enter the score. A concealed counter can still overturn a predicted kill. An empty set of useful plays falls back to legal recycling, preferring to leave an armed trap in place.
- Three checkpoints per front, two secured lanes for victory, simultaneous volleys, half-survivor redistribution subject to caps, shared wallets and the existing extra-action rules stay intact. Ground still excludes Shield Exchange and presents Health and Armor. No new player mechanic, card text, progression rule, strategic clock, save field, tutorial, UI or cinematic change.

## Measurement protocol

Godot 4.7.2 headless on Linux. Base `a80fa663d0b6f3ef41660c5e0bfadaf1f9be9879` plus the same measurement scripts as the candidate. This is a paired policy study. The same seed affects many rows, so a group of 240 is **not** 240 independent map or draw seeds. The samples informed tuning. They do not measure human win probability.

| Matrix | Per build | Design |
|---|---:|---|
| Space | 1,200 | Seeds 41–48 × six ships × five pilots × five encounters. First Starfront preview (Marauder or Rustjack here), Rustjack in an ion storm, Sentinel, Vanguard, Sentinel Dreadnought. Stock for the first three, three upgrades for the last two. |
| Growth | 1,440 | Seeds 61–72 × six ships × five pilots × Sentinel and Vanguard × stock and upgraded. Same first-system opponent and seed on either side of the upgrade comparison. |
| Ground | 720 | Seeds 41–52 × six ships × five policies × stock and upgraded. Six enemy decks rotate by seed, only two seeds per deck. Balanced draw allocation throughout. |
| Routes | 192 | Seeds 41–48 × six ships × rush, mixed, defensive and liberation. Real production paths, swept contacts, activity time, field repairs, rewards, skills and battle outcomes. |

**Space.** The offline player is independent of the enemy picker. It scores immediate damage, restoration, income, hand options, traps and up to two scheduled ticks. Attack multiplies strike by 2.5, defense multiplies guard by 2.3 and supply multiplies income by 2.2. These pilots also select the corresponding future-draw allocation. Trap uses a 3× reaction value instead of 0.75×, with the same balanced allocation as mixed. Systems Failure triggers a switch to systems. Controlled upgrades choose one candidate for each of offense, defense and systems, falling back to the first eligible identity. No free upgrades on routes. The player has limited foresight and imperfect valuation of random effects, conditionals, future combos, weather and caps. The engine resolves actual payments, modifier rolls, reactions, income, failure clocks and outcomes. No forced wins.

**Ground.** Pass issues no orders. Focus advances North first and moves on when it closes. Pair alternates the least-served of North and Central before South. Spread targets the least-served live lane. Support favors low Health, gives two priority points per completed checkpoint and uses the defensive card heuristic. Global actions do not count as visits. The shared player policy approximates card value, so this tests particular target priorities. It does not enumerate every lane combination or isolate defense from target selection.

**Routes.** Rush goes straight for the mothership. Mixed seeks a contact and one useful PoI. Defensive intercepts up to four contacts or missiles within the opening time window. Liberation visits the nearest available occupied planet and skips locked or cooling posts. Ordinary contacts use the mixed pilot. A loss stops the route, a won battle passes actual Hull and earned bonuses into the expedition. Assault uses the pair policy. The inherited planner prioritizes maximum affordable repair, takes simple rewards and buys accessible stat upgrades. Readiness means reaching the mothership, irrespective of remaining Hull. Two independent boss probes start at that snapshot, one fighting to completion and one using EMP when charged. EMP escapes are reported separately. No second-system, long-campaign, manual input or presentation timing inference.

**Reading the tables.** A round can include both sides and extra actions. Final player Hull and summed formation Health include losses. No pay counts player turn starts without a payable card before hand locks and weather checks. Hit measures target Hull or Health loss in card resolution. Shield absorption, self-damage, scheduled ticks and other non-card events mean these are not net life totals. Ground volley hit measures checkpoint Health removed by automatic fire, before settlement. Wasted counts enemy pure Health or Armor orders with neither value changed. Route repairs are Hull points and upgrades are selections across all attempts. Ready Hull is conditional on reaching the boss. The 100-round ceiling is an unresolved result. An action cap, invalid outcome, engine error, missing seed or duplicate invalidates the published comparison.

## Verification

The new checks against the base reproduced four incorrect space decisions and four ground failures, including the missed second-lane kill and the resulting failure to settle the assault. The revised checks also cover hidden-hand independence, capped support, early investment and random supply without rolling the live generator. The focused ground suite passed 1,897 checks and the guided expedition passed 455. The first seed of all five matrices replayed byte-for-byte on the candidate (354 records). The analyzer rejected missing and duplicate rows, action limits and engine errors in negative checks. An initial liberation run exposed a text seed passed to an integer parameter in the probe. Its rows were discarded and both builds rerun with the same conversion used by the game. No physical device or hosted CI ran for this study.

## Reproduction

Use two clean working directories, one at the base SHA and one at the branch tip. Put the candidate versions of `tests/six_ship_gameplay_simulation.gd`, `tests/starfront_opening_balance.gd` and `tools/combat_depth.gd` into the base copy too. Leave its production files intact. After importing each project, run this from each project root with an absolute output directory and a separate user data directory per build.

```bash
set -eu
out="$PWD/../control"  # use ../tuned in the candidate checkout
mkdir -p "$out/userdata"
export XDG_DATA_HOME="$out/userdata"
for mode in space growth ground route liberation
do
    first=41
    count=8
    case "$mode" in
        ground) count=12 ;;
        growth) first=61; count=12 ;;
    esac
    godot --headless --script tools/combat_depth.gd -- "$out/$mode.jsonl" "$mode" "$first" "$count" >"$out/$mode.log" 2>&1
    if grep -F 'ERROR:' "$out/$mode.log"; then exit 1; fi
done
```

From the candidate checkout, run `python3 tools/report_combat_depth.py ../control ../tuned --cards ../cards.csv` to print the tables. Keep engine logs alongside each JSONL file. The report requires the exact published grid. A single-seed replay uses the same Godot command with count 1. Compare that seed’s rows with the corresponding records in the full file. No timing data enters the decisions.

## Phone playtest priorities

1. Play Endeavour’s first contact, then a repaired run and a direct rush. Record first unpayable hand, loss cause, remaining Hull and whether upgrades justify the detour. Repeat with Orion.
2. Take Titania to Sentinel and the Dreadnought. Count repeated recovery turns, check the defensive personality with and without a large shield buffer, and note the first round that feels stalled. Use Thunderbolt as the aggressive comparison.
3. Try Vanguard with a stock deck, then three upgrades. Look for an answer to theft before the first critical Hull hit. During an ion storm or flare check that the AI respects the visible modifier.
4. In Assault, try a two-lane push and a three-lane spread against the same post. Leave one formation exposed while threatening the last checkpoint elsewhere. Check second-lane finishers, transfers and the ability to save a weak front. Include the Hollow Choir and Rustjack.
5. Arm a hidden trap, jam a hand slot and use a replacement order with touch controls. Check the guided opener, card timing, Health and Armor labels, Shield Exchange exclusion and Continue after a completed battle.

## Independent handoff review (2026-12-26)

The delivered Git bundle verifies against `a80fa663`; the measured source tip is `dcd4cf8b882c46aded8b4d86f6c23e2905f71d87`. Both separately supplied reports match the bundle byte-for-byte. Godot 4.7.2 validation passed all 30 focused suites: AI turns, forecast compatibility/modifiers/scene, historical combat traces, Planetary Assault, guided expedition, forecasts, combat execution/modifier/state, card balance/progression/effect contract/parity, combat audit parity, tactical cards, reactive traps/hand, persistent effects, enemy roster/development/exclusivity, six ship profiles, Starfront invasion/liberation/combat handoff, expedition save/lifecycle and playtest readiness II. No script errors. The 480 historical no-modifier AI decisions and RNG states and 72 frozen combat traces still match; the live tests cover the changed policy. This is headless verification, not hosted CI or physical Android validation.

A held-out ground comparison used the same audit and all six ships, policies and upgrade levels with seeds 73–84. Both builds completed all 720 matched rows with no engine error, duplicate, missing, unresolved or invalid outcome. The baseline uses the original four production files; the measurement scripts are identical. Active attempts exclude the pass policy (zero wins both builds).

| Group | Active attempts | Baseline wins | Candidate wins |
|---|---:|---:|---:|
| All | 576 | 418 (72.6%) | 332 (57.6%) |
| Callisto | 96 | 57 | 26 |
| Orion | 96 | 77 | 60 |
| The Hollow Choir | 96 | 41 | 20 |
| Sentinel | 96 | 75 | 51 |
| Marauder | 96 | 64 | 41 |

Mean active rounds rose from 10.94 to 11.61; wasted support dropped from 2 to 0. Of 720 paired trials, 136 previous wins became losses and 50 previous losses became wins. The stronger ground policy is consistent with the direction in the original sample, but its difficulty increase is a material playtest risk, particularly for Callisto and the Hollow Choir. No tuning was performed on the held-out seeds. Keep the candidate's production changes intact for review, and do not infer human win rates or a need to globally reduce enemy stats from this policy study. Physical phone playtest and approval are required before treating the new balance as final.
