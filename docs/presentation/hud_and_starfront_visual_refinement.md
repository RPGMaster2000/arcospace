# HUD and Starfront visual refinement

The screenshots after PR 222 confirmed that the overall layout was correct, but the instruments and panel outlines were still too box-like. This is a presentation-only pass.

## Battle
- A 74%-width inward EMP instrument uses the shared angular frame, dedicated caption, right-aligned actual charge/state and integrated segmented trace. Ready, offline, firing and used states remain distinct; the original action and 48x48 activation target are preserved.
- Idle edge status handles use a compact footprint with the activity glyph and drawer chevron. Positive/negative categories appear only while active, expanding around the existing center. The maximum previous extent remains reserved for trap clearance and replacement card flight checks. Boons and traps are still excluded from summary counts.
- No changes to authoritative combat mechanics.

## Starfront
- More pronounced angular header and objective framing, extra reserve spacing, and a wider pressure trace.
- Hull value and segmented meter are contained in one instrument. Adjacent Shields and subordinate purple EMP retain their original interactions and exact values.
- Gold Salvage remains a separate compact chip, and Command Center is visibly primary compared with secondary controls.
- Homeworld uses a lighter shared instrument frame. Existing strategic focus, FTL eligibility, Warzone layout, input and modal contracts are retained.
- Player locator uses vivid cyan; hostile spacecraft use saturated red; missiles use orange. Ordinary PoI glyphs are muted without removing their category distinctions, selection feedback, or hit areas.
- Selected existing Willosuna panoramas receive a modest localized opacity/gain increase and chroma grade with a protected dark floor. The original angular masks, foreground protection, deterministic selection, busy-system suppression and single-accent budget remain. Quiet skies remain quiet. No extra panorama texture, layer, light or post-process has been added. The shader option is neutral for other modes.
- Actual Android screenshots and comparative renderer/performance evidence remain necessary. The art calibration is a starting point, not verified by local Godot playtesting.

Tests: existing FTL, battlefield console, travel battle, Starfront layout, Stage 09D presentation, and atmospheric render regressions now cover the intentionally revised visual contracts. No authoritative state, encounter, navigation or save changes are intended.
