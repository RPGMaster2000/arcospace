# Evidence and reproducibility

**Revision** `094bff8efaaa17e2eda95830d41ef18a5457be46`, verified against remote main. Godot 4.7.2 stable on Windows with an NVIDIA GeForce RTX 3080. GL Compatibility used OpenGL 3.3, Mobile used the Vulkan driver. All new renders used isolated APPDATA/LOCALAPPDATA; gameplay state was in memory or a disposable test save. No production scene was edited. Audio used the Dummy driver. Staged fixtures serve to expose a UI state and cannot estimate normal expedition frequencies.

### Render and measurement matrix

The game uses a 1280 × 720 canvas-items design size with aspect expand. The audit changed the native window size and retained that shipping stretch configuration. The existing skill and enemy capture tools also vary logical canvas size in their own focused fixtures. Both are legitimate tests of different conditions.

| Actual output | Measured logical viewport | Vertical scale | GL Compatibility | Mobile Vulkan |
|---|---|---|---|---|
| 686 × 384 | 1286 × 720 | 0.5333 | [Grid](screenshots/grid-686.webp), [merchant](screenshots/merchant-compact.webp), [ship](screenshots/ship.webp) | [Combat and player drawer](screenshots/combat-686.webp) |
| 960 × 540 | 1280 × 720 | 0.75 | Skill overview | [Combat and player drawer](screenshots/combat-960.webp) |
| 1280 × 720 | 1280 × 720 | 1 | Title, map modes, card interactions, Archive, station, conditional inspection and results | [Battle](screenshots/hand.webp), [boon](screenshots/boon.webp), [briefing](screenshots/briefing.webp), passives and release |
| 1920 × 1080 | 1280 × 720 | 1.5 | Skill overview | [Combat and player drawer](screenshots/combat-1920.webp) |
| 2560 × 1080 | 1706 × 720 | 1.5 | Skill overview | [Combat and player drawer](screenshots/combat-2560.webp) |

**Method.** For visible Control/Label/Button nodes we sampled the global canvas transform composed with the root final transform after layout and rendering. Bounds below are screen pixels. Font sizes refer to configured em size after transformation, not measured glyph ink height. Underlying visible-in-tree nodes can be occluded by an overlay. Only controls cross-checked against the screenshot are reported. Density, finger error rate, visual acuity and viewing distance were not measured.

| State and reproduction | Sample | Measured output |
|---|---|---|
| 686, Open Visible Merchant. Select Structural Reclamation. | Other seven-card faces / price captions / Confirm Purchase | Effect text 6.70 px, prices 8.00 px. Confirm 109.4 × 32.0 px. |
| 686, developed Callisto, player effects open | Shield Reflection text / discard row / drawer handle | 8.53 px body, 7.47 px discard label, 23.5 px discard height. Handle 17.1 × 25.6 px. Header round text 6.40 px. |
| 686, overview after discipline selection | Return / guidance | Return 43.7 × 24.5 px. Guidance and Return text 8.00 px. |
| 686, Thunderbolt selected | Hull 28 / Reactor 3 | Both configured text sizes render at 9.07 px. |
| Compact merchant layout decision | In the active card-management screen, compact uses shade height below 480 | Actual logical height 720 at 686. The seven simultaneous portraits and unused space are visible in the capture. [Layout implementation](../../scripts/ui/card_management_screen.gd) |

A small [machine-readable extract](observations.json) contains the live measurements and fixture traces used here.

### Archive

Seed 88115, Thunderbolt. Grant SP in a disposable fixture, purchase five reachable ship nodes, open the Archive with five earned opportunities, set scroll offset 380, select Weapons Requisition, activate Upgrade. Logged **380 → 0** scroll, **5 → 4** credits and selected **Weapons Requisition+**. Continue allocating eligible levels and the fifth spend leaves zero banked. The count excludes time spent looking for the next card. The source rebuilds the list with a retained selected ID and resets the scroll in `set_cards`. [Deck viewer](../../scripts/ui/deck_viewer.gd) · [Gallery](../../scripts/ui/card_gallery.gd)

### Digital navigation

Create a fresh Thunderbolt expedition, add one SP and open Skills. With no pointer input, send Right, Down, Left, Up, Enter. Region and selected ID both remained empty. Enumerating enabled visible buttons found only Return. Canvas focus mode was 0. The drawing surface implements mouse and touch event branches and has no direction/accept node traversal. The separate rendered skill regression did select a locked region by touch, a tree by mouse and exercised pinch, pan and purchase. No physical controller was connected. [Canvas](../../scripts/ui/skill_grid_canvas.gd) · [Input regression](../../tests/skill_grid_ui_test.gd)

### Reward verification

Seed 88115, Thunderbolt, first Exploration battle, battle seed 35219. Set enemy Hull to zero in the disposable fixture, let the ordinary winner/commit/presentation path finish, then open Details. Logged **earned 2 SP, unspent balance 2, credits 0**. The principal receipt shows **10 Salvage, 28 Hull, 1 battle won, 0 Card upgrades**. Details carries the SP. The renderer builds a fixed fourth tile from the legacy available-upgrades field. The reward itself was correctly committed. [Headline receipt](screenshots/victory.webp) · [Details](screenshots/victory-details.webp) · [Result presenter](../../scripts/ui/result_sequence.gd)

### Interaction samples and coverage limits

- **Native play.** A Thunderbolt–AXIOM-7 encounter played through the live board from the above battle seed. A scripted policy selected affordable cards or discarded, with the regular enemy resolver. Thirteen accepted player decisions ended in defeat in round 9. Time scale was increased after inspection for this sample. It supplies outcome evidence, not animation-duration or balance measurements. [Defeat](screenshots/defeat.webp)
- **Input and strategic state.** In seed 42042 a 0.65 s simulated touch hold opened a read-only Distress Signal. A separate gesture regression covered drag cancellation and pinch. From the title both simulated touch and mouse were used. Developer Test Launch reached System 4 Warzone, seed 19, a legal 42-node Endeavour preset. The grid was inspected at zero, five and 42 purchased nodes. [PoI](screenshots/poi.webp) · [Warzone](screenshots/warzone.webp) · [Developed tree](screenshots/deep-grid.webp)
- **Developed combat.** Seed 15011, Callisto, Reactor linked, developed enemy with a public passive, battle seed 88231. Reserves and enemy Hull were staged to demonstrate both modes. Normal activation and release handlers produced the tested states. The two releases used separate staged ready opportunities. [Attack](screenshots/release.webp) · [Shields](screenshots/defensive-release.webp) · [Cooldown](screenshots/cooldown.webp)
- **Motion sample.** Twenty native frames, 768 × 432 derivative of a 1280 × 720 Vulkan window, preserve measured inter-frame timing across about 1.2 s of an Overdrive charge. This is a review clip, not frame-time profiling. [Charge clip](screenshots/charge-motion.webp)
- **Passing focused checks.** Cinematic touch, Starfront gestures, skill-grid input, expedition resume and reactive trap hand reported zero failures. Skill and enemy native capture scenarios completed with zero capture failures. Some standalone Godot runs printed object-leak warnings on exit.
- **Follow-up after startup.** The GL tactical-preview regression initially missed the hold and then accessed a missing inspector. The GL card-inspection run initially missed two unaffordable-card assertions. A controlled rerun with battle cinematics and HUD boot disabled passed **44/44 tactical-preview**, **2,127/2,127 card-inspection** and **268/268 result-animation** checks. The unaided native walk also reached both inspection layers. Investigate how input readiness is signaled during startup. These runs do not establish an always-broken hold gesture. The result suite included separate EMP and Systems Failure receipts. [EMP](screenshots/emp.webp) · [Systems Failure](screenshots/systems-failure.webp)
- **Reproduced renderer diagnostic.** Two Vulkan Warzone lattice runs each failed the projected-width assertion, with samples of 2, 3 and 4 px. The isolated rerun completed 103 checks with one failure. All other assertions in that run passed. The audit did not change the renderer or the test, and did not run the entire gameplay regression matrix.
- **Untested.** Android hardware, density/insets, thermal performance, screen readers, physical gamepad, live sound mix, human first-session comprehension, prevalence of marker occlusion, and longitudinal resume. The four journeys combine live and staged segments. No usability-study averages, device performance numbers or accessibility certification are inferred.

[Screen findings](screen_audit.md) · [Issue register](usability_issues.md) · [Capture index](screenshots/README.md)
