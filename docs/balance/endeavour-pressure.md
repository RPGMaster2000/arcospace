# Endeavour: small offensive pressure pass

The balanced cruiser retains its original twenty-nine starting identities, exact hand and save rules, printed costs and Systems allocation. Of its nine non-signature starter-only-by-membership cards, Adaptive Maneuver, Tactical Resupply and Crossfeed can also be acquired by other ships through the standard reward catalogue. The trap and tactical specialist additions likewise participate in their corresponding reward pools. They remain unchanged. Contingency Screen stays defensive.

Only two definitions are tuned: the actual signature and a persistent order that stays out of normal card rewards. Damage is ordinary shield-first chip damage, not piercing, and uses the existing resolver, modifiers and presentation event system.

| Card | Cost | Base / Upgrade I / Upgrade II extra damage | Retained |
|---|---|---|---|
| Adaptive Command | 5 Crew | +2 / +2 / +3 | Shields 4/6/8, Materials 3/4/5, Energy 0/2/3; ordinary action |
| Emergency Orders | 4 Crew | +1 / +1 / +2 | Next Offense discount 3/4/5 through next turn; Play Again |

In Planetary Assault both hits deliberately target the selected lane. Command still replenishes the local armor and shared reserves, while Orders still makes its discount available across lanes. No new effect key, discount or refill rule is needed. The identity and existing upgrade levels remain unchanged; saved specialized decks resolve their current definitions. Legacy pre-specialization decks retain their old slot identities.

## Paired independent pilot

Godot 4.7.2, exact source base `0a9f21a300d6020c770974e7bc3f3cda7b4ad015`, seeds 91–102. Used the existing `tools/combat_depth.gd` pilot restricted to ship 0, preserving every policy, stage, opponent, upgrade setup and RNG input. Both builds completed all 300 space trials (5 encounter stages × 5 styles × 12 seeds) and 120 ground trials (2 upgrade states × 5 policies × 12 seeds) with matching unique keys and no engine errors or action-limit outcomes. The two space round-limit cases in the base remain counted as unresolved, not victories.

| Metric | Baseline | Candidate |
|---|---:|---:|
| Space wins / 300 | 152 | 159 |
| Space mean rounds | 19.58 | 18.57 |
| Opening wins / 60 | 53 | 54 |
| Boss wins / 60 | 7 | 15 |
| Elite wins / 60 | 14 | 11 |
| Space round limits | 2 | 0 |
| Ground active wins / 96 | 70 | 77 |
| Ground mean active rounds | 10.54 | 10.40 |
| Ground pass-control wins / 24 | 0 | 0 |

All five space styles remained in the study; tactical longest-chain maximum moved from 6 to 7, and all existing chain/refill protections are unchanged. The modest aggregate shift does not imply a universal improvement in every matchup: the elite and ground support-policy samples lost more matches. These are independent heuristic pilots, not human win rates. Confirm feel in normal Starfront and Planetary Assault playtesting.

To reproduce from each imported checkout (use a different absolute output directory and isolated data directory per build), create a temporary Endeavour-only copy of the exact pilot and run the paired seeds. Remove the temporary script afterward.

```bash
mkdir -p "$out"
sed 's/for ship_index in Ships.PLAYERS.size():/for ship_index in [0]:/' tools/combat_depth.gd > tools/endeavour_pressure_probe.gd
godot --headless --path . --script res://tools/endeavour_pressure_probe.gd -- "$out/space.jsonl" space 91 12
godot --headless --path . --script res://tools/endeavour_pressure_probe.gd -- "$out/ground.jsonl" ground 91 12
rm tools/endeavour_pressure_probe.gd
```

The focused live regression fails 18 chip-damage/ground-target assertions on the original definitions and passes them on the new ones. It tests all upgrade levels, shield absorption, spillover, price and discount consumption, extra action, card ownership, ground localization and untouched lanes. Existing no-damage ground logistics tests use Capacitor Routing, which remains a truly global Play Again order. The ordered presentation regression verifies that Command’s shielding and reserve gain events remain before its new attack and shield-absorption events.

All 19 selected Godot 4.7.2 headless suites passed: card balance, progression, effect contract/parity, description/face/inspection, VFX timing, six ship profiles, guided expedition, deck ownership/determinism, historical combat traces and audit parity, AI compatibility/modifier forecasts, persistent effects, command presentation and Planetary Assault. Three suites reported nonfatal ObjectDB shutdown warnings. This does not constitute a physical-device or hosted-CI result.
