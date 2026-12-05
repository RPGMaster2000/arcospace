# Command Center

Command Center opens from the strategic map. Its three tabs share a header, balances, one Return control and the same focus scope. The victory receipt's **Develop Ship** opens Engineering directly. The map's Hull information links to Ship Status alongside field repairs. Purchased card nodes can link directly to the owned card in Tactical Archive. Contextual offer and legacy deck paths use the shared card viewer where their own overlays or older progression rules apply.

## Architecture and data

- `command_center.gd` mounts the shared Engineering and Archive content in one CanvasLayer and restores it to its original layer when closing. Tab switches retain graph selection, pan and zoom, card filters and scroll, and ship orientation. Ordinary reopening restores the last tab for the current expedition. Context belongs to the running scene.
- `ship_status_model.gd` calls `ExpeditionState.configure_player_start` with a detached setup. Battle entry calls the same method before consuming preparations and applying opponent-specific Warzone packages. The diagnostic headline values describe battle entry before encounter-specific changes and normal turn income.
- Expedition Hull comes from the live ledger. Hull capacity and permanent producer changes come from the authoritative ship profile, station upgrades and purchased nodes. The readout shows authored contributing nodes where attribution exists and net pending reserve or Shield adjustments where the save only stores aggregated modifiers. Purchased Shield Preparation and eligible Warzone packages are identified by their duration. Major Boon ability details use the existing definitions and assignment.
- Engineering uses the authored skill graph, eligibility checks and ordinary purchases. The inspector shows prerequisites, costs, card previews and before-and-after values for stat nodes. Optional route tracing finds one legal connection through the live purchased network. A purchase illuminates the node and its acquired links and pulses the Archive entitlement counter.
- Tactical Archive pairs the existing card gallery with a selected card and a scrollable effects comparison. Scope, family, tier, effect, sort and search controls operate on actual card identities. The comparison uses the game's authored upgrade effects and existing effect formatter. A full-deck swap displays both card faces, requires an outgoing identity, and excludes protected signature cards. Cancel keeps the incoming card selected. Expanded composition shows active-deck family, tier and role distribution.
- The guided progression keeps its saved step IDs and checks the committed skill and card-upgrade state. The live tab, selected graph, purchase, selected card, upgrade and Return controls provide focus bounds. **Develop Ship** enters Engineering and the guided upgrade stays inside Command Center.

## Visual and interaction decisions

The vessel sits inside a transparent 3D viewport with a projection grid, position ticks and integrity and Shield annotations. The UI uses the game's original hulls, card frames, family accents, font and acquisition sounds. The Command Center entrance takes about 300 ms, the tab reveal 200 ms and card selection 120 ms at standard motion. Minimal motion updates immediately. The selected tab stays visually distinct during a reveal. Tab and directional focus work alongside mouse and touch input. Shoulder buttons switch tabs, and Back returns from nested inspection before closing the workspace.

The native passes refined the model framing, reduced Ship Status decoration at small output sizes, moved essential Archive copy beside the selected face and reduced the compact gallery to at most two columns. The shell uses the existing safe insets and output metrics. At 686 × 384, a 28-unit essential-text setting yields about 15 output pixels, and a 75-unit tab or diagnostic selector yields about 40 output pixels. The selected card's authored face supplements the separately scaled effects text. The guide and fixtures use the shipping canvas stretch configuration.

See [reference notes](./references.md) and [native screenshots and recording](./evidence.md).

## Verification and performance scope

The Command Center disables its only ship preview when another tab is active. The compact fixture renders the preview at a reduced backing resolution. Archive portrait controls reserve their positions before materializing the visible authored card faces and nearby rows. The first visits do additional renderer and layout work. The native CPU dispatch timings in the evidence report measure repeated tab selections after both workspaces have initialized.

The desktop fixtures exercise real mouse events in the guided expedition, keyboard graph and purchase navigation in the UI Foundation regression, and a simulated touchscreen drag in Ship Status. Physical Android performance, density, cutouts, reachability, thermal behavior and human usability remain open. Dedicated gamepad hardware testing remains open.

The local regression runner covers the existing gameplay suite and the targeted Command Center fixture. The recurring GitHub workflow includes the new fixture in the GL Compatibility and Mobile Vulkan suites.
