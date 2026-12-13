extends RefCounted
## Native canvas projective mapping about the lower card edge.


static func coefficients(angle: float) -> Vector2:
	var radians := deg_to_rad(angle)
	return Vector2(sin(radians) / 2.26, cos(radians))


static func unproject(point: Vector2, dimensions: Vector2, lean: Vector2) -> Vector2:
	var screen_height := dimensions.y - point.y
	var height := screen_height / maxf(0.1, lean.y - lean.x * screen_height / dimensions.y)
	var width := (point.x - dimensions.x * 0.5) * (1.0 + lean.x * height / dimensions.y)
	return Vector2(dimensions.x * 0.5 + width, dimensions.y - height)
