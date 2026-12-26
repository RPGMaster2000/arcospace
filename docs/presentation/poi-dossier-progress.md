# Starfront PoI dossier progress

This branch is an incremental presentation pass. It does not yet implement the complete unified dossier in the reference.

Ordinary Starfront PoIs use a separate miniature of the map destination in the focus area. It is generated with a private cosmetic seed and does not change navigation, purchases, requirements, outcome, strategic time or save data. Gas harvesters and quarantined colonies currently use an existing research-station model as a temporary facility representation. The existing derelict and outpost arrival scenes remain in place. The destination and command panel now share a centered angular cyan frame. For Starfront PoIs, the description and action heading sit above an independently scrolling action list. Category colors remain on titles and controls. The existing close and confirmation controls retain their original validation and transaction paths.

The miniature is 768 by 432 pixels, uses a separate transparent viewport and rotates slowly when motion is enabled. Billboard phenomena use their own shader animation. Reduced Motion renders a single frame, and hidden or detached miniatures disable rendering. This introduces an additional render pass while the miniature and map are both visible. Physical-device cost and thermal impact are not measured.

`tests/poi_miniature_test.gd` checks construction, hidden and reduced-motion behavior and viewport release. `tests/defense_poi_presentation_test.gd` checks the real interaction, gameplay RNG and battle-entry teardown. `tools/capture_poi_dossier.gd` captures real scenes at 1280 by 720 and 1680 by 720. Software-rendered Mobile is a compatibility check, not an Android performance result.

Remaining work includes bringing the trading services into the same action-only scroll composition, moving confirmation into the dossier while preserving the existing confirmation contract, specific planetary facilities, richer restrained effects and actual phone verification. Review the category silhouettes and the relative scale of anomalies against the map before integration.

The layout pass was checked in the production interaction fixture at 960×540, 1280×720 and 1680×720. The Compatibility capture uses Mesa llvmpipe. A first resizing attempt exposed message-queue exhaustion and a sidebar that exceeded the small viewport. The frame now follows a fill-sized sidebar with no self-referential height, and the repeated capture and small-viewport regression passed. The floating map marker and direction arrow are hidden during the miniature view and restored on exit.
