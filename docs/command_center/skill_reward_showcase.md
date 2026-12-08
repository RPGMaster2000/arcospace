# Skill tree reward showcase

The Engineering panel keeps the existing 30% width allocation, graph, selection, purchase and route-tracing logic. It now adapts its content to each selected reward.

- Card nodes display the actual shared battle-card portrait immediately, with optional activation for enlarged inspection. Purchased nodes show the owned upgrade version and equipment status.
- Permanent stat nodes emphasize the numeric increment, resource icon and current-to-proposed permanent total. Purchased nodes show the current total without applying the increment a second time. Temporary PoI bonuses, penalties, purchased Shields and other battle preparation are deliberately excluded.
- Passive and expedition rewards emphasize their numeric effect and retain the authored trigger description.
- Power Core lists the permanent production totals and possible changes; it retains the existing explicit family-choice transaction.
- Locked nodes and locked disciplines can be inspected without buying. The existing route algorithm provides the number of required SP and current affordability; authored prerequisites are named separately.
- The development overview and discipline start positions display acquired-node progress, unlocked disciplines, permanent stat bonuses and the next ship milestone. The discipline summary counts only its own purchased nodes.
- Purchase and upgrade entitlement actions stay outside the reward scroll. The portrait uses the existing renderer and scales within available width; short displays can scroll or open the enlarged card. No new textures, skill definitions, currency rules or save fields are introduced.

The original card-node diamonds and capstone shapes remain unchanged. The compact skill-grid regression now exercises reward types, locked previews, owned upgrade previews, permanent values and snapshot immutability. Existing Command Center and acquisition regressions continue to cover the surrounding lifecycle. Actual in-game visual polish and physical touch testing remain necessary.
