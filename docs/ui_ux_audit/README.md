# Arcospace UI/UX and game design audit

**Audited build:** merged main `094bff8`, Godot 4.7.2, Windows. **Recommendation:** fix the first victory receipt, provide a digital route through Skills, and establish a compact layout that makes card decisions readable. All three can be addressed while keeping combat, progression and the existing holographic art direction intact.

Arcospace already gives a player meaningful tactical choices. A raised card lights the systems it affects, an enemy trap reveals itself at the moment it fires, and a permanent boon names its resource before commitment. The weakest points are the handoffs. The result screen hides what combat earned, the map labels banked upgrades “Deck”, and upgrading an off-screen card moves the collection back to the top. A player can make the right decision at every step and still lose track of what happened.

### Findings that should drive the next milestone

| Finding | Evidence | First change |
|---|---|---|
| A digital-only player cannot select the first skill node from the opening grid. This is the audit's **one P0**, scoped to that input path. | With 1 SP, directional keys and Enter selected nothing. Return was the sole enabled visible button. Pointer and touch could navigate. [Input trace](evidence.md#digital-navigation) | Give each region and connected node a focusable named target. Test a complete purchase using only digital inputs. |
| An ordinary victory awards 2 SP while the headline prominently displays **0 Card upgrades**. | The same receipt's Details showed +2 Skill Points, matching the ledger. [Headline](screenshots/victory.webp) · [Details](screenshots/victory-details.webp) | Show the actual earned progression reward on the principal surface and name its destination. |
| At 686 × 384 the seven-card merchant has **6.70 px** effect text, and battle discard labels measure **7.47 px**. | Shipped stretch still produces a 720-unit logical height. The merchant stays in its wide layout. [Merchant](screenshots/merchant-compact.webp) · [Combat](screenshots/combat-686.webp) | Choose layout using effective space. Prototype a compact stock list and a readable selected-card action sheet. |
| Multiple upgrades work, but the Archive loses the player's place. A full-deck swap also preselects the outgoing card. | One upgrade moved the gallery **380 → 0** while retaining the selected card; five credits were spent successfully. [Archive evidence](evidence.md#archive) | Anchor the scroll and name the selected card and both sides of any swap. |
| A strategic map can explain individual sites better than the operation as a whole. | The inspected Distress Signal explains exact rewards and requirements. A populated Warzone shows several concurrent engagements, facility states and routes around one aggregate objective. [PoI](screenshots/poi.webp) · [Warzone](screenshots/warzone.webp) | Add a frozen destination inspection and a summary of the next public consequence. Human testing should determine which alerts deserve priority. |

### What Should Be Preserved

Preserve the visible relationship between cards and ships, the distinct family cost shapes, the orbit map, the skippable fleet showcase, explicit PoI requirements, bankable upgrades and the boon’s permanent confirmation. Preserve the trap choreography in particular. In the compact reaction capture the attacker’s **Breach Charge** and the enemy’s revealed **Threat Response** remain separately readable. The game can explain the same sequence afterwards with a short event history. [Trap reveal](screenshots/trap-reveal.webp) · [Conditional forecast](screenshots/forecast.webp) · [Boon selection](screenshots/boon.webp)

### Ten highest-value changes

1. Show committed SP on the victory receipt and label the upgrade balance on the map.
2. Enable digital navigation throughout the skill graph.
3. Establish measurable compact layout and text/target rules across the existing components.
4. Keep Archive position and make every upgrade or swap identify its target.
5. Make combat inspection discoverable and pair public forecast values with payment.
6. Replace the compact seven-card row with a readable merchant comparison.
7. Make Inspect, Travel and the strategic clock explicit at a selected destination.
8. Explain the next consequential change in Starfront and Warzone.
9. Group combat effects by timing and provide a concise resolved-event history.
10. Add skill-branch landmarks, remembered views and contextual reference links.

Start with the small receipt and Archive fixes and the medium digital-navigation change. Then prove the shared layout policy in combat and the merchant before applying it elsewhere. Follow with progression, exploration and the tutorialized introductory campaign. The larger expenses are multimodal combat interaction, scalable typography across scenes and a replayable Academy. [Phased roadmap, effort and acceptance tests](implementation_roadmap.md)

### Platform and onboarding judgement

**Desktop.** At 1280 × 720 the card face and ship framing support fast play. A safe hold-to-inspect path exists but is easy to miss. Digital-only graph navigation, scroll restoration and transient feedback are more immediate problems than additional ornament. At ultrawide resolution the background can expand while the hand remains grouped. [Battle](screenshots/hand.webp) · [Ultrawide](screenshots/combat-2560.webp)

**Compact landscape.** The simulated display retained all six cards, but several frequently read labels became very small and a drawer status was visibly clipped. Larger touch targets, adaptive detail placement and text scaling need an actual phone test. The tests used native Windows GL Compatibility and Mobile Vulkan, plus simulated touch. Physical Android, controller ergonomics, sound mix and thermal performance remain unverified. [Renderer and measurement matrix](evidence.md)

**FTUE readiness.** Teach a first-time player how to inspect safely, forecast Shield/Hull consequences and recognize the usable reward before scripting a campaign around those actions. Teach advanced mechanics as they arise. The proposed Academy uses a known opening hand and predictable enemy actions, then removes guidance and asks for a prediction. [FTUE plan](ftue_proposal.md)

### Read the audit

| Document | Use it for |
|---|---|
| [Screen audit](screen_audit.md) and [player journeys](player_journeys.md) | Screen ownership, transitions, four task counts and successful interactions worth keeping |
| [22 prioritized findings](usability_issues.md) and [evidence](evidence.md) | Severity, reproduction, observed versus inferred impact, trade-offs, dependencies and validation |
| [Design system](design_system.md) and [eight visual concepts](concepts/README.md) | Reusable native components, information hierarchy, responsive behavior and before/proposed comparisons |
| [Research](research_sources.md) and [six game comparisons](reference_games.md) | Primary source links, specific applicable patterns and limits |
| [Capture gallery](screenshots/README.md) | 40 stills and one short Overdrive recording captured in Godot |
| [Implementation roadmap](implementation_roadmap.md) | Ranked work, relative effort and phased acceptance gates |

This is an expert audit with real rendered interactions, source inspection and deliberately staged states. Issue evidence is labeled; wireframes are untested concepts. The next research investment should observe new players' first reward, small-phone card decisions, returning captains and digital-only navigation. The report records both successful checks and unresolved local test observations. [Evidence and limitations](evidence.md)
