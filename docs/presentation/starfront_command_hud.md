# Starfront command HUD

The approved mockup is a direction for the physical Starfront overview, not a new game mode or a change to rules.

- Top left: system identity and faction with the three familiar battle reserves and production rates. Lighter chamfered procedural frame, shared tactical typography.
- Top right: current objective and the existing segmented pressure readout. Preserve actual pressure thresholds and mission transitions.
- Top center: the original FTL action is absent until the authoritative can_jump() condition is true, then appears centered as FTL JUMP. Liberation and eligibility are separate facts.
- Lower left: Hull and Shields as adjacent readouts; actual segmented Hull meter; smaller purple EMP status underneath. EMP is next-battle status, not a new charge mechanic. Shields remain the next-battle reserve rather than an invented percentage.
- Lower right: separate compact gold Salvage chip (22px value typography versus ordinary 20px), turret count above it, original utility controls and globe in one dock. No duplicate actions.
- Homeworld: lighter angled frame, exact integrity and existing Defenses button.
- The diagnostic FPS overlay in the screenshot is not an authored HUD component and is not included.
- Focus panels return to the existing compact arrangement (including Salvage) to retain space for PoI actions and mandatory encounter briefings. Exploration and Warzone use their previous arrangements.
- Map exclusion rectangles continue to be derived from live visible panels, including the new objective and contextual jump button. Compact layouts can use a second vertical lane when necessary.

Testing: defense_hud_layout_test, stage09d_ui_test and faction_presentation_test updated for the intentional layout contract. Existing resource, camera, navigation, modal and deterministic Save checks remain relevant. No Godot renderer is available in this chat; native screenshots and Android device validation remain required.
