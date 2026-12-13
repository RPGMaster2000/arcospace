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


## Select among authored screen slots. A retained slot owns a dead zone
## around its score, so small projection changes update just the line.
static func stable_slot(point: Vector2, extent: Vector2, safe: Rect2, slots: Array[Vector2],
		exclusions: Array[Rect2], retained: int, dead_zone: float, subjects: Array[Rect2] = []) -> int:
	var best := -1
	var score := INF
	var incumbent := INF
	for index in slots.size():
		var area := Rect2(slots[index], extent)
		if not safe.encloses(area): continue
		var blocked := false
		for exclusion in exclusions:
			if area.intersects(exclusion):
				blocked = true
				break
		if blocked: continue
		var cost := index * 18.0
		if point.is_finite(): cost += area.get_center().distance_to(point)
		for subject in subjects:
			cost += 240.0 * area.intersection(subject).get_area() / area.get_area()
		if index == retained: incumbent = cost
		if cost < score:
			best = index
			score = cost
	if retained >= 0 and is_finite(incumbent) and incumbent <= score + dead_zone:
		return retained
	return best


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


## Fixed candidate identities make retention stable while the silhouettes move.
## A full grid supplies side, above and below negative-space alternatives.
static func negative_slots(safe: Rect2, extent: Vector2, preferred: Vector2) -> Array[Vector2]:
	var limit := (safe.end - extent).max(safe.position)
	var slots: Array[Vector2] = [preferred.clamp(safe.position, limit)]
	for row in 7:
		for column in 13:
			slots.append(Vector2(lerpf(safe.position.x, limit.x, column / 12.0),
				lerpf(safe.position.y, limit.y, row / 6.0)))
	return slots


## True negative space always wins over a silhouette overlap. Only use the
## least-overlapping fallback when no unobstructed candidate can fit.
static func negative_slot(point: Vector2, extent: Vector2, safe: Rect2, slots: Array[Vector2],
		exclusions: Array[Rect2], subjects: Array[Rect2], retained: int, dead_zone: float,
		prefer_below := false, subject := Rect2()) -> int:
	var best := -1
	var best_cost := INF
	var incumbent := INF
	for index in slots.size():
		var area := Rect2(slots[index], extent)
		if not safe.encloses(area) or exclusions.any(func(block): return area.intersects(block)): continue
		var overlap := 0.0
		for hull in subjects: overlap += area.intersection(hull).get_area()
		var cost := (10000.0 + 1000.0 * overlap / maxf(1.0, area.get_area())) if overlap > 0.0 else 0.0
		if point.is_finite(): cost += area.get_center().distance_to(point)
		if prefer_below and subject.has_area() and area.position.y < subject.end.y: cost += 75.0
		if index == retained: incumbent = cost
		if cost < best_cost:
			best = index
			best_cost = cost
	if is_finite(incumbent) and incumbent <= best_cost + dead_zone: return retained
	return best
