# Four player journeys

The counts below are **task walkthroughs**, not measured participant averages. One major interaction means an intentional choose, hold, open, confirm or close. A hold including release counts once. A major transition changes working surface, including a modal that takes control. Scrolling, automatic reveals, variable combat actions and optional comparison are identified separately. Counts describe the named route, not every possible play style. The seeds, inputs and limitations are in [evidence](evidence.md).

### A. First expedition

Counting from the settled title, a representative route uses **16 deliberate interactions plus combat decisions**. Advance title (1), choose adjacent ship (2), Begin Expedition (3), travel to a battle marker (4), Enter Combat (5), hold a card (6), Inspect (7), close full inspection (8), dismiss forecast (9), Star System from victory (10), open Skills (11), select starting discipline (12), select an accessible node (13), purchase (14), Return (15), open Deck (16). Selecting an eligible card, upgrading and returning to exploration bring the total to **19**. The first early tap that skips the logo animation, scrolling, travel interruption and optional PoI inspection are excluded.

The route has **12 surface changes** if title → fleet, fleet → map, map → briefing, briefing → board, board → forecast, forecast → full inspector, inspector → forecast, forecast → board, result → map, map → grid, grid → map and map → Archive are counted. The final Archive → map makes 13. The internal detailed tree and automated result reveal are excluded by this convention. The recorded live fight ended in defeat after 13 player decisions in nine rounds. A separate staged victory supplied the success-path evidence. This route was assembled across fixtures.

The largest teaching gap is at the first voluntary touch. Players must already know which press is safe. The next gap is at the reward handoff. A node earns an upgrade, then “Deck 1” names a different place. Preserve automatic banking and give the receipt an optional path to the spendable reward. [Forecast](screenshots/forecast.webp) · [Tree](screenshots/tree.webp)

### B. Developed expedition

A representative route has **29 deliberate interactions** before variable battle actions. Remote inspect and close (2), open Skills, select discipline and node, purchase, Return (5), open Archive (1), select three eligible cards and spend five credits as 2 + 2 + 1 (8), select an owned unequipped card, open outgoing list, choose replacement, swap, Return (5), travel to the outpost, buy one directly priced preparation and return (3), travel to a difficult enemy and Enter Combat (2), open effects, review and close (2), Star System after victory (1). Inspecting player effects in battle occurs only when that surface is legally available. Opening an extra card comparison or stopping at a discovery adds interactions.

That route crosses **12 major surface boundaries** when counting map ↔ remote preview, grid, Archive and station (8), briefing → battle including arrival at briefing (2), battle ↔ drawer (2). The concluding result → map is a thirteenth. Combat combinations such as Play Again or Choose Replacement add action- and target-specific steps. Hidden enemy intentions are excluded.

Five credits were successfully spent through the real management handlers. One upgrade moved the gallery 380 logical pixels. Opening Inspect → Next upgrade → Close adds three actions per separately reviewed identity, or nine for three cards. Full-deck replacement protects signatures but defaults an outgoing choice. Its two card names belong together. Buying preparation is easier because the station shows the next price in place. [Archive](screenshots/archive.webp) · [Station](screenshots/station.webp)

### C. End of System 1

A minimum decision trace, starting **after the objective resolves**, has **8 deliberate interactions plus the surrounding battles**. Select a production family and confirm its permanent link (2), engage FTL (1), enter a next-system encounter and confirm combat (2), open player drawer, open Overdrive menu and choose a mode (3). The opponent’s turn and automatic release take no input. One normal card action remains available. Reopening the drawer if closed to inspect cooldown adds one. Alternative strategic departures and travel insert steps.

Major contexts are completion → boon → strategic map → next system → briefing → board → drawer/menu → board, **seven transitions** using drawer/menu as one ability surface. The actual developed battle was staged separately from the award. Both attack and Shield releases were exercised. Charge starts, an enemy reveal and turn text can overlap. Let a persistent turn marker say when release occurs. Keep the existing named confirmation and never repeat payment in feedback. [Boon](screenshots/boon.webp) · [Charge](screenshots/charging.webp) · [Cooldown](screenshots/cooldown.webp)

### D. Returning after time away

From a settled title with a valid save, **2 actions** reach gameplay through title → ship selection → Continue. A returning player who then opens Skills, chooses their region and a node, returns, opens Reference and closes it needs **8 actions total**. The two overlays add four major transitions to the two entry transitions. Reading, scrolling and opening an additional reference topic are variable. In-battle resume has its own checkpoint behavior. A player should know whether they will restart the encounter or return to a committed battle state.

A returning player needs ship, objective, strategic situation, available SP/upgrades, next-battle preparations and current turn if in combat. Offer the last meaningful action and a dismissible recap. Use the actual save identity, mode and checkpoint data. Do not require a second introductory sequence. The isolated resume regression passed. The cost of returning after a real week away is unmeasured. [Save behavior](../../tests/expedition_resume_test.gd) · [Title](screenshots/title.webp)
