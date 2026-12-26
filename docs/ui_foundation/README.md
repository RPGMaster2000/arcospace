# UI Foundation & Tactical Focus

This milestone starts from `094bff8` and uses the findings and native captures from [UI/UX audit PR #155](https://github.com/RPGMaster2000/arcospace/pull/155). The audit branch remains separate. [Implementation tracker](./tracker.md) · [Native visual comparisons](./captures.md)

## Tactical Selection

A tap, click or Accept on a hand card opens a review. The card rises from its slot toward the left side, with a larger copy of its original art and face. The descriptor lists payment, public forecast changes and the available actions. The six hand slots stay accessible for switching. Back or a tap outside the descriptor and hand dismisses the review. Play Card, Arm Trap, Disarm and Discard use the same action handlers as Direct Play. Select Target opens the existing replacement picker and Cancel returns to the selected card. Inspect uses the full card inspector, which returns to the review.

The `Card Interaction` preference lives alongside the existing local presentation preferences. New installations and profiles without an explicit mode default to Direct Play; previously saved choices are preserved. Direct Play keeps immediate play, the standard discard control and the safe hold preview. The opening expedition teaches the active mode rather than forcing Tactical Selection; an optional hold or inspection never commits a card. Both modes wait for the opening turn and its presentation to settle before the hand accepts live input.

`battle_card_focus.gd` holds the selected slot and authored card reference. On commitment it validates both against the live hand, releases the visual immediately and invokes the existing action. `CombatForecast.predict` operates on detached, public ship states and the current modifier context. It accounts for payment, conditional outcomes and environmental restrictions. Hand effects and unknown reactions are described as limitations. An incomplete traversal reports only sampled possibilities. Armed and discarded traps use their existing explicit actions and descriptions. Selection and forecast consume no draw or combat RNG.

## Shared presentation

`responsive_metrics.gd` measures physical window output against the logical stretched canvas. It supplies safe bounds, effective scale, available aspect, compact/standard/wide modes and minimum rendered-size conversions. It accepts a content text-scale multiplier for future settings and a mobile DPI value when the platform reports one. The compact threshold uses physical safe output under 500 px high or 750 px wide. The wide threshold is a safe aspect of 2.05 or higher. Physical Android density and reachability still require device verification.

The focus descriptor uses the existing holographic panel, button and typography system. `holographic/skin.gd` provides primary, secondary and consequential action roles, author-defined resource colors, spacing and default focus motion. Disabled action explanations appear as text. Outlines mark keyboard focus or an explicitly guided target, and selection retains a separate card accent. Essential text reflows in a scrollable body with a fixed action footer. The enlarged card raises the text size where its full authored effect fits.

## Future FTUE contract

Attach one `FocusPresentation` to the current screen. Register Controls using `register_target(id, control)`. Battle provides `combat.player.energy`, `combat.player.reactor`, `combat.enemy.shields`, `combat.player.hull`, other resource and production names, `combat.overdrive` when present, and `combat.hand.slot_0` through `combat.hand.slot_5`. The control supplies live bounds. Registrations are weak references. A missing or hidden requested target makes `present` return false, and a lost live target dismisses the presentation.

Call `present(options)` with these fields as needed.

| Field | Purpose |
|---|---|
| `targets` | Semantic controls to highlight. The optional foreground visual animates from the first target. |
| `allowed` | Semantic controls that can receive real pointer or digital input during tactical or restricted focus. |
| `policy` | `INFORMATIONAL` allows the background, `TACTICAL` allows named controls and outside dismissal, and `RESTRICTED` allows named controls and descriptor actions. |
| `title`, `rows` | Heading and a list of dictionaries with `text` and an optional `color`. |
| `actions` | List of dictionaries with `text`, `run` Callable and optional `role`, `disabled` and `reason`. |
| `opacity`, `outline` | Backdrop dimming and optional target outline, independent of input policy. |
| `duration`, `exit_duration` | Context-specific motion durations. The global Minimal motion preference applies. |

Use the screen’s existing action handlers and subscribe to resolved gameplay events such as `Board.action_finished` to advance a lesson. Call `present` again to move to another target in the same presentation. Call `dismiss` to close and restore the previous focus owner. For a scene exit or committed action, `dismiss(false, false)` immediately removes the layer and leaves focus routing to the caller. A caller can supply a `covered` predicate for a higher modal. If a target is missing, skip that step or retry once its screen reports readiness. Skip can call `dismiss` directly.

With developer access enabled, open **Battle Menu → DEV: Guided Focus**. The walkthrough demonstrates live Energy, Reactor income, enemy Shields and a restricted hand slot. Using the allowed slot opens ordinary Tactical Selection.

## Validation

`tests/tactical_card_selection_test.gd` covers the five shipping stretch fixtures, semantic anchor lifecycle, ownership and input policy, keyboard Back, simulated touch, forecast and RNG parity, rapid animated switching, disabled payment, discards, normal card commitments, Play Again, trap arming, target cancellation and Direct Play. `tests/ui_foundation_progression_test.gd` covers committed victory rewards, labels and progression feedback, a deliberate deck swap, durable paid offers and a pointer-free skill purchase. Both run headless and in the recurring GL and Mobile rendered matrix. Existing Direct Play tests select that preference explicitly and retain their gameplay assertions.

Use the usual `tools/run_regressions.py` and `tools/run_rendered_regressions.py` runners. The rendered fixtures save WebP captures in `.godot/testlogs/ui-foundation`. [Validation measurements and captures](./captures.md)

The local headless run exercised 242 scripts. The outpost layout and legacy Direct Play discard regressions passed on focused reruns after their fixes. Both native renderers passed the 91-check tactical suite. The progression fixture adds an exact Archive scroll-offset assertion alongside the keyboard purchase and Develop Ship flows.
