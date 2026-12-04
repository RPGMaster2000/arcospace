# Implementation order and return on effort

The first acceptance gate is whether a player can read a card, inspect safely, spend their first SP and understand the reward they just earned. These changes can ship in slices. A new menu skin alone would leave all four problems in place.

### Ten highest-value changes

| Rank | Change | Why this order | Effort and acceptance |
|---|---|---|---|
| 1 | Show committed SP on the headline victory receipt. Name the map’s upgrade badge. | A frequent reward currently tells the wrong progression story at the point players learn it. | S · One grid win shows its actual SP, a legacy upgrade event shows its own allowance, EMP shows only applicable rewards. UX-21, 10. |
| 2 | Provide digital access to every region and skill node, with focus return. | Resolves a task blocker for digital-only input and creates reusable focus behavior. | M · From map to first purchase and back with four directions and Accept/Back. UX-01. |
| 3 | Base layout choices on effective size, density and text scale. Add screenshot/target checks with shipped stretch settings. | A single detection mistake affects multiple high-frequency screens and makes some tests misleading. | M · Compact policy actually activates at the chosen physical fixture and remains legible at all five sizes. UX-02, 03, 20. |
| 4 | Stabilize the Archive after spending. Name selected/incoming/outgoing cards. | Prevents disorientation and unintended deck changes with a localized gallery fix. | S/M · Spend five credits at the bottom of a filtered list and swap a card at capacity. UX-04, 08. |
| 5 | Make combat inspection discoverable and expose public cost/outcome on selection. | Protects a new player's first decision and benefits every subsequent turn. | M/L · First-time touchscreen and digital players inspect, cancel and play the intended card. UX-03, 05. |
| 6 | Replace the compact seven-card row with a readable stock list and pinned comparison. | Directly addresses the smallest measured effect text in the audit. | M · Compare two offers on real phones and correctly predict remaining Salvage. UX-02, 13, 18. |
| 7 | Separate remote inspection, travel and strategic time state. | Prevents an inspection attempt from becoming a consequential journey and clarifies waiting. | M · Inspect, travel and hold/wait without confusing or accidentally advancing time. UX-07. |
| 8 | Explain the next public strategic change and its consequence. | Warzone and Starfront use different win conditions yet both ask players to prioritize threats. | M · State why a site matters, how time advances and one consequence of ignoring it. UX-06, 14. |
| 9 | Organize active effects by timing with a readable boon row and resolved event history. | Helps advanced and returning players explain a chain while keeping hidden information private. | M · Reconstruct a Shield break, trap and boon release with audio/motion off. UX-09, 17. |
| 10 | Add branch landmarks, remembered location and context-sensitive learning. | Makes deliberate builds easier and supports a tutorial that uses the same terminology. | M for navigation, L for full Academy · Refind a planned node, explain income versus reserve and replay one lesson. UX-11, 12, 15. |

### Staged releases

| Phase | Deliverable | Dependencies and exit gate |
|---|---|---|
| 1 · Critical fixes | Correct receipt and badges, digital region/neighbor path, named Archive actions and scroll anchor. | Works with existing scenes. Cover save versions, grid overflow, focus and exactly-once purchases. Prioritize a small focused regression for each reproduced error. |
| 2 · Shared foundations | Extend existing skin roles, typography, output/density measurements, safe-area container, focus restoration and semantic labels. | Prove two vertical slices, merchant and card. Capture actual physical window sizes with default stretch and one enlarged-text setting. |
| 3 · Combat | Card selection/prediction, optional direct play, effects grouping, event receipts, permanent boon status. | Test scroll/hold/drag ambiguity, Play Again, uncertain outcomes, traps, EMP, environment locks and lethal sequences on both renderers. Preserve impact choreography. |
| 4 · Progression and preparation | Extend Archive scopes and comparisons, branch landmarks, station service duration, merchant list, reward destinations. | Use the same card and receipt model. Exercise consecutive allocations, seven/short/empty stock, full deck, locked card and temporary preparation. |
| 5 · Exploration and strategy | Destination inspect/travel, time-state cue, nearby-object list, strategic priority summary for each mode, public encounter risk. | Check ordinary exploration, Starfront, Warzone lattice and dynamic reinforcements with the clock frozen and running. |
| 6 · FTUE and reference | Ship one guided battle, contextual terms, skip/replay and direct return. Expand to subsequent Academy lessons after usability evidence. | First demonstrate basic controls and earned SP can be understood unaided. Test with first-time and returning players. |
| 7 · Validation and polish | Tune target size, high contrast, larger type, motion and sound, safe areas and ultrawide placement. | Physical low/mid-range Android, mouse/keyboard, gamepad, accessibility participants, multi-session expeditions. Audit remain-open issues and publish validation evidence. |

**Quick improvements:** receipt data, explicit badge nouns, paid-offer wording, disabled reasons and restored gallery anchor. **Architectural work:** shared responsive measurement, multimodal selection, semantic event model and context-preserving navigation. **Polish after validation:** additional glow, richer boon arrival and more elaborate transitions. Relative effort assumes current Godot components are extended. Team estimates and device budgets are still needed.
