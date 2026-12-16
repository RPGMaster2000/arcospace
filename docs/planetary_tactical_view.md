# Planetary assault tactical view

This prototype keeps the existing gameplay and slow order/volley/advance timing. The camera defaults to an orthographic three-quarter angle (32° yaw, 38° pitch) and follows the current formations instead of showing the entire empty pass. The original terrain stays intact, but the live front gets the screen space. Troop proxies are modestly enlarged.

- Drag with mouse or one finger to orbit; tap terrain or its projected lane plate to select. Wheel, pinch or the Zoom −/+ controls adjust framing (0.78×–1.38×); Reset view returns to the authored pose. The camera stays available during the enemy turn while card/lane selection is locked.
- Three lane plates use the shared holographic action skin, command typography, segmented meters and spatial-anchor placement helper. Connectors track the moving formations; selected/targeted lane, health, armor, advance and completion remain visible. Placement avoids the other plates and prioritizes open space over unit silhouettes.
- Combat callouts are screen-sized, world-tracked labels, avoiding the lane plates. Existing card faces and effect summaries move into the hand tray during reveal, leaving the battlefield unobstructed. Existing SFX and presentation timing remain.
- This is still a graybox: no new art, no balance changes, no campaign integration. Zooming close may crop distant terrain or an inactive front. Camera motion, marker placement and readability need device playtesting.

Tests cover the default closer framing, drag without selection, bounded zoom, ground-ray selection, projected non-overlapping plates, readable combat callouts and unobstructed card reveal.
