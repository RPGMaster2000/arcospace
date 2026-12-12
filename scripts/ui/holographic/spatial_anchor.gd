extends RefCounted
## Coordinates are in the host's UI space. The caller owns labels and occlusion policy.


static func project(camera: Camera3D, anchor: Node3D, point: Vector3, destination: Rect2) -> Vector2:
	if not is_instance_valid(anchor) or not anchor.is_inside_tree():
		return Vector2.INF
	return project_world(camera, anchor.to_global(point), destination)


static func project_world(camera: Camera3D, world: Vector3, destination: Rect2) -> Vector2:
	if not is_instance_valid(camera) or camera.is_position_behind(world): return Vector2.INF
	var source := camera.get_viewport().get_visible_rect().size
	if source.x <= 0.0 or source.y <= 0.0: return Vector2.INF
	return destination.position + camera.unproject_position(world) * destination.size / source


static func projected_bounds(camera: Camera3D, target: Node3D, bounds: AABB, destination: Rect2) -> Rect2:
	var low := Vector2.INF
	var high := -Vector2.INF
	for index in 8:
		var point := project(camera, target, bounds.get_endpoint(index), destination)
		if not point.is_finite(): return Rect2()
		low = low.min(point)
		high = high.max(point)
	return Rect2(low, high - low)


static func resolve(point: Vector2, extent: Vector2, offset: Vector2, safe: Rect2,
		fallback: Vector2, exclusions: Array[Rect2], previous := Vector2.INF,
		delta := 0.0, occluded := false) -> Vector2:
	var limit := (safe.end - extent).max(safe.position)
	var home := fallback.clamp(safe.position, limit)
	if occluded or not point.is_finite() or not safe.has_point(point): return home
	var goal := (point + offset).clamp(safe.position, limit)
	for block in exclusions:
		if Rect2(goal, extent).intersects(block): return home
	if previous.is_finite() and delta > 0.0:
		var eased := previous.lerp(goal, 1.0 - exp(-10.0 * delta)).clamp(safe.position, limit)
		for block in exclusions:
			if Rect2(eased, extent).intersects(block): return goal
		return eased
	return goal
