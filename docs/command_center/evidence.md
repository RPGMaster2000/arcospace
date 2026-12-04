# Native Command Center evidence

Windows desktop, Godot 4.7.2, GeForce RTX 3080. The screenshot fixture ran in GL Compatibility output, with the original project stretch mode. The continuous recording and guided progression ran in Mobile Vulkan.

[Watch the continuous 19-second native tour](./command-center-tour.mp4). The fixture drives the shipping workspace and stages a four-point balance, one Engineering purchase, mercantile card stock, a full deck, one Shield Preparation, a Crew penalty and an Energy-linked Resource Overdrive. The ship models, purchased node, card effects, deck changes and Boon definitions are game data.

## Before and after

| Surface | Shipped baseline capture | Command Center |
|---|---|---|
| Strategic map | [Separate skill and deck entries](../ui_foundation/screenshots/strategic-progression-gl_compatibility.webp) | [Single map entry](./screenshots/01-map.webp) |
| Engineering | [Skill grid](../ui_foundation/screenshots/skill-digital-focus-gl_compatibility.webp) | [Discipline overview](./screenshots/04-disciplines.webp) · [Selected node and graph](./screenshots/05-node.webp) · [Purchase feedback](./screenshots/06-purchase.webp) · [Optional route](./screenshots/07-route.webp) |
| Tactical Archive | [Standalone deck management](../ui_foundation/screenshots/archive-before-gl_compatibility.webp) | [Collection](./screenshots/09-collection.webp) · [Selected card and comparison](./screenshots/10-comparison.webp) · [Upgrade feedback](./screenshots/11-upgraded.webp) · [Conditional card](./screenshots/12-conditional.webp) |
| Deck replacement | [Explicit replacement baseline](../ui_foundation/screenshots/explicit-swap-gl_compatibility.webp) | [Both card identities before Swapping](./screenshots/13-replacement.webp) · [Committed swap](./screenshots/14-swapped.webp) |
| Ship Status | New surface | [Endeavour](./screenshots/02-endeavour.webp) · [Thunderbolt](./screenshots/Thunderbolt.webp) · [Ganymede](./screenshots/Ganymede.webp) |
| Stat inspection | New surface | [Reactor](./screenshots/03-reactor.webp) · [Permanent improvement](./screenshots/08-developed.webp) · [Pending effects](./screenshots/15-preparations.webp) · [Major Boon](./screenshots/16-boon.webp) |
| Guided progression | [Merged guided expedition](../guided_expedition/captures.md) | [Engineering intro](./screenshots/skills-overview-mobile.webp) · [Guided purchase](./screenshots/skills-first-node-mobile.webp) · [Guided upgrade](./screenshots/archive-upgrade-mobile.webp) |

## Output sizes

| Native output | Ship Status | Engineering | Tactical Archive |
|---|---|---|---|
| 686 × 384 | [Status](./screenshots/686x384-status.webp) | [Engineering](./screenshots/686x384-engineering.webp) | [Archive](./screenshots/686x384-archive.webp) |
| 960 × 540 | [Status](./screenshots/960x540-status.webp) | [Engineering](./screenshots/960x540-engineering.webp) | [Archive](./screenshots/960x540-archive.webp) |
| 1280 × 720 | [Status](./screenshots/1280x720-status.webp) | [Engineering](./screenshots/1280x720-engineering.webp) | [Archive](./screenshots/1280x720-archive.webp) |
| 1920 × 1080 | [Status](./screenshots/1920x1080-status.webp) | [Engineering](./screenshots/1920x1080-engineering.webp) | [Archive](./screenshots/1920x1080-archive.webp) |
| 2560 × 1080 | [Status](./screenshots/2560x1080-status.webp) | [Engineering](./screenshots/2560x1080-engineering.webp) | [Archive](./screenshots/2560x1080-archive.webp) |

## Measurements and reproduction

The fixture times 30 successive tab dispatches after initializing all pages. GL Compatibility measured a 0.36 ms median and 3.18 ms maximum. Mobile Vulkan Movie Maker measured a 0.36 ms median and 2.91 ms maximum. These figures measure dispatch work on the desktop CPU. Frame presentation, GPU cost, cold opening, Android performance and touch ergonomics require separate measurements.

Run the fixture with `--script res://tests/command_center_test.gd -- --captures` under GL Compatibility. Captures appear in `.godot/testlogs/command-center`. Use `--fixed-fps 30 --write-movie command-center.avi -- --tour` for the continuous recording. Run `tests/guided_expedition_test.gd` with `-- --captures` for real-input tutorial screenshots. Use an isolated Godot profile for the fresh-profile fixture.

The full local headless run passed 246 scripts before the final lazy-gallery correction. Focused rechecks cover restored card faces after an upgrade, card management, the UI Foundation progression flow and the guided opening. The Hull repair and guided lifecycle tests passed separately. The native Command Center fixture passed 88 GL checks with screenshot validation. The five-size Mobile Vulkan fixture passed 54 checks, and the continuous Vulkan tour passed 32 checks. The real-input guided expedition passed 104 checks in Mobile Vulkan. Physical Android, gamepad hardware and human playtesting remain outstanding.
