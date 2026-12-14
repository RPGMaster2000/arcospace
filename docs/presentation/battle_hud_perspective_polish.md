# Battlefield HUD perspective polish — Pass B

Baseline: merged Pass A (#215), main `0c5fd846a01dc058897a9f79b2df507a94d54b1d`. Stage 11.5A–B is included. This branch does not modify Stage 11.5C–E (#216).

## Shared hand plane

Recovery and disarm faces retain the resting hand projection instead of explicitly flattening. Inspection and animated card clones retain their existing flat presentation. The card's inverse hit-test mapping is unchanged. The mount outline and its lower lip now use the same common hinge, normalized height and lens coefficients as the cards. The two defense lanes narrow to the projected top edge; the segment bars absorb most of the width reduction, with a compact typography fallback. The nominal tray footprint stays independent of hand occupancy. Pass A's separately animated shield illumination remains intact. Reduced Motion flattens the cards and their mounting geometry together.

## Close Pursuit

The existing Over the Shoulder shot is unchanged. Close Pursuit now uses a 55-degree lens, a closer/lower rear-quarter candidate rig, a bounded search of nearer distances and lower elevations, and a scoring preference for a large left foreground hull and clear opposing target. The desired foreground coverage is about 35–43% of total screen width, subject to actual hull geometry and HUD clearance; up to 9% intentional left-edge crop is allowed. Target containment and near-plane checks remain. No simulation or combat changes intended.

## Validation

Extended battlefield_console_test covers shared projection, normal/recovery/disarm face parity, unchanged tray footprint, tapered defense lanes, telemetry separation, Reduced Motion and combat snapshot parity across the established landscape sizes. Camera tests retain previous proximity and HUD-clearance assertions and now check the revised lens, left/right ordering, enemy horizontal containment and log visible hull coverage. Actual rendered coverage is not yet measured. Run full CI and use the existing Developer Workbench console capture procedure in battlefield_command_console.md for normal/discard, active/depleted shields, 1280x720, compact and ultrawide captures. Specifically inspect footer touch input, the left foreground crop, different hull sizes, and the enemy's clearance from the status/trap area. Adjust the recipe based on native results rather than weakening checks.

Status: initial implementation; native captures and CI pending. No gameplay changes, new VFX assets, or modifications to the optimization branch.
