# Command Center density and skill states

The baseline is the merged Command Center at `a5fe8c7`. Both versions used Godot 4.7.2, native GL Compatibility and the shipping stretch configuration. The fixture uses Endeavour, the same committed Engineering purchase, equipped cards, card selection, Shield Preparation and Crew penalty. Screen-space dimensions are rounded. Content begins below the navigation rail and ends at the lower safe margin.

## Output measurements

| Output | Top to content | Content area | Gallery viewport | Complete rows / cards | Engineering graph | Node inspector |
|---|---:|---:|---:|---:|---:|---:|
| 686 × 384 | 110 → 49 | 658×265 → 671×330 | 281×142 → 401×239 | 0 / 0 → 1 / 3 | 417×207 → 465×330 | 224×207 → 202×330 |
| 960 × 540 | 123 → 57 | 921×404 → 939×476 | 495×263 → 561×380 | 1 / 3 → 1 / 3 | 584×338 → 651×476 | 314×338 → 282×476 |
| 1280 × 720 | 148 → 76 | 1228×554 → 1252×634 | 660×378 → 748×514 | 1 / 3 → 1 / 3 | 778×473 → 868×634 | 418×473 → 376×634 |
| 1920 × 1080 | 222 → 114 | 1842×831 → 1878×951 | 990×567 → 1122×771 | 1 / 3 → 1 / 3 | 1167×710 → 1302×951 | 627×710 → 564×951 |
| 2560 × 1080 | 222 → 114 | 2481×831 → 2517×951 | 1362×567 → 1583×771 | 1 / 4 → 1 / 5 | 1589×710 → 1785×951 | 845×710 → 720×951 |

On compact landscape the shared rail gives back about 61 px at the top. The workspace uses 86% of output height and 98% of width. The back hit area is 40 × 40 output pixels. Tab captions render at 14.4 px, diagnostic body text at 14.4 px and reserve and income numbers at 19.2 px. The resource overview shows all three rows without scrolling. Hardware-specific density and safe areas use the same outer bounds logic as the rest of the game.

## Layout and information

- The shared rail groups the three tabs and shows nonzero progression counts beside their labels. It can wrap the contextual balances onto a second row. Zero point and upgrade counters disappear. The back arrow retains a tooltip and accessibility label. The title rail, repeated ship name and full-width divider no longer consume separate rows.
- Shared density roles use 14 × 10 logical outer insets, 5–6 unit row and control gaps, 12 between sections, and 8 for the embedded Engineering frame. Output-aware font roles distinguish indicated values, headings, descriptions and metadata. The embedded Archive has one 4-unit inner inset and inherits the shell's safe area. Standalone card and skill views have their own framing and dismissal controls.
- Ship Status shows the actual model and annotated Hull and Shields. The resource overview puts the three producer controls beside their entry reserves and income. Unmodified Reactor removes both repeated base rows as well as the redundant battle-entry heading, diagnostic section title and repeated reserve explanation. The shared overview keeps the reset explanation. A changed value opens attributed permanent or temporary rows from the battle-start snapshot. An aggregate adjustment keeps its aggregate label.
- Engineering keeps a graph breadcrumb and return action, inline zoom controls and an on-demand state key. The inspector prioritizes availability, the effect, its comparison and requirements. The acquisition footer stays outside the scrolling detail. Purchased card nodes can preview the card and open it in the Archive. A selected node shows its own effect without repeating the discipline's description.
- Tactical Archive uses the existing lazy, full-card gallery. The compact result fits a complete row, so a separate thumbnail mode was unnecessary. The selected portrait opens full inspection using mouse, touch or keyboard. Supporting text focuses on the upgrade comparison, acquisition state and swap. Small portraits receive an output-sized effect description. The comparison retains conditions and the full-deck swap labels the incoming and outgoing faces. Search, combined filters, sorting, deck composition and selection context stay within the tab.
- The guide continues to use live controls for the Engineering tab, free start, available node, purchase footer, Archive and first upgrade. Portrait inspection has the same semantic anchor as the former Inspect button.

## Skill-state language

| State | Marker and node | Connection |
|---|---|---|
| Starting position | Illuminated start icon | Energized when connected to purchases |
| Purchased | Filled cyan with a check alongside the original effect icon | Solid, thick cyan |
| Available | Hollow amber with a plus | Bright dashed amber from the purchased network |
| Reachable · Requires SP | Hollow neutral ring | Thin light connection |
| Unavailable | Dim slate rim and readable icon | Thin muted connection |
| Selected / focused | Outer ring / square bracket | Inherits underlying state |
| Planned route | The node retains its purchase state | Lavender dashes for the preview |

The overview distinguishes open, complete, locked and unlock-ready disciplines and includes actual purchase counts. The selection, hover, keyboard focus and planned route layers stay independent of state. These states call the existing connectivity, unlock and management rules. The buy pulse remains decorative and quietly settles under reduced motion.

## Native comparisons

| Output | Shipped Status / Engineering / Archive | Revised Status / Engineering / Archive |
|---|---|---|
| 686 × 384 | [Status](./screenshots/686x384-status.webp) · [Engineering](./screenshots/686x384-engineering.webp) · [Archive](./screenshots/686x384-archive.webp) | [Status](./density/686x384-status.webp) · [Engineering](./density/686x384-engineering.webp) · [Archive](./density/686x384-archive.webp) |
| 960 × 540 | [Status](./screenshots/960x540-status.webp) · [Engineering](./screenshots/960x540-engineering.webp) · [Archive](./screenshots/960x540-archive.webp) | [Status](./density/960x540-status.webp) · [Engineering](./density/960x540-engineering.webp) · [Archive](./density/960x540-archive.webp) |
| 1280 × 720 | [Status](./screenshots/1280x720-status.webp) · [Engineering](./screenshots/1280x720-engineering.webp) · [Archive](./screenshots/1280x720-archive.webp) | [Status](./density/1280x720-status.webp) · [Engineering](./density/1280x720-engineering.webp) · [Archive](./density/1280x720-archive.webp) |
| 1920 × 1080 | [Status](./screenshots/1920x1080-status.webp) · [Engineering](./screenshots/1920x1080-engineering.webp) · [Archive](./screenshots/1920x1080-archive.webp) | [Status](./density/1920x1080-status.webp) · [Engineering](./density/1920x1080-engineering.webp) · [Archive](./density/1920x1080-archive.webp) |
| 2560 × 1080 | [Status](./screenshots/2560x1080-status.webp) · [Engineering](./screenshots/2560x1080-engineering.webp) · [Archive](./screenshots/2560x1080-archive.webp) | [Status](./density/2560x1080-status.webp) · [Engineering](./density/2560x1080-engineering.webp) · [Archive](./density/2560x1080-archive.webp) |

| Context | Shipped | Revised |
|---|---|---|
| Ship Status | [Overview](./screenshots/02-endeavour.webp) · [Unmodified Reactor](./screenshots/03-reactor.webp) | [Overview and three resource systems](./density/resources-overview.webp) · [Unmodified Reactor](./density/03-reactor.webp) |
| Stat sources | [Developed resource](./screenshots/08-developed.webp) · [Preparation](./screenshots/15-preparations.webp) | [Developed Reactor](./density/developed-reactor.webp) · [Preparation](./density/15-preparations.webp) |
| Engineering | [Overview](./screenshots/04-disciplines.webp) · [Available node](./screenshots/05-node.webp) · [Purchased node](./screenshots/06-purchase.webp) · [Route](./screenshots/07-route.webp) | [Overview](./density/04-disciplines.webp) · [Available node](./density/05-node.webp) · [Purchased node](./density/06-purchase.webp) · [Unavailable node and route](./density/07-route.webp) |
| Archive | [Browsing](./screenshots/09-collection.webp) · [Comparison](./screenshots/10-comparison.webp) · [Full-deck swap](./screenshots/13-replacement.webp) | [Browsing](./density/09-collection.webp) · [Comparison](./density/10-comparison.webp) · [Full-deck swap](./density/13-replacement.webp) |
| Guided purchase | [First node](./screenshots/skills-first-node-mobile.webp) · [Upgrade](./screenshots/archive-upgrade-mobile.webp) | [First node](./density/guided-purchase.webp) · [Upgrade](./density/guided-upgrade.webp) |

[Fresh Endeavour graph](./density/fresh-network.webp) · [Zero SP](./density/no-skill-points.webp) · [Locked discipline](./density/locked-discipline.webp) · [Unlock-ready overview](./density/unlock-ready.webp) · [Developed graph and capstone](./density/developed-capstone.webp) · [Zoomed inspector](./density/zoomed-node.webp) · [Reduced motion](./density/reduced-motion.webp)

The four main states remain distinguishable in a [simulated deuteranopia view](./density/deuteranopia.webp) by fill, outline and marker shape.

## Reproduction and limits

Run the native `tests/command_center_test.gd` fixture with `-- --captures`. It reports actual viewport bounds and complete gallery tiles after layout, exercises both static and changing skill states, and writes native captures to `.godot/testlogs/command-center/`. Run `tests/guided_expedition_test.gd` with the same argument and a fresh user-data directory for the tutorial comparison.

Local native GL Compatibility passed 121 Command Center checks and 104 guided-expedition checks, including the first purchase and Archive upgrade. Focused headless Command Center, skill-grid UI, progression UI and guided-expedition suites passed.

Mouse, synthetic touch and keyboard paths are covered by the Godot fixtures. Physical Android ergonomics, cutouts, device-specific DPI and thermal performance remain manual checks. Controller hardware and human playtesting also remain open.
