# Starfront combat handoff

The battle starts from the committed assessment introduced in [PR 6A](https://github.com/RPGMaster2000/arcospace/pull/297). The handoff keeps the actual assessment view in the map's parked viewport and uses the projected ship pair to bias the first live shot toward the assessment framing. The production board settles into its normal combat camera and card boot. The map renderer is parked before the battle renderer starts.

The first fight holds and softens that frame, then reveals combat in a diagonal sweep with a single engine accent from the SFX catalogue. The reveal takes 420 ms. Later fights get a 160 ms crossfade. Skip Cinematics and Reduced Motion each select an 80 ms crossfade without camera repositioning, sweep or accent. Resumed battles open from the existing checkpoint without replaying the assessment.

After the player confirms the existing result and resolves any mandatory reward, Starfront restores the saved tactical transforms and the live overview. The map keeps its bearing and zoom, recenters only if necessary to show the player's return position, and carries the contact result in a short notice. A subdued reverse sweep leaves map input available. The old departure and aftermath remain available on their existing routes outside this handoff.

## Native evidence

Godot 4.7.2, GL Compatibility on Mesa llvmpipe, 800 × 450. Encounter and map fixture seed 1042. The capture checkout combines PR 6A with main at `36ffeec`; the board uses ordinary card draws.

- [Assessment](starfront_combat_handoff/assessment.webp)
- [First live combat shot](starfront_combat_handoff/first-live-shot.webp)
- [Combat ready](starfront_combat_handoff/combat-ready.webp)
- [Return and contact outcome](starfront_combat_handoff/map-return.webp)

The focused regression drives targeted and incidental contact through live navigation, then uses a touchscreen event on Enter Combat. It tests a second encounter in the same expedition, Skip Cinematics and Reduced Motion separately, save/reload through the existing codec, and the normal result action. The fight is settled by setting enemy Hull to zero in the fixture, then using the normal winner and result handlers.

## OnePlus playtest

- Intercept a Marauder, then allow an enemy to intercept your route. Check the first sweep, the shorter repeat reveal, and the engine accent against your Music and SFX levels.
- Check ship readability, safe areas and tap responsiveness in landscape. Try Reduced Motion and Skip Cinematics separately.
- Continue from a result, confirm the resolved marker and your ship location, then issue a new movement order. Save & Quit from a settled turn, Continue, and confirm the intro stays skipped.

The local native run used dummy audio and software rendering. Handset performance and audio balance need device verification.
