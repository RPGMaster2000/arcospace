# Boons — deferred design proposal
Recorded 2026-12-17. Not implemented; numerical values are brainstorming candidates, not calibrated balance. Defer until LIA priorities permit. Not a vertical-slice blocker.

## Agreed direction
One active and three passive slots. Equipped boons persist until replaced; no inventory, upgrade currency or duplicate equipped boons. Acquisition fills an empty slot, replaces a chosen boon, or is declined. Temporary next-battle modifiers remain separate. EMP activation ends combat: only charge acceleration is useful, not post-EMP effects. Reuse existing FX and cinematics.

## Active
Preserve Resource Overdrive, currently awarded after System 1: resource-linked, 45 cost, 40 damage, 45 Shields, one-turn charge, ten-turn cooldown. Preserve existing resource assignment. Future active choices can replace it.

## Passive candidate catalogue
All numbers provisional.
| Boon | Candidate effect |
|---|---|
| Volatile Reactor | Every 10 Energy spent, deal 3 damage |
| Reactive Plating | Every 10 Materials spent, gain 5 Shields |
| Combat Engineers | Every 15 Materials spent, repair 2 Hull |
| Tactical Coordination | Every 10 Crew spent, gain 3 Energy and 3 Materials |
| Ion Leakage | Every 15 Energy spent, +1 EMP charge |
| Emergency Fabrication | Every 15 Materials spent, gain 5 Crew |
| Reactor Feedback | Each turn, deal damage equal to Energy production |
| Automated Assembly | Each turn, gain Shields equal to Materials production |
| Medical Division | Each turn, repair half Crew production |
| Industrial Momentum | Double Materials production every third turn |
| Supercharged Reactor | Double Energy production every third turn |
| Mobilization | Double Crew production every third turn |
| Opening Salvo | First damaging card deals double damage |
| Shield Breaker | Breaking enemy Shields deals 5 extra Hull damage |
| Relentless Assault | Every third damaging card deals 50% extra damage |
| Execution Protocol | +25% damage against enemy below 30% Hull |
| Overwhelming Force | +25% damage on cards costing at least 20 total resources |
| Precision Targeting | Production-damaging cards deal 3 extra damage |
| Emergency Bulkheads | First time below 30% Hull, gain 15 Shields |
| Reflective Shields | Every 10 absorbed damage, reflect 2 damage |
| Shield Capacitors | Gain 8 Shields every third turn |
| Ablative Construction | Reduce incoming Hull damage by 2 per card |
| Redundant Systems | Prevent first production reduction |
| Last Stand | Survive first lethal Hull attack at 1 Hull; not EMP or production defeat |
| Chain Reaction | Play Again grants 3 Energy |
| Hidden Arsenal | First trap is free |
| Ambush Doctrine | Traps deal 30% extra damage |
| Countermeasures | Friendly trap trigger grants 5 Shields |
| Static Charge | Start battle with 2 EMP charge |
| Capacitor Network | +1 EMP charge every third turn |

## Acquisition proposals
Thematic PoIs, random anomaly rewards, planetary liberation choice of three passives, trading outpost purchases; system completion for active boons. Exact costs, odds and availability TBD. Preserve existing reward flow until explicitly implementing this feature.

## UI direction
No fourth Command Center tab. Ship Status > Effects: gold active row and three passive rows with details; existing temporary modifiers and production boosts below. Replacement at acquisition using existing card/reward styling, with decline option.
Battle: compact three passive icons with progress indicators below player resource counters, subject to mobile space validation. Keep lower-left Boons button and existing drawer, highlight when active ready. Expanded drawer shows active cost, charge and cooldown, passive progress and descriptions. Passive activation briefly illuminates icon and reuses localized resource/shield/repair/damage effects and floating numbers. No full camera cinematic for passive triggers; retain existing active cinematic. Use actual current UI as reference, not a redesign.

## Implementation plan (proposed)
One cohesive Codex High framework PR, then Instant for catalogue expansion and calibration. Centralized data-driven definitions, stable IDs, event/condition/effect hooks, persistent loadout and save migration. Counters reset per battle; count actual paid costs, not nominal costs. Prevent recursive boon-generated triggers. Define deterministic order, rounding, targeting, terminal-state behavior and planetary lane semantics explicitly. Inspect existing space and planetary systems before choosing shared adapters; do not assume all effects map directly. Preserve existing Resource Overdrive and public Starfront cutoff. No unrelated refactor.
Suggested first 12: Volatile Reactor, Reactive Plating, Tactical Coordination, Ion Leakage, Reactor Feedback, Automated Assembly, Medical Division, Opening Salvo, Reflective Shields, Chain Reaction, Ambush Doctrine, Emergency Bulkheads.
Test acquisition, replacement, decline, duplicates, save/load, old saves, counters, multi-trigger thresholds, actual costs, Play Again, traps, damage thresholds, non-recursion, terminal combat and planetary targeting. Validate mobile layout and existing FX. Document adding boons in CODEMAP.md with examples and focused regression tests.
Balance warning: several candidate effects may be too strong relative to current hull and resource scales. Calibrate through playtesting; do not treat this catalogue as final.
