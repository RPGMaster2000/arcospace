# Stage 11 spacecraft implementation checkpoint

Baseline `fa61749` includes the Stage 10B effect expansion and the card composition and discard-face changes. The feature branch includes the committed [11A audit](stage_11a_spacecraft_fidelity_audit.md). The implementation order is Endeavour, Rustjack, then weaker roster models after both pilots clear the same battle review.

| Milestone | State | Resume point |
|---|---|---|
| 11A asset audit | Complete | Source assessments, hashes and license gates are recorded. |
| 11B construction foundation | Complete | The Godot 4.7.2 import and focused ship model regression passed. The first production opt-in is 11C. |
| 11C Endeavour | Pending | Use the approved Kenney fittings and existing atlas in a separate audition first. |
| 11D Rustjack | Pending | Reuse the foundation with offset, amber scavenger hardware after Endeavour clears its visual gate. |
| 11E fleet | Pending | Start after both pilots clear the matched battle comparison. |
| 11F integration | Pending | Use Standard and ultrawide captures, both renderers, export CI and the Stage 10 baseline. |

## Construction convention

Author the structural body, armor sections and moving assemblies in the existing scene with Y up and +X forward. Keep `Body/Hull`, root `Shield` and the existing nozzle and muzzle markers. Normal structural meshes participate in hull measurement, propulsion discovery and the established breakup path. Use `MechanicalDetail` on a `MeshInstance3D` for an explicitly authored fitting or recess within the same hull envelope. This script can also mount on a station. Keep its origin and scale in the scene, and give it a shared `BaseMaterial3D` override. Multiple fittings with the same material can be merged offline into one part per side and surface.

`Ship3D` binds a per-ship copy of the fitting material to its existing damage/repair passes. Fittings follow Body motion, receive the existing local lights and join visible wreckage. They leave the silhouette rim to structural parts. The Compact profile may supply a simpler mesh or omit a small authored fitting. These switches act when a host changes quality, and keep measured Hull, Shields, HUD and weapon anchors stable. Use ordinary structural meshes for any new silhouette or part that should change the physical envelope. Android retains its existing default quality. Production and Workbench reuse the existing quality controls.

Use Stage 03 surface binding for painted armor and salvage. Keep machined metal and dark recesses grouped by material. Reserve the existing engine and emitter materials for the apertures and Shield housings. Author normal, ORM and emissive maps in the existing atlas workflow as each pilot takes shape. Stage 11B introduces no new source asset.
