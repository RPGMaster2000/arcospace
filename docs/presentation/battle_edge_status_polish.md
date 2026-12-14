# Battlefield edge status polish

Baseline: main after HUD passes A and B (#215, #217). No changes to the Stage 11.5 optimization branch or Starfront fix #218.

- Replace production-only wide status rails with mirrored, narrow safe-edge stacks centered within the flight window. Existing resource tap targets and details drawers remain available; the latter slide inward and remain above the hand.
- Live semantic counters: cyan diagnostic/other conditions, green beneficial effects, amber negative effects. Explicit public effect metadata defines categories. Spent passives and already-applied entry bonuses do not count as active. Boons/Overdrive and traps are excluded from the edge counters; the enemy trap retains its separate anonymous card back. The lower Boons key shows owned boon count and retains existing action access.
- Fit player-only segmented EMP gauge to the resource row. Preserve actual charge values, activation hit target and all existing state guards.
- Reduce allocation launch glyph to 72% of its previous size, retaining the touch target, chevron and flyout choice sizing.
- Use licensed Lucide activity and chevrons-up icons, with a vertically flipped chevron for debuffs (green up / amber down). Upstream source blobs: 629b81c9fd020f3afec659daa5c9c7e5a1d07445 and e050114cb0056576f6f705eb03434b59dc07f5fe. The existing third_party/lucide/LICENSE.txt and export license filters apply.

Validation: extended battlefield_console_test covers safe edge alignment, mirrored placement, drawer/trap clearance, EMP width and vertical spacing, glyph scale, and public semantic count filtering. Native captures and physical Android visual/input verification remain pending. No new gameplay, card balance, trap information, renderer settings or authoritative state changes intended.
