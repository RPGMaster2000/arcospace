# A shared bridge for combat, navigation and engineering

The strongest existing components are the chamfered holographic frame, segmented meters, card face, selected-card raise and faction/ship silhouettes. Consolidate their conventions in the existing Godot skin and presentation helpers. Keep each scene responsible for its own decisions and each gameplay system responsible for its own state.

### Information hierarchy

| Always in combat | When relevant | On inspect | Private or explicitly requested |
|---|---|---|---|
| Actor, round, both Hull/Shield totals, own reserves and income, six card identities, affordability, menu | Selected payment and public consequence, replacement target, Play Again, active beam, environment rule currently affecting a card, own charged/released boon, EMP ready | Full conditional text, upgrade levels, active effects and sources, current production changes, previous resolution | Full reference and event history on request. Unrevealed opposing hands, future RNG and armed trap identities remain private. |

On the map put objective, own location and strategic time state first. On a selection surface put the named choice and consequence adjacent to the commit action. On a receipt put actual gains first, followed by new opportunities and optional detail.

### Godot component contracts for implementation

| Extend | Proposed responsibility and states | Examples and checks |
|---|---|---|
| [Skin settings](../../scripts/ui/holographic/skin_settings.gd), [skin](../../scripts/ui/holographic/skin.gd) and [encounter presentation](../../scripts/ui/encounter_presentation.gd) | Use one Theme variation per role. Surface, inset, selected, focus, warning and reward are semantic tokens. A transient hover must remain distinguishable from a permanent selection. | Retain cyan edge, dark backing and restrained chamfers. Use brighter white double outline for keyboard focus, a check plus accent for selected, a lock plus reason for locked. Positive and negative deltas carry signs and words. |
| System glyphs, card motifs and [skill icons](../../scripts/ui/skill_icons.gd) | Keep resource ID, icon, full name, short label and producer together. Separate resource identity from faction hostility and rarity. | In the current skin Materials is salmon, Energy blue, Crew green. Keep square/diamond/circle cues on cards. Say “Reactor · +3 Energy per turn” where space permits. A red Materials card does not indicate danger. |
| Holographic button and modal shells | Emphasize one primary commit per decision. Navigation, inspection and dismissal get quieter treatments. Disabled actions still expose reasons to touch and digital focus. | “Swap X for Y”, “Link Reactor permanently”, “Already owned”, “Need 4 more Salvage”. Preserve focus owner, scroll anchor and logical selection ID across an overlay. Back first closes topmost scope. |
| [Card gallery](../../scripts/ui/card_gallery.gd), [inspector](../../scripts/ui/card_inspector.gd) and [battle inspection](../../scripts/ui/card_inspection.gd) | Share the same read model for printed cost, actual payment, current level and next changed values. Each context supplies its legal actions. | Gallery key comprises card ID, filter, sort and first visible ID/offset. A purchase can change eligibility while the same neighbor stays visible. Focus, selected, equipped and owned each have their own treatment. |
| [Battle effect rows](../../scripts/ui/battle_effect_rows.gd) and [result presentation](../../scripts/ui/result_sequence.gd) | Read public resolved event and committed reward data. Use source, target, delta, timing and lifecycle fields. | Same boon row in HUD and drawer. One receipt formatter for SP, Salvage, preparations and grid exhaustion. Visible summary and Details must agree. |
| [Shared motion](../../scripts/ui/holographic/motion.gd) | Keep hover/press, acquisition, warning and terminal sequences distinct. Support Standard, Reduced and instant readable end state as appropriate. | Existing skin specifies 0.12 s hover, 0.09 s press, 0.23 s panel, 0.42 s transition. Use as starting tokens. Keep decisive cues in text/icons with animation and audio disabled. |

### Sizing and responsive behavior

Use **effective available output and density**, safe insets, chosen text scale and minimum child size to select layout. The same 720-unit logical height was observed across every tested window. A condition on that height alone cannot distinguish the 384-pixel-tall case. Keep one data model and one set of actions while containers change orientation, hide nonessential chrome or present a selected-detail sheet.

| Mode | Proposed arrangement | Acceptance boundary |
|---|---|---|
| Compact landscape | Six cost/family/name slots with readable selected-card detail. Use a short merchant list and pinned price. Let map details replace one side region and dismiss with Back. Provide list navigation for node graphs. | Start from the 686 and 960 captures. Use actual device dp for touch, with 48 dp targets as the default proposal. Enlarge hit areas only if they do not capture a neighbor's action. Test display cutouts on either side. |
| Standard | Keep the stable hand, ships and side systems. Use anchored detail beside the Archive list and a wide merchant gallery where effects fit. | At 1280 × 720, review at 100% and larger text. Reserve space for two-line card names, three-digit reserves, disabled reasons and localized labels. |
| Wide and ultrawide | Keep hand and combat decision in a bounded central region. Let atmospheric scenery extend. Put secondary inspection adjacent to its anchor. | At 1920 × 1080 and 2560 × 1080, the cost, affected system and confirmation should be readable without scanning opposite ends of the window. |

**Prototype tokens**, subject to distance and device testing. Use 4/8/12/16/24 logical-unit spacing steps. At 1280 × 720 start body at 18, action at 18–20, screen headings at 26–30, supporting metadata at 15–16. For compact mode start essential effect text around 14–16 **rendered** px in the 686 fixture, then calibrate with device reading distance and a 100/125/150% text-scale prototype. Use left-aligned text, two-line wrap before ellipsis, stable numeric alignment, independent scroll areas and a pinned action bar. Avoid a fixed card-height promise when text scale increases. Compare text against the composited backdrop, including over bright stars. Test a solid/high-contrast backing and target 4.5:1 for ordinary text as a starting acceptance criterion. No screenshot here certifies compliance. [Accessibility references](research_sources.md)

### Common input rules

- Pointer or touch selects safely wherever exploration of alternatives matters. An explicit commit action names the consequence. Keep experienced direct play optional and conspicuous, with right-click and hold as shortcuts.
- Digital focus moves in reading order in lists, and by graph adjacency in a tree. Provide named neighbors when a spatial direction is ambiguous. Show off-screen focus by scrolling or centering it. Never trap focus behind a modal.
- Keep panning and pinching separate from selection. Provide focusable zoom, fit and destination alternatives. Cancel activation after a drag. Reducing motion must preserve timing meaning and the ability to identify a terminal event.
- A permanent choice merits one named confirmation. A reversible allocation needs a legible before/after, with no recurring “Are you sure?” Reserve extra confirmation for replacing a save or a comparable irreversible decision.

[Eight screen concepts and implementation notes](concepts/README.md)
