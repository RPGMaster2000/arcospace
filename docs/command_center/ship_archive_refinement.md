# Ship presentation and Tactical Archive

Ship selection replaces relative bars with actual starting Hull, Shields, resource reserves, producer income, EMP charge time and EMP resistance. The same producer names and resource colors carry into Ship Status. Exo 2 and Rajdhani retain their existing roles.

Command Center uses a low-resolution snapshot of the most recently rendered background and a dark radial gradient. The snapshot is captured once per open, filtered as one texture and released on exit. Minimal motion and headless rendering use the gradient alone. The shared rail uses a thin underline and retains a 40 px touch target at the compact desktop fixture. Ship Status groups the authoritative battle-entry snapshot, resource sources, and effects into Overview, Resources and Effects. Permanent sources and temporary effects keep their original duration and attribution.

The Archive now uses the full width for the owned collection. The solid diamond marks an equipped card and the outline marks an unequipped card. Base, +1 and +2 have separate chevrons and frame accents independent of rarity. Latest Acquired reads the existing serialized acquisition array in reverse order. Starting cards follow the acquired cards in alphabetical order. Upgrades, equipment changes and restoring a save preserve this chronology.

Tapping, holding or middle-clicking a card uses the same focus presentation as combat and the tutorial. The card expands from its gallery tile while the panel shows its effects, supported upgrade stages and equipment actions. Full-deck swaps still require a separately selected outgoing card. Filters float over the gallery without moving it. Close restores the same scope, filters, selected identity and scroll position. The opening tutorial points to the focused Upgrade and Done controls.

## Native layout measurements

The following measurements use the shipping stretch mode in Godot 4.7.2 GL Compatibility. Widths and heights are rounded to the nearest pixel.

| Output | Top to content before → after | Archive viewport width before → after |
|---|---:|---:|
| 686 × 384 | 49 → 45 | 401 → 667 |
| 1280 × 720 | 72 → 50 | 748 → 1,244 |
| 2560 × 1080 | 108 → 69 | 1,583 → 2,505 |

At 686 × 384 one complete Archive row now fits six cards, up from three.

## Native captures

| Surface | Before | After |
|---|---|---|
| Ship selection | [Endeavour, compact](./ship_archive/ship-endeavour-before.webp) · [Ganymede, desktop](./ship_archive/ship-ganymede-before.webp) | [Endeavour, compact](./ship_archive/ship-endeavour-after.webp) · [Ganymede, desktop](./ship_archive/ship-ganymede-after.webp) |
| Ship Status | [Overview](./ship_archive/status-before.webp) · [Reactor](./ship_archive/reactor-before.webp) · [Preparations](./density/15-preparations.webp) | [Overview](./ship_archive/status-overview.webp) · [Resources](./ship_archive/status-resources.webp) · [Effects with preparations](./ship_archive/status-effects.webp) |
| Compact Archive | [Two-pane Archive at 686 × 384](./ship_archive/archive-before.webp) | [Full-width Equipped](./ship_archive/archive-compact.webp) · [All Owned and Latest Acquired](./ship_archive/archive-owned.webp) |
| Upgrade journey | [Permanent comparison panel](./ship_archive/comparison-before.webp) | [Base](./ship_archive/archive-base.webp) · [+1](./ship_archive/archive-plus-one.webp) · [+2](./ship_archive/archive-plus-two.webp) |
| Contextual controls | [Inline filters and comparisons](./ship_archive/comparison-before.webp) | [Floating filters](./ship_archive/archive-filters.webp) · [Compact focused card](./ship_archive/archive-focus-compact.webp) · [Explicit swap](./ship_archive/archive-swap.webp) · [Guided upgrade](./ship_archive/archive-guided.webp) |
| Wide layout | [Archive baseline](./density/2560x1080-archive.webp) | [Full-width Archive](./ship_archive/archive-wide.webp) |

The Command Center and guided-expedition fixtures cover scope, filter and sort behavior, acquisition order across serialization, authored upgrade stages, explicit swaps, scroll restoration and the first guided upgrade. The native Command Center fixture accepts `-- --captures`. Physical Android touch ergonomics, mobile GPU cost and controller hardware remain manual checks.
