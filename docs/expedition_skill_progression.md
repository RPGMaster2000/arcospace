# Expedition Skill Progression

New expeditions open the selected ship’s discipline and Universal Engineering. The selected ship retains its 29 starting cards, signature, starting reserves, production, Hull and Shield profile. The other five disciplines can all be developed during the same expedition.

[Complete node, connection and merchant catalogue](skill_grid_catalogue.md)

## Research and battle rewards

| Source | Existing upgrade allowance | New Skill Points |
| --- | ---: | ---: |
| Chasedown victory | 1 | 1 |
| Standard victory | 2 | 2 |
| Elite victory | 3 | 3 |
| Boss victory | 3 | 3 |
| EMP escape | 0 | 0 |
| Successful ordinary card discovery | Card reward | 1 |
| Successful rare card discovery | Card reward | 2 |
| System objective completed | Existing objective rewards | 2 |

Warzone victories with allied support retain their historical reduction to half the allowance, rounded down with a minimum of one for a qualifying victory. The punitive convoy-loss encounter retains its authored rank. Existing Salvage, evacuation, faction preparation and elite rewards go through their original commitment paths.

Purchase a node adjacent to a free starting position or a purchased node in that discipline. Each purchase spends one SP and grants the listed effect plus one bankable card upgrade. The first new discipline becomes available after five nodes in the starting discipline. Further selections become available at 10, 15, 20 and 25 purchased ship nodes across disciplines. Universal nodes contribute their effects and upgrade entitlements. Their purchases do not count toward those milestones. The overview keeps postponed selections available.

The expedition level is one plus total SP earned. After the last purchasable node, remaining and future SP convert one-for-one into upgrade entitlements. Lifetime SP still increase, research purchases become unavailable and combat rewards report overflow as card upgrades.

## Cards and equipment

The registered library contains 172 identities. The starter decks collectively use 98. The 74 remaining identities are partitioned into 30 merchant cards, 31 ordinary skill cards and 13 Tier III skill cards. Both shops draw from the same explicit merchant list. Existing enemy card pools, card identity paths, signatures and draw rules are preserved. Eight prototype base cards received two upgrade definitions at their original printed costs.

New acquisitions join the collection at any equipped deck size. They equip automatically when there is room. At 34 equipped identities, select an owned unequipped card in the Tactical Archive and swap it with a non-signature card. A regular unequip leaves at least the ship’s starting deck size in the draw pool. The six signatures remain protected. Upgrades belong to the card identity, so an unequipped card can be upgraded from Base to I and then to II before returning it to the deck. Both steps use one entitlement. Unused entitlements survive a fully upgraded collection.

## Trading

| Service | Price | Availability |
| --- | --- | --- |
| Repair Hull | 1 Salvage per point | Repeatable up to permanent Hull capacity |
| Ablative Plating | 2 Salvage per point | Existing full-Hull service |
| Starting supplies | 7 Salvage for +5 of one resource | Repeatable, next eligible battle |
| Shield preparation | 12 / 18 / 24 Salvage | +5 per purchase, up to +15 next battle |
| Research | 20 Salvage | One SP, once per system |
| Upgrade entitlement | 6 + 4 per previous purchase in this system | Repeatable |
| Random Arsenal | 12 Salvage | Select one of three distinct unowned cards, once per system |
| Visible Card Merchant | 5 + printed resource cost + 3 for Tier II | Seven distinct unowned cards at generation, or the remaining eligible stock |

The shops use separately seeded draws. Inventory and the committed Random Arsenal selection are saved. A visible offer becomes unavailable if its identity is now owned. A committed Random Arsenal selection can be reopened and must be completed before the next system. Temporary Shield preparation uses the entry checkpoint and combines with other valid starting bonuses. The regular repair and supplies services retain their existing strategic time cost. Research, Shield preparation and Arsenal transactions commit immediately. Warzone facilities keep their separate operation and preparation rules.

## Implementation and saves

`skill_catalog.gd` defines region metadata, stable node IDs and authored values. Its edge table uses stable endpoint IDs, making graph connectivity independent of visual coordinates. The graph supplies starting, minor, advanced, passive, card and capstone presentation categories. Coordinates can be overridden without changing an edge. `skill_progression.gd` owns points, node validation, the discipline ledger and the committed Power Core choice. ExpeditionState owns purchasing, reward commitment, the active deck and battle setup.

Grid saves include `progression_version: 2` inside the existing expedition save envelope. They contain lifetime and unspent SP, purchased nodes, unlocked disciplines, banked opportunities, entitlements, effect choices and the last credited system. The existing `acquired` and `upgrades` fields preserve identity ownership and improvements. The starter definition and `unequipped` identity list reconstruct the active deck. The `arsenal` section preserves fixed inventories, sold items, pending offers, service counters and unused Shield preparation. No system or inventory is generated during decoding.

Earlier saves stay on their original progression path with their previous cards, removed identities, pending rewards and production purchases. Low-level callers can still construct an original-format expedition for regression testing. The normal New Expedition, restart and Developer Test Launch use the grid.

## Combat timing

`prepare_battle()` applies permanent Hull capacity, resource, Shield and production effects to ship state. The original ShipData remains unchanged. Permanent capacity purchases preserve the amount of missing Hull. Temporary bonuses use the original battle-entry transaction. The effects drawer shows applied starting adjustments separately from battle-local skill effects.

`card_effects.gd` handles resolved damage, restoration, theft, production changes and trap reactions. `combat_execution.gd` consumes the trap discount when a trap arms, handles ordinary discard and applies hand-command bonuses when the command succeeds. Seek grants its bonus after a matching draw. Ship snapshots and settled-turn checkpoints preserve the active passive map and consumed effects. Public forecasts use the same numerical resolver with the existing hidden-trap limits. System Shock runs once after an actual production reduction and cannot trigger a new trap chain.

Add a passive ID to `skill_passives.gd`, author its catalogue row, and connect it at the resolved event that qualifies. Graph validation and combat tests should cover its parameters, consumption, triggered event and save shape. Keep user-facing descriptions in sync with authored values.

## Developer testing

In the existing Developer Test Launch, open Progression to grant SP, entitlements or Salvage and to select a starting build preset. The next-discipline selector feeds the cross-discipline presets. Use the existing seed input to reproduce the system and both shop draws. These controls belong to the unsaved developer session.

## Rendered captures

Godot 4.7.2 rendered the actual scenes on Windows using the RTX 3080. The gallery includes GL Compatibility and Mobile Vulkan, using 686 × 384, 960 × 540, 1280 × 720, 1920 × 1080 and 2560 × 1080. The input regression injects mouse and touch events. A physical Android test remains separate.

| View | GL Compatibility | Mobile Vulkan |
| --- | --- | --- |
| Initial grid | [GL](skill_progression_captures/01-initial-overview.webp) | [Vulkan](skill_progression_captures/01-initial-overview-vulkan.webp) |
| Developed Thunderbolt | [GL](skill_progression_captures/04-developed-thunderbolt.webp) | [Vulkan](skill_progression_captures/04-developed-thunderbolt-vulkan.webp) |
| Universal Engineering | [GL](skill_progression_captures/03-universal.webp) | [Vulkan](skill_progression_captures/03-universal-vulkan.webp) |
| Locked Orion | [GL](skill_progression_captures/02-locked-orion.webp) | [Vulkan](skill_progression_captures/02-locked-orion-vulkan.webp) |
| Discipline selection | [GL](skill_progression_captures/07-discipline-selection.webp) | [Vulkan](skill_progression_captures/07-discipline-selection-vulkan.webp) |
| Newly unlocked Orion | [GL](skill_progression_captures/08-unlocked-orion.webp) | [Vulkan](skill_progression_captures/08-unlocked-orion-vulkan.webp) |
| Card node | [GL](skill_progression_captures/05-card-node.webp) | [Vulkan](skill_progression_captures/05-card-node-vulkan.webp) |
| Passive node | [GL](skill_progression_captures/06-passive-node.webp) | [Vulkan](skill_progression_captures/06-passive-node-vulkan.webp) |
| Tactical Archive upgrades | [GL](skill_progression_captures/09-card-upgrades.webp) | [Vulkan](skill_progression_captures/09-card-upgrades-vulkan.webp) |
| Shield preparation | [GL](skill_progression_captures/10-shield-preparation.webp) | [Vulkan](skill_progression_captures/10-shield-preparation-vulkan.webp) |
| Seven-card merchant | [GL](skill_progression_captures/11-seven-card-merchant.webp) | [Vulkan](skill_progression_captures/11-seven-card-merchant-vulkan.webp) |
| Compact merchant | [GL](skill_progression_captures/12-compact-merchant.webp) | [Vulkan](skill_progression_captures/12-compact-merchant-vulkan.webp) |
| Random Arsenal | [GL](skill_progression_captures/13-random-arsenal.webp) | [Vulkan](skill_progression_captures/13-random-arsenal-vulkan.webp) |
| Combat effects | [GL](skill_progression_captures/14-combat-effects.webp) | [Vulkan](skill_progression_captures/14-combat-effects-vulkan.webp) |
| Ship selection | [GL](skill_progression_captures/15-ship-selection.webp) | [Vulkan](skill_progression_captures/15-ship-selection-vulkan.webp) |
| Compact ship selection | [GL](skill_progression_captures/16-compact-ship-selection.webp) | [Vulkan](skill_progression_captures/16-compact-ship-selection-vulkan.webp) |

Reproduce the captures with `godot --path . --rendering-method gl_compatibility --script res://tools/capture_skill_progression.gd`. Use `--rendering-method mobile --rendering-driver vulkan` and append `-- vulkan` for the second renderer. The gameplay artwork comes from the existing repository. The skill grid geometry is rendered natively.
