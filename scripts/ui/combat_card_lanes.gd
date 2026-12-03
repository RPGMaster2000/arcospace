extends RefCounted
## Reserve room for the enlarged reveal on either side of the battle cue.
const CARD := Vector2(198, 294)
const REVEAL_SCALE := 1.25
const GAP := 32.0
const WIDTH := CARD.x * REVEAL_SCALE


static func fits_pair(bounds: Rect2) -> bool:
	return bounds.size.x >= WIDTH * 2.0 + GAP


static func center_x(bounds: Rect2, side: String) -> float:
	var center := bounds.get_center().x
	if not fits_pair(bounds): return center
	var player := minf(center, bounds.end.x - WIDTH * 1.5 - GAP)
	return player if side == "player" else player + WIDTH + GAP


static func entry_x(bounds: Rect2, side: String, origin: float, half_width: float) -> float:
	if not fits_pair(bounds):
		return clampf(origin, bounds.position.x + half_width, bounds.end.x - half_width)
	var divider := (center_x(bounds, "player") + center_x(bounds, "enemy")) * 0.5
	if side == "player":
		return clampf(origin, bounds.position.x + half_width, divider - GAP * 0.5 - half_width)
	return clampf(origin, divider + GAP * 0.5 + half_width, bounds.end.x - half_width)
