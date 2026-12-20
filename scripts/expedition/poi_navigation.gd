extends RefCounted
# Map-plane visibility graph. Direct paths avoid graph construction.
const SIDES = 16
const MARGIN = 0.35
const EPSILON = 0.0001

static func flat(at: Vector3) -> Vector2:
	return Vector2(at.x, at.z)

static func clear_segment(from: Vector3, to: Vector3, obstacles: Array, allow_start := false, allow_end := false) -> bool:
	var a := flat(from)
	var b := flat(to)
	for obstacle in obstacles:
		var center := flat(obstacle.position)
		var radius: float = obstacle.radius
		if allow_start and a.distance_to(center) < radius: continue
		if allow_end and b.distance_to(center) < radius: continue
		if Geometry2D.get_closest_point_to_segment(center, a, b).distance_to(center) < radius - EPSILON:
			return false
	return true

static func path(from: Vector3, to: Vector3, obstacles: Array, bounds: Rect2) -> PackedVector3Array:
	if clear_segment(from, to, obstacles, true, true):
		return PackedVector3Array([from, to])
	var nodes := PackedVector3Array([from, to])
	for obstacle in obstacles:
		# Circumscribed polygon keeps adjacent chords outside the collision disk.
		var radius: float = obstacle.radius / cos(PI / SIDES) + 0.025
		for i in SIDES:
			var p: Vector2 = flat(obstacle.position) + Vector2.from_angle(TAU * i / SIDES) * radius
			if not bounds.has_point(p): continue
			var at := Vector3(p.x, from.y, p.y)
			if clear_segment(at, at, obstacles): nodes.append(at)
	var count := nodes.size()
	var costs := PackedFloat64Array()
	costs.resize(count)
	costs.fill(INF)
	costs[0] = 0.0
	var previous := PackedInt32Array()
	previous.resize(count)
	previous.fill(-1)
	var visited := PackedByteArray()
	visited.resize(count)
	for iteration in count:
		var current := -1
		var best := INF
		for i in count:
			var estimate := costs[i] + nodes[i].distance_to(to)
			if visited[i] == 0 and estimate < best:
				best = estimate
				current = i
		if current < 0 or current == 1: break
		visited[current] = 1
		for next in count:
			if visited[next] != 0: continue
			var cost := best + nodes[current].distance_to(nodes[next])
			if cost >= costs[next]: continue
			if not clear_segment(nodes[current], nodes[next], obstacles, current == 0, next == 1): continue
			costs[next] = cost
			previous[next] = current
	if previous[1] < 0: return PackedVector3Array([from])
	var result := PackedVector3Array()
	var index := 1
	while index >= 0:
		result.append(nodes[index])
		index = previous[index]
	result.reverse()
	return result

static func length(path_points: PackedVector3Array) -> float:
	var distance := 0.0
	for i in range(1, path_points.size()):
		distance += path_points[i - 1].distance_to(path_points[i])
	return distance

# Remaining distance is measured along the polyline, including detours.
static func leg(path_points: PackedVector3Array, remaining: float) -> Dictionary:
	for i in range(path_points.size() - 1, 0, -1):
		var distance := path_points[i - 1].distance_to(path_points[i])
		if remaining <= distance + EPSILON or i == 1:
			var at := path_points[i].move_toward(path_points[i - 1], remaining)
			return {"position": at, "target": path_points[i], "index": i}
		remaining -= distance
	return {"position": path_points[0], "target": path_points[0], "index": 0}

static func outside(point: Vector3, obstacles: Array, from: Vector3) -> Vector3:
	# Empty-space orders inside a collision disk stop at its near perimeter.
	for obstacle in obstacles:
		var delta := flat(point) - flat(obstacle.position)
		if delta.length() >= float(obstacle.radius): continue
		if delta.is_zero_approx(): delta = flat(from) - flat(obstacle.position)
		if delta.is_zero_approx(): delta = Vector2.RIGHT
		var p := flat(obstacle.position) + delta.normalized() * (float(obstacle.radius) + 0.025)
		point = Vector3(p.x, point.y, p.y)
	return point
