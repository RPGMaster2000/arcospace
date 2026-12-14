# Battlefield HUD precision polish — Pass A

This stacked pass starts from Stage 11.5A–B checkpoint `edf8459dbc5d3b1e2401f42c1fa915d95ca24176` (PR #214). It preserves the optimized snapshot inputs, preference caches and unchanged-card styling paths. The Stage 11.5 branch is not modified.

## Changes

- Resource row starts six logical pixels lower, with player EMP refitted from that row. The unsupported passive enemy EMP control stays hidden; its reusable implementation is retained.
- The enemy trap remains anonymous and uses the existing production card back and reveal source. Its scale doubles (0.57 to 1.14) and its outer-right slot stays reserved even when unarmed.
- Header-attached status rails replace detached square latches in the production console. They show a count of public active effects. Drawers adapt to content height, remain bounded by available space, and retain the existing resource tap target and closing behavior. System failure warnings are moved away from the new rails where space permits.
- Stronger mirrored shield arcs and edge-anchored blue gradient disappear independently at zero Shields. Reduced Motion stays steady. A separate child CanvasItem owns dynamic illumination, so its 24 Hz pulse no longer invalidates the static console's geometry.
- Resource bursts and numeric gain/production popups derive their anchor from visible glyph/label bounds, retaining legacy tile offsets when glyphs are hidden.
- Four original Lucide allocation SVGs (scale, swords, shield and cpu) replace the allocation-specific vector paths, without changing other glyphs. Modes have distinct neutral/red/blue/green backgrounds, and a short confirmation communicates the preferred card draws only after a selection is applied. Long-press weighting details remain.

## Provenance

Source: https://github.com/lucide-icons/lucide (icons/scale.svg, icons/swords.svg, icons/shield.svg, icons/cpu.svg). Original SVG blob IDs: 4a92a0b9f8730171d734ba3df3f27ce56315892d, abcad764b140b293c69411373550b7b9a18b52ee, e40d7d2ba8de46aa649c1ed5b1fce7d6ed2939bd, 0307c0e4ad2406f68158978dd183fd38d7b80dd4. Changes: white stroke for Godot modulation and 48 px import size, original 24-unit viewBox retained. Upstream license is included at third_party/lucide/LICENSE.txt and in all export include filters.

## Validation

Updated battlefield_console_test and power_allocation_test assert the new layout, no enemy EMP, trap reservation, shield layer separation, live resource anchors and selected allocation feedback. Native rendering and CI must verify the draft; no new native timings or visual captures have been measured by Chat. Check all compact and ultrawide fixtures, both renderers, trap reveal, resource spend/gain, drawer content sizing and status warning placement.

No gameplay or damage changes intended. No camera or hand-perspective changes in this pass.

## Pass B (deferred)

Closer Close Pursuit framing; consistent normal/discard card plane and matching console outline; compress defense lane widths if needed. Validate projected hull and control clearance on native captures, especially compact layouts and different ship sizes. Reconcile the stacked PR with the completed Stage 11.5 branch before merging. 
