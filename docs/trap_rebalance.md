# Aggressive trap rebalance

The baseline is merged combat revision `24555bc42c17c58102b7d5ee698c255aed8cde14`. Both sides use the same trap identities, resource families, upgrade slots and surrounding deck across each paired case.

## Before and after

Numbers separated by slashes are base, Upgrade I and Upgrade II. Production reductions are permanent for the battle and stop at zero.

| Trap | Previous cost and trigger | Previous effect | Current cost and trigger | Current effect |
| --- | --- | --- | --- | --- |
| Threat Response | 5 Materials, before enemy damage | Restore 6/8/10 Shields | 6 Materials, before enemy damage with Shields online | Restore 5/5/6 Shields before the hit, then return 7/9/11 damage |
| Contingency Reserve | 3 Energy, enemy discard | Gain 8/10/12 of lowest resource | 5 Energy, enemy discard or landed Supply play | Deal 9/11/13 damage and gain 4/5/5 of lowest resource |
| Retaliation Salvo | 7 Materials, enemy lands damage | Return 7/9/11 damage | 9 Materials, enemy lands damage | Return 13/15/17 damage, with half bypassing Shields |
| Pursuit Fire | 5 Energy, successful enemy Defense play | Deal 8/10/12 damage | 7 Energy, successful enemy Defense play | Remove 5/6/6 Shields, then deal 9/11/13 damage |
| Reactive Plating | 5 Materials, hit would reach Hull | Prevent up to 8/10/12 Hull damage | 7 Materials, hit would reach Hull | Prevent up to 8/9/10 Hull damage and return 8/10/12 damage |
| Emergency Reserve | 4 Crew, enemy breaks Shields | Gain 9/11/13 Crew | 6 Crew, enemy breaks Shields | Deal 9/11/13 damage and restore 4/5/5 Shields |
| Salvage Crew | 3 Crew, enemy discard | Gain 10/12/14 Materials | 5 Crew, enemy discard or landed Supply play | Deal 6/8/10 damage, reduce Synthesizer by 1, and gain 4/5/5 Materials |
| Reclamation Matrix | 5 Materials, enemy damages Hull | Gain 10/12/14 Materials | 7 Materials, enemy damages Hull | Deal 9/11/13 damage and gain 5/6/6 Materials |
| Energy Absorption | 4 Materials, Shields absorb damage | Gain Energy equal to damage absorbed, capped at 8/10/12 | 6 Materials, Shields absorb damage | Deal 8/10/12 damage and gain 4/5/5 Energy |
| Shield Reflection | 5 Energy, Shields absorb damage | Reflect absorbed damage, capped at 7/9/11 | 7 Energy, Shields absorb damage | Reflect double the absorbed damage, with minimums of 8/9/10 and caps of 14/16/18 |
| Double Agent | 4 Crew, enemy attempts theft | Block theft and steal up to 5/7/9 Crew | 6 Crew, enemy attempts theft | Block theft, deal 7/9/11 damage, and reduce Quarters by 1 |
| Counterintelligence | 4 Materials, enemy attempts qualifying drain or sabotage | Prevent up to 3/5/7 total loss | 6 Materials, enemy attempts qualifying drain or sabotage | Prevent up to 4/5/6 total loss, deal 8/10/12 damage, and reduce Reactor by 1 |

Supply means a landed Systems card with a positive printed resource or production gain. Hand commands are exempt from the Supply trigger. A returning strike resolves through normal Shields and Hull guards, and cannot activate a second trap.

## Study design

The Godot audit pairs all six player AI profiles with one standard, one elite and the mandatory boss across normal space, Solar Flare, Nebula and Metal Storm. Both sides receive either base traps or Upgrade II traps. Each case uses the same sixteen seeds, opening pools, AI policy and modifier RNG. The replay uses the pre-change cost and effect on each legacy identity and the final authored value on each candidate identity. This design measures scripted play under these policies. Map rewards, human play and intermediate upgrades are outside the comparison. Upgrade I is covered by the per-card regressions and layout audit.

`tests/trap_balance_audit.gd` accepts an output JSONL path, a seed count and an optional ship index for independent runs. It records player and enemy armings, costs, trigger delays, unused traps, prevented damage, Shield losses, Hull loss, production loss and outcomes.

## Results

The final run produced 3,456 matched pairs (6,912 battles). Seeds 17–24 were held out of the initial tuning run. Win counts below include Hull and Systems Failure victories. EMP escapes are reported separately.

| Cases | Pairs | Previous wins | Current wins | Previous mean rounds | Current mean rounds |
| --- | --- | --- | --- | --- | --- |
| All | 3456 | 16.8% | 21.9% | 13.6 | 13.2 |
| Held-out seeds 17–24 | 1152 | 18.0% | 21.4% | 13.7 | 13.3 |
| Base traps | 1728 | 16.5% | 19.8% | 13.7 | 13.4 |
| Upgrade II | 1728 | 17.1% | 24.1% | 13.6 | 13.0 |

| Outcome | Previous | Current |
| --- | --- | --- |
| draw_hull | 5 | 18 |
| emp_escape | 1399 | 1297 |
| loss_hull | 1422 | 1329 |
| loss_systems | 50 | 54 |
| win_hull | 509 | 693 |
| win_systems | 71 | 65 |

| Player ship | Previous wins | Current wins | Previous mean rounds | Current mean rounds | Previous activations per arming | Current activations per arming |
| --- | --- | --- | --- | --- | --- | --- |
| Endeavour | 16.8% | 25.9% | 14.6 | 13.7 | 396/701 (56.5%) | 570/750 (76.0%) |
| Thunderbolt | 22.7% | 29.2% | 8.9 | 8.8 | 531/629 (84.4%) | 518/581 (89.2%) |
| Titania | 24.1% | 33.2% | 17.9 | 16.8 | 524/636 (82.4%) | 547/654 (83.6%) |
| Ganymede | 16.1% | 20.0% | 13.2 | 13.1 | 247/598 (41.3%) | 471/640 (73.6%) |
| Callisto | 3.5% | 5.4% | 14.4 | 14.3 | 397/545 (72.8%) | 420/600 (70.0%) |
| Orion | 17.4% | 18.1% | 12.7 | 12.5 | 285/635 (44.9%) | 175/461 (38.0%) |

| Slice | Previous wins | Current wins | Previous mean rounds | Current mean rounds |
| --- | --- | --- | --- | --- |
| Opponent rank 0 | 42.4% | 51.0% | 12.1 | 11.2 |
| Opponent rank 1 | 7.9% | 14.8% | 13.2 | 12.6 |
| Opponent rank 2 | 0.0% | 0.1% | 15.6 | 15.8 |
| Environment Metal storm | 17.6% | 22.7% | 12.9 | 12.6 |
| Environment Nebula | 12.8% | 16.7% | 15.4 | 14.9 |
| Environment None | 16.6% | 22.7% | 13.5 | 12.9 |
| Environment Solar flare | 20.1% | 25.7% | 12.7 | 12.4 |

| Side | Metric | Previous | Current |
| --- | --- | --- | --- |
| Player | Activations per arming | 2380/3744 (63.6%) | 2701/3686 (73.3%) |
| Player | Mean rounds occupied | 3.5 | 2.5 |
| Player | Resources paid to arm | 16907 | 23652 |
| Player | Disarmed | 126 | 30 |
| Player | Still armed at finish | 1238 | 955 |
| Player | Damage from return hits | 5550 | 28826 |
| Player | Shields lost to return hits and stripping | 3155 | 17027 |
| Player | Hull damage from return hits | 2395 | 12244 |
| Player | Production reduced | 0 | 384 |
| Player | Hull or economic losses prevented | 2661 | 2335 |
| Player | Lethal return hits | 22 | 141 |
| Player | Lethal hits prevented | 23 | 15 |
| Enemy | Activations per arming | 503/714 (70.4%) | 458/668 (68.6%) |
| Enemy | Mean rounds occupied | 3.4 | 3.3 |
| Enemy | Resources paid to arm | 3576 | 4682 |
| Enemy | Disarmed | 0 | 0 |
| Enemy | Still armed at finish | 211 | 210 |
| Enemy | Damage from return hits | 5066 | 4912 |
| Enemy | Shields lost to return hits and stripping | 2893 | 3480 |
| Enemy | Hull damage from return hits | 2173 | 3346 |
| Enemy | Production reduced | 0 | 0 |
| Enemy | Hull or economic losses prevented | 0 | 0 |
| Enemy | Lethal return hits | 7 | 29 |
| Enemy | Lethal hits prevented | 0 | 0 |

| Trap | Previous activations per arming | Current activations per arming | Previous damage per activation | Current damage per activation |
| --- | --- | --- | --- | --- |
| Contingency Reserve | 30/166 (18.1%) | 106/186 (57.0%) | 0.0 | 8.9 |
| Contingency Reserve++ | 28/162 (17.3%) | 112/180 (62.2%) | 0.0 | 12.3 |
| Counterintelligence | 79/174 (45.4%) | 38/106 (35.8%) | 0.0 | 8.0 |
| Counterintelligence++ | 76/166 (45.8%) | 80/171 (46.8%) | 0.0 | 11.9 |
| Double Agent | 53/139 (38.1%) | 16/65 (24.6%) | 0.0 | 6.0 |
| Double Agent++ | 77/156 (49.4%) | 41/119 (34.5%) | 0.0 | 9.7 |
| Emergency Reserve | 96/114 (84.2%) | 105/124 (84.7%) | 0.0 | 9.0 |
| Emergency Reserve++ | 104/122 (85.2%) | 137/159 (86.2%) | 0.0 | 12.9 |
| Energy Absorption | 136/175 (77.7%) | 116/158 (73.4%) | 0.0 | 8.0 |
| Energy Absorption++ | 138/177 (78.0%) | 150/214 (70.1%) | 0.0 | 12.0 |
| Pursuit Fire | 323/461 (70.1%) | 289/411 (70.3%) | 8.0 | 8.9 |
| Pursuit Fire++ | 348/484 (71.9%) | 315/437 (72.1%) | 12.0 | 12.5 |
| Reactive Plating | 162/200 (81.0%) | 162/196 (82.7%) | 0.0 | 7.9 |
| Reactive Plating++ | 162/200 (81.0%) | 143/175 (81.7%) | 0.0 | 11.7 |
| Reclamation Matrix | 106/122 (86.9%) | 122/144 (84.7%) | 0.0 | 8.9 |
| Reclamation Matrix++ | 113/120 (94.2%) | 132/160 (82.5%) | 0.0 | 12.9 |
| Retaliation Salvo | 172/191 (90.1%) | 185/197 (93.9%) | 7.0 | 12.6 |
| Retaliation Salvo++ | 191/207 (92.3%) | 187/204 (91.7%) | 10.6 | 16.1 |
| Salvage Crew | 15/182 (8.2%) | 110/163 (67.5%) | 0.0 | 6.0 |
| Salvage Crew++ | 13/174 (7.5%) | 107/173 (61.8%) | 0.0 | 9.7 |
| Shield Reflection | 56/91 (61.5%) | 72/100 (72.0%) | 5.0 | 10.2 |
| Shield Reflection++ | 67/102 (65.7%) | 82/128 (64.1%) | 5.3 | 12.8 |
| Threat Response | 165/183 (90.2%) | 178/195 (91.3%) | 0.0 | 6.9 |
| Threat Response++ | 173/190 (91.1%) | 174/189 (92.1%) | 0.0 | 10.9 |

## Tuning notes

- Titania won 34.6% of the initial candidate cases, up from 23.2%. Plating and Emergency Reserve each lost one point of return damage at every level before the final test. Their protection and restoration stayed at their candidate values.
- Contingency Reserve activated on 18.1% of previous armings and 57.0% of current armings. Its current return damage averaged 8.9 when triggered.
- Salvage Crew activated on 8.2% of previous armings and 67.5% of current armings. Its current return damage averaged 6.0 when triggered.
- Double Agent activated on 38.1% of previous armings and 24.6% of current armings. Its current return damage averaged 6.0 when triggered.
- Counterintelligence activated on 45.4% of previous armings and 35.8% of current armings. Its current return damage averaged 8.0 when triggered.
- Pairing controls the configured seeds and matchups. The builds can diverge after deciding to arm or trigger a trap. These are descriptive AI results and do not estimate human win rates.

Orion's theft and sabotage reactions remain narrower than the Supply reactions. They punish qualifying interference with both damage and a targeted production loss. The two Orion traps activated less often in this roster. Titania still won more often after the damage reduction, and Callisto had the lowest simulated win rate. The selected boss remained exceptionally difficult in both builds.

## In-game verification

All twelve reactions were exercised on the live Godot board. Focused tests cover every upgrade, a one-point incoming hit with Shield Reflection, paired lethal results, the zero-production floor, legacy checkpoint migration, and hand commands that must stay outside the Supply trigger.

| View | Capture |
| --- | --- |
| Enemy reveal on desktop | [Threat Response and the triggering card](trap_rebalance/trap-enemy-1280-revealed.webp) |
| Player reveal on ultrawide | [Reactive Plating and the triggering card](trap_rebalance/trap-player-1680-revealed.webp) |
| Enemy reveal in compact landscape | [Threat Response beside Breach Charge](trap_rebalance/trap-enemy-686-revealed.webp) |
| Realized reaction values | [Pursuit Fire strips Shields before damage](trap_rebalance/rebalance-reaction-3.webp) · [Counterintelligence protects production and reduces Reactor](trap_rebalance/rebalance-reaction-11.webp) |
