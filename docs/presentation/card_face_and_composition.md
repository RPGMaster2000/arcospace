# Card face continuity and composition

All battle motion/reveal copies adopt the active hand face before entering the tree; the card face is shared while the resting perspective and private armed state remain distinct. Compact icon zoom is bounded to its illustration region without the axis-aligned clip that cuts projected art, with a dark backing, stronger edge contrast and brighter motif ink. Older audition profiles and standalone card layouts retain their styling.

The encounter camera search now considers opposing thirds within the usable flight frame alongside projected ship widths, clearance and authored lens/angle, with small elevation alternatives. Classic Tactical retains its authored symmetric composition; scripted shots retain their established ownership. Spatial telemetry searches a fixed-identity grid throughout negative space; zero hull overlap takes precedence over proximity and retention, while player EMP and defenses stay connected and prefer below the ship. Only unavoidable overlap uses a least-overlap fallback. Interpolation does not move labels through hulls.

Automated checks cover shared face appearance, motif clipping bounds, negative-space selection and thirds scoring. Native comparison of each ship and angle remains necessary; no visual acceptance is claimed without playtesting.

## CI follow-up

Thirds scoring is subordinate to the established Confrontation hull coverage and separation requirements. The tactical callouts rank stable slots using resting-camera hull projections with a motion margin, and reserve the allocation flyout even while closed. The line endpoints continue to track the live camera. Tactical slot changes settle immediately rather than drifting through intervening geometry; legacy interpolation is retained. The existing camera coverage, drift stability and allocation clearance assertions remain intact.

The compact art fit reserves clearance for the configured hover and pressed scale and elevation. The original interaction feedback remains enabled, with no change to the card's input transform or shared animation assertions.

## Starfront rendered regression follow-up

The card interaction and layout regressions passed on the preceding revision. The remaining observed failure was the legacy Starfront EMP/FTL fixture under software OpenGL, with four cascading objective/FTL assertions. The fixture now waits for the real first-turn input-ready boundary before each EMP attempt, asserts the actual expedition result was committed, and waits for presentation/return ownership before proceeding. Bounded waits fail explicitly, rather than retrying EMP or bypassing the gameplay guards. Original strategic assertions are unchanged; no production combat, timing, runner timeout or rendering behaviour is altered. The logs did not identify which guard rejected the original attempt, so the timing diagnosis remains provisional until validated.
