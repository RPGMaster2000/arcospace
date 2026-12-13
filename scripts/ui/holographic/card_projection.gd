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
