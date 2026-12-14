# First-Time User Experience and Guided Expedition

The opening begins in a real Starfront Defense expedition aboard Endeavour. It uses the Focus Presentation System and Tactical Selection from the merged UI foundation. [Audit proposal](https://github.com/RPGMaster2000/arcospace/blob/docs/ui-ux-audit/docs/ui_ux_audit/ftue_proposal.md)

## Profile and settings

- **Skip Tutorials** is available in ordinary Settings and from guided descriptors. It releases guidance immediately. The current expedition, hand, rewards and spending decisions remain with the player.
- A new local profile starts with just Endeavour available. Other ships remain visible with a lock reason. Successfully completing System 1 unlocks the rest of the fleet for future expeditions. Skip Tutorials also makes every ship selectable while enabled.
- The first launch migrates existing preferences or an existing expedition with the fleet already unlocked and tutorials skipped. Players can enable contextual lessons in Settings. Resuming a legacy expedition does not start the mandatory opening. Developer launches retain access to all ships.
- `user://tutorials.cfg` stores the preference, fleet availability, opening completion and acknowledged contextual lessons. The expedition file stores the current opening step and first-contact identity independently of rewards. An absent or unknown tutorial record permits ordinary gameplay.

## Opening route

1. Read the welcome and mission, then find the live ship, visible hostiles, homeworld and a Point of Interest. Select the highlighted hostile through ordinary map interaction. Touch uses single-tap travel; a hold inspects the marker.
2. Read the tactical briefing and enter combat using the normal action. Find Hull, Shields, turns, EMP, Systems Failure and the three reserves and producers before selecting the first card.
3. Use the actual card forecast to attack, restore Shields, repair genuine Hull damage, increase Reactor production, discard an unaffordable card and use Play Again. Choose the finishing attack independently.
4. Read the committed Salvage, Skill Points and Hull receipt. Use Develop Ship to enter Fleet Command, spend one Skill Point on its first connected Materials node, then upgrade Laser Burst in the Tactical Archive.
5. Return to the live system with the rest of the player’s resources and choices. Optional guidance is offered at relevant decision points during the remainder of the expedition.

## The authored encounter

The opening uses the normal System 1 generator with seed `88115`. The tutorial chooses the nearest visible standard hostile and uses a neutral battle environment for just that contact. The remaining map, travel time, strategic threats and reward rules come from the expedition. Each committed travel action advances the existing clock. The map rebases its movement clock during instructional focus.

| Beat | Player card or action | Scripted response | Expected result |
|---|---|---|---|
| Offense | Laser Burst | Laser Burst | The foe’s starting 4 Shields are removed and its Hull falls from 9 to 4. The response leaves a small Shield reserve. |
| Defense | Shield Recharge | Torpedo Salvo | Shields recover, then the foe’s ordinary Torpedo Salvo penetrates the remaining protection through excess damage. |
| Repair | Hull Patch | Shield Recharge | The Endeavour restores lost Hull while the foe rebuilds Shields. |
| Income | Reactor Upgrade | Hull Patch | The next normal turn includes improved Energy income. The foe repairs some of its earlier Hull damage. |
| Discard | Torpedo Salvo | Missile Team | The unaffordable card returns 3 Crew and is replaced by Breach Charge. |
| Extra action | Energy Surge | Ordinary AI once a normal enemy turn begins | The additional action retains the current round and adds no normal income. Torpedo Salvo and Siege Driver are available as independent finishing choices. |

Hand and replacement identities are authored from existing cards. The settled combat checkpoint restores temporary identities from the fixture’s allowlist as well as the ordinary pools. These identities stay in the battle hand and confer no ownership. Skipping releases the script and uses the ordinary deck, draws and AI going forward. The current hand remains the one the player was already using.

## Presentation and scheduling

`tutorial_lessons.gd` holds stable lesson IDs, headings, copy and opening transitions. `expedition_tutorial.gd` adapts those lessons to the current screens and authoritative observations. The same shared presenter resolves controls by semantic anchor, with real projected bounds for map objects and skill graph nodes. Guided card selection hands control to the existing tactical presenter and supplies an instruction and the currently permitted action. Opening and selecting never spend resources. Settlement, travel contact, recorded victory and committed progression advance their respective steps.

Only one instructional focus is presented at a time. Contextual hints are acknowledged per profile, wait for a usable control and a decision boundary, and share a cooldown. Longer explanations remain in the real Game Reference. Back can dismiss contextual instruction, open the real Settings menu during guided explanations, or return from Tactical Selection to the current step. Restored controls re-register from the live scene instead of retaining a screen coordinate. Missing anchors decline or defer the hint, and a lost opening interception target releases map restrictions.

## Validation and timing

`guided_expedition_test.gd` drives the real title, native map input, battle, Save & Quit, Continue, reward receipt, skill purchase and Archive upgrade. It exercises mouse input, keyboard Accept and simulated touch. `guided_lifecycle_test.gd` exercises early, combat and progression skips, invalid tutorial records and profile fleet persistence. `guided_context_test.gd` stages separate later-game decision points.

One headless automated journey reached the first resolved attack in 19.4 seconds, victory in 40.8 seconds, the first skill purchase in 41.5 seconds and the upgrade in 42.1 seconds. It returned to free exploration in 42.3 seconds after 52 deliberate inputs across 38 opening lesson cues. Those timings include runtime waits and automated input. Human reading time, comprehension and the five-to-eight-minute pacing target still need first-player playtesting.

[Coverage and outstanding validation](./coverage.md) · [Native visual evidence](./captures.md)
