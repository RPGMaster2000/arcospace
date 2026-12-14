extends RefCounted
## Native canvas projection about a common hand hinge (or a single card for non-hand callers).


static func coefficients(angle: float) -> Vector2:
	var radians := deg_to_rad(angle)
	return Vector2(sin(radians) / 2.26, cos(radians))


static func project(point: Vector2, dimensions: Vector2, lean: Vector2, hinge_x := INF) -> Vector2:
	var hinge := hinge_x if is_finite(hinge_x) else dimensions.x * 0.5
	var height := dimensions.y - point.y
	var depth := 1.0 + lean.x * height / dimensions.y
	return Vector2(hinge + (point.x - hinge) / depth, dimensions.y - height * lean.y / depth)


static func unproject(point: Vector2, dimensions: Vector2, lean: Vector2, hinge_x := INF) -> Vector2:
	var hinge := hinge_x if is_finite(hinge_x) else dimensions.x * 0.5
	var screen_height := dimensions.y - point.y
	var height := screen_height / maxf(0.1, lean.y - lean.x * screen_height / dimensions.y)
	var width := (point.x - hinge) * (1.0 + lean.x * height / dimensions.y)
	return Vector2(hinge + width, dimensions.y - height)


## Project a point in the shared hand's coordinate space. The console uses
## exactly the same hinge, normalized height and lens as its individual cards.
static func project_hand_point(point: Vector2, hand: Rect2, angle: float) -> Vector2:
	if not hand.has_area() or is_zero_approx(angle): return point
	return hand.position + project(point - hand.position, hand.size, coefficients(angle), hand.size.x * 0.5)


## Extend the physical mount back to the original telemetry rail. The
## projected cards recede below that rail, but flat animated deal packets
## still require the original clearance above their destination rectangles.
static func mount_source_rect(tray: Rect2, hand: Rect2, angle: float) -> Rect2:
	if not hand.has_area() or is_zero_approx(angle): return tray
	var local_top := Vector2(hand.size.x * 0.5, tray.position.y - hand.position.y)
	var source_top := hand.position.y + unproject(local_top, hand.size, coefficients(angle)).y
	return Rect2(Vector2(tray.position.x, source_top), Vector2(tray.size.x, tray.end.y - source_top))
