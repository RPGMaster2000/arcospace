# Audit implementation tracker

| Audit finding | Status | Evidence and remaining work |
|---|---|---|
| UX-01 · Digital skill navigation | Resolved in the audited flow | Digital input enters a discipline, traverses links, reads locked states and purchases a legal node. Back restores graph or overview focus. The existing touch, pan and pinch regression remains in the suite. |
| UX-02 · Compact text | Partially resolved | The floating card and descriptor meet the compact target in the representative offense fixture. The original folded hand and screens outside this milestone still use their existing type scales. Exceptionally long cards can use the scrollable descriptor and Inspector. |
| UX-03 · Compact touch targets | Requires physical-device validation | Compact descriptor actions measure 40 output px on the 686 × 384 desktop fixture. Mobile sizing uses reported DPI when available. Hardware tests should cover density, reachability and cutouts. |
| UX-04 · Archive resets after an upgrade | Resolved | Stable card identities preserve the selected card and scroll anchor, with selected-card visibility taking precedence if they conflict. Consecutive upgrades preserve the collection, filters and sort. |
| UX-08 · Implicit outgoing card on deck swap | Resolved | A full deck requires a deliberate outgoing choice. The swap names both cards and shows the resulting capacity. Signature cards remain protected. |
| UX-10 · Progression labels and reward route | Resolved in the audited surfaces | Map and Archive separate Skill Points, upgrades, capacity and ownership. The victory receipt offers Develop Ship only on a legal continuation. |
| UX-13 · Paid Arsenal displayed at zero cost | Resolved | Paid offers show the committed Salvage and label each card Included. Focus alone leaves selection empty. The transaction persists through the existing save codec. |
| UX-18 · Service duration | Resolved for service copy | Repair, next-battle Shields, expedition effects and banked progression use their respective duration labels. The wider merchant redesign is deferred. |
| UX-21 · Victory headline omits Skill Points | Resolved | The receipt uses committed balance changes and distinguishes banked amounts. Legacy immediate upgrades and completed-grid awards remain conditional. |
| Combat startup inspection | Resolved in the battle input lifecycle | Direct Play and Tactical Selection share the opening-turn readiness gate. Legacy inspection tests exercise the ready state on renderer startup. |
| Warzone lattice projected width | Investigated · no renderer change | The focused native Windows GL and Mobile Vulkan lattice test passed on Intel Arc. Both Linux software-rendered lanes passed on the first PR run. Keep the lattice regression in the matrix. [Initial CI run](https://github.com/RPGMaster2000/arcospace/actions/runs/47322634905) |
| Remaining audit roadmap and FTUE lessons | Deferred | The shared presenter and developer walkthrough are available for the next milestone. |

## Command Center follow-up

| Audit finding | Command Center coverage |
|---|---|
| UX-01 · Digital skill navigation | Shared tab navigation, graph focus restoration, contextual inspection and optional route highlighting. |
| UX-02 and UX-03 · Compact text and targets | Output-aware tab, descriptor and action sizing at 686 × 384. Device density and reachability remain open. |
| UX-04 · Archive resets | Card identity and scroll anchor survive upgrades. Filters and sorting persist across tabs. |
| UX-08 · Implicit outgoing card | Both card faces appear after an explicit outgoing choice. Cancel preserves the incoming identity. |
| UX-10 and UX-21 · Progression route and reward accounting | Map Command Center entry, direct Engineering from the receipt, and Archive entitlement feedback. |

[Native Command Center evidence](../command_center/evidence.md)
