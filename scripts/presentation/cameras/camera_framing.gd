extends RefCounted
## Pure shot composition. Takes world transforms and local bounds from any scene host.
const Shot = preload("res://scripts/presentation/cameras/camera_shot.gd")


static func solve(shot: Shot, reference: Transform3D, camera: Camera3D,
		primary: Transform3D, primary_bounds: AABB, secondary: Transform3D,
		secondary_bounds: AABB, region := Rect2(Vector2.ZERO, Vector2.ONE)) -> Transform3D:
	if shot.framing == Shot.Framing.AUTHORED: return reference
	if shot.framing == Shot.Framing.PURSUIT:
		return pursuit(shot, reference, camera, primary, primary_bounds, secondary, secondary_bounds, region)
	var first := primary * primary_bounds.get_center()
	var second := secondary * secondary_bounds.get_center()
	var target := first
	var direction := primary.basis.orthonormalized() * shot.offset
	var encounter := shot.framing == Shot.Framing.ENCOUNTER
	if encounter:
		target = second.lerp(first, shot.primary_weight)
		var separation := (second - first).slide(Vector3.UP)
		var axis := separation.normalized() if not separation.is_zero_approx() else reference.basis.x
		var side := axis.cross(Vector3.UP)
		if side.dot(reference.basis.z) < 0.0: side = -side
		direction = axis * shot.offset.x + Vector3.UP * shot.offset.y + side * shot.offset.z
	var basis := facing(direction if not direction.is_zero_approx() else reference.basis.z)
	var viewport := camera.get_viewport().get_visible_rect().size
	var aspect := maxf(0.05, viewport.x / maxf(1.0, viewport.y))
	var half_lens := tan(deg_to_rad(shot.fov * 0.5))
	var tangents := Vector2(half_lens * aspect, half_lens) if camera.keep_aspect == Camera3D.KEEP_HEIGHT \
		else Vector2(half_lens, half_lens / aspect)
	var hud_frame := region != Rect2(Vector2.ZERO, Vector2.ONE)
	var limit := Vector2(1.0 + shot.edge_crop, 1.0) if hud_frame else Vector2(2.0, 2.0)
	var hull_edges := tangents * region.size * shot.hull_limit.abs().clamp(Vector2(0.15, 0.15), limit)
	var center_edges := tangents * region.size * shot.center_limit.abs().clamp(Vector2(0.15, 0.15), Vector2.ONE)
	var frame_center := (region.get_center() * 2.0 - Vector2.ONE) * Vector2(1.0, -1.0) * tangents
	var padding := maxf(0.34, camera.near * 2.0)
	var radius := (primary_bounds.size * primary.basis.get_scale().abs()).length() * 0.5
	var distance := padding if encounter else maxf(padding, radius * shot.offset.length())
	var points: Array[Vector3] = []
	for corner in 8:
		points.append(primary * primary_bounds.get_endpoint(corner))
	if encounter:
		for corner in 8:
			points.append(secondary * secondary_bounds.get_endpoint(corner))
	var hull_points := points.size()
	if encounter: points.append_array([first, second])
	var lateral: Array[Vector3] = []
	var vertical: Array[Vector3] = []
	var camera_basis := basis.transposed()
	for index in points.size():
		var relative := camera_basis * (points[index] - target)
		var edges := hull_edges if index < hull_points else center_edges
		lateral.append(Vector3(relative.x + frame_center.x * relative.z, relative.z, edges.x))
		vertical.append(Vector3(relative.y + frame_center.y * relative.z, relative.z, edges.y))
		distance = maxf(distance, relative.z + padding)
	distance = maxf(distance, maxf(fit_distance(lateral), fit_distance(vertical)))
	# Fit the frame around both silhouettes while keeping the authored emphasis when it fits.
	var correction := basis.x * (frame_offset(lateral, distance) - frame_center.x * distance)
	correction += basis.y * (frame_offset(vertical, distance) - frame_center.y * distance)
	return Transform3D(basis, target + correction + basis.z * distance)


## Work from a hull-relative rear-quarter rig. Keep the wide lens throughout the search.
static func pursuit(shot: Shot, reference: Transform3D, camera: Camera3D,
		primary: Transform3D, primary_bounds: AABB, secondary: Transform3D, secondary_bounds: AABB, region: Rect2) -> Transform3D:
	var first := primary * primary_bounds.get_center()
	var second := secondary * secondary_bounds.get_center()
	var forward := primary.basis.x.normalized().slide(Vector3.UP).normalized()
	if forward.is_zero_approx(): forward = first.direction_to(second).slide(Vector3.UP).normalized()
	var flank := forward.cross(Vector3.UP)
	if flank.dot(reference.basis.z) < 0: flank = -flank
	var radius := maxf(0.16, (primary_bounds.size * primary.basis.get_scale().abs()).length() * 0.5)
	var viewport := camera.get_viewport().get_visible_rect().size
	var aspect := maxf(0.05, viewport.x / maxf(1.0, viewport.y))
	var pitch := atan((1.0 - 2.0 * region.get_center().y) * tan(deg_to_rad(shot.fov * 0.5)))
	var window := Rect2(Vector2(0, region.position.y - 0.02), Vector2(1.0, region.size.y + 0.027))
	var best := INF
	var chosen := reference
	for distance: float in [0.72, 0.86, 1.0, 1.24, 1.53, 1.96, 2.48, 3.14]:
		for lateral: float in [0.72, 0.92, 1.20]:
			for elevation: float in [0.55, 0.88, 1.36]:
				var offset := forward * shot.offset.x + Vector3.UP * shot.offset.y * elevation + flank * shot.offset.z * lateral
				var origin := first + offset * radius * distance
				for emphasis: float in [shot.primary_weight - 0.12, shot.primary_weight, shot.primary_weight + 0.10]:
					var direction := origin.direction_to(second).lerp(origin.direction_to(first), emphasis)
					var basis := facing(-direction)
					basis = basis.rotated(basis.x, -pitch)
					var pose := Transform3D(basis, origin)
					var front := screen_bounds(pose, shot.fov, aspect, primary, primary_bounds, camera.near * 2.0)
					var rear := screen_bounds(pose, shot.fov, aspect, secondary, secondary_bounds, camera.near * 2.0)
					if not front.has_area() or not rear.has_area(): continue
					if not window.encloses(rear) or not window.has_point(front.get_center()): continue
					if front.end.y > window.end.y or front.position.y < window.position.y - 0.035: continue
					# Only the foreground may use the authored left crop; the target
					# stays fully inside the flight window and on the opposing side.
					if front.position.x < -shot.edge_crop or front.end.x > 1.0: continue
					if front.get_center().x >= rear.get_center().x: continue
					var clearance := rear.position.x - front.end.x
					var widths := Vector2(front.end.x - maxf(0.0, front.position.x), rear.size.x)
					var cost := (widths - shot.preferred_widths).abs().dot(Vector2(2.4, 0.9))
					cost += maxf(0.0, 0.018 - clearance) * 7.0
					cost += absf(front.get_center().x - 0.23) * 0.75
					cost += absf(rear.get_center().x - 0.71) * 0.45
					cost += maxf(0.0, rear.end.x - 0.91) * 1.5
					cost += maxf(0.0, 0.35 - widths.x) * 1.2
					cost += thirds_cost(front, rear, region) * 0.06 + distance * 0.045
					if cost < best:
						best = cost
						chosen = pose
	if best < INF: return chosen
	var safe := shot.duplicate() as Shot
	safe.framing = Shot.Framing.ENCOUNTER
	safe.hull_limit = Vector2(0.95, 0.95)
	return solve(safe, reference, camera, primary, primary_bounds, secondary, secondary_bounds, region)


## Evaluate a small set of viewpoints against actual projected hull size.
## Holding horizontal lens coverage across aspect ratios spends the wider
## rectangle on the encounter rather than on extra background.
static func compose_encounter(shot: Shot, reference: Transform3D, camera: Camera3D,
		primary: Transform3D, primary_bounds: AABB, secondary: Transform3D, secondary_bounds: AABB,
		region: Rect2, magnification := 1.0) -> Dictionary:
	var viewport := camera.get_viewport().get_visible_rect().size
	var aspect := maxf(0.05, viewport.x / maxf(1.0, viewport.y))
	var width_goal := shot.preferred_widths * magnification
	var nominal := tan(deg_to_rad(shot.fov * 0.5)) * (16.0 / 9.0) / aspect
	var recipe := shot.duplicate() as Shot
	var best := INF
	var result := {"pose": reference, "fov": shot.fov}
	for axial: float in [0.0, -0.36, 0.36, -0.72, 0.65, -1.02]:
		recipe.offset = shot.offset + Vector3(axial, 0.0, 0.0)
		recipe.offset.x = minf(-0.15, recipe.offset.x)
		for elevation: float in [0.0, -0.13, 0.13]:
			recipe.offset.y = shot.offset.y + elevation
			for lens: float in [1.0, 0.76, 1.25, 0.57]:
				recipe.fov = clampf(rad_to_deg(2.0 * atan(nominal * lens)), 6.0, 68.0)
				var pose := solve(recipe, reference, camera, primary, primary_bounds, secondary, secondary_bounds, region)
				var bounds_a := screen_bounds(pose, recipe.fov, aspect, primary, primary_bounds)
				var bounds_b := screen_bounds(pose, recipe.fov, aspect, secondary, secondary_bounds)
				if not bounds_a.has_area() or not bounds_b.has_area(): continue
				var clearance := bounds_b.position.x - bounds_a.end.x
				var widths := Vector2(bounds_a.size.x, bounds_b.size.x)
				var cost := (widths - width_goal).abs().dot(Vector2(1.15, 1.0))
				cost += maxf(0.0, 0.055 - clearance) * 5.0
				# Compose against thirds of the usable flight frame, not the full
				# display including cards. Allow either diagonal and preserve width.
				cost += thirds_cost(bounds_a, bounds_b, region) * 0.10
				# Confrontation must retain its established close-up coverage and
				# clear weapon lane; thirds refine composition within that envelope.
				if shot.edge_crop >= 0.06 and (widths.x < 0.31 or widths.y < 0.24 or clearance <= 0.03):
					cost += 10.0
				cost += absf(axial) * 0.033 + absf(lens - 1.0) * 0.027 + absf(elevation) * 0.15
				if cost < best:
					best = cost
					result = {"pose": pose, "fov": recipe.fov}
	return result


## Widen the lens around the encounter's projected midpoint, preserving its
## position in the HUD-safe composition rather than zooming about screen center.
static func widen_encounter(pose: Transform3D, fov: float,
		player: Node3D, enemy: Node3D, factor: float) -> Dictionary:
	var midpoint: Vector3 = (player.to_global(player.measure_hull().get_center()) + enemy.to_global(enemy.measure_hull().get_center())) * 0.5
	var at := pose.affine_inverse() * midpoint
	var next_fov := rad_to_deg(2.0 * atan(tan(deg_to_rad(fov * 0.5)) * factor))
	pose.origin += pose.basis.x * at.x * (1.0 - factor) + pose.basis.y * at.y * (1.0 - factor)
	return {"pose": pose, "fov": next_fov}


## Prefer opposing horizontal thirds and a balanced upper/lower diagonal.
## A level encounter is also valid; never force a tilt just to hit a grid point.
static func thirds_cost(a: Rect2, b: Rect2, region: Rect2) -> float:
	var first := (a.get_center() - region.position) / region.size.max(Vector2(0.01, 0.01))
	var second := (b.get_center() - region.position) / region.size.max(Vector2(0.01, 0.01))
	var horizontal := absf(first.x - 1.0 / 3.0) + absf(second.x - 2.0 / 3.0)
	var diagonal := minf(absf(first.y - 1.0 / 3.0) + absf(second.y - 2.0 / 3.0),
		absf(first.y - 2.0 / 3.0) + absf(second.y - 1.0 / 3.0))
	var level := absf(first.y - 0.5) + absf(second.y - 0.5) + 0.06
	return horizontal + minf(diagonal, level) * 0.65


static func screen_bounds(pose: Transform3D, fov: float, aspect: float,
		hull_pose: Transform3D, hull_bounds: AABB, clearance := 0.001) -> Rect2:
	var relative := pose.affine_inverse() * hull_pose
	var tangent := tan(deg_to_rad(fov * 0.5))
	var low := Vector2.INF
	var high := -Vector2.INF
	for i in 8:
		var point := relative * hull_bounds.get_endpoint(i)
		if point.z >= -clearance: return Rect2()
		var position := Vector2(0.5, 0.5) + Vector2(point.x / aspect, -point.y) / (-2.0 * point.z * tangent)
		low = low.min(position)
		high = high.max(position)
	return Rect2(low, high - low)


## Lens tangent of the outer plane touching a projected ellipsoid.
## The support axes are rows of the ellipsoid transform in camera space.
static func ellipsoid_tangent(axis: float, depth: float, support: Vector3, depth_support: Vector3) -> float:
	var a := depth * depth - depth_support.length_squared()
	if a <= 0.0: return 0.0
	var b := axis * depth - support.dot(depth_support)
	var c := axis * axis - support.length_squared()
	return maxf(0.0, (-b + sqrt(maxf(0.0, b * b - a * c))) / a)


# Each constraint contains the screen axis coordinate, depth toward camera, and tangent limit.
# Camera distance is the first point where every permitted pan interval overlaps.
static func fit_distance(constraints: Array[Vector3]) -> float:
	var distance := 0.0
	for left in constraints:
		for right in constraints:
			var fit := (left.x - right.x + left.z * left.y + right.z * right.y) / (left.z + right.z)
			distance = maxf(distance, fit)
	return distance


static func frame_offset(constraints: Array[Vector3], distance: float) -> float:
	var low := -INF
	var high := INF
	for point in constraints:
		var reach := (distance - point.y) * point.z
		low = maxf(low, point.x - reach)
		high = minf(high, point.x + reach)
	return clampf(0.0, low, maxf(low, high))


## Fit only the intended subjects, with a matching aim offset for the HUD flight area.
static func fit_cut(direction: Vector3, target: Vector3, fov: float, aspect: float,
		region: Rect2, points: PackedVector3Array, near: float) -> Transform3D:
	var basis := facing(direction)
	var inverse := basis.transposed()
	var tangent := tan(deg_to_rad(fov * 0.5)) * Vector2(aspect, 1.0)
	var sides := tangent * region.size
	var center := (region.get_center() * 2.0 - Vector2.ONE) * Vector2(1.0, -1.0) * tangent
	var distance := near * 2.0
	for point in points:
		var offset := inverse * (point - target)
		var x := absf(offset.x + center.x * offset.z) / sides.x
		var y := absf(offset.y + center.y * offset.z) / sides.y
		distance = maxf(distance, offset.z + maxf(near * 2.0, maxf(x, y)))
	var origin := target + basis * Vector3(-center.x * distance, -center.y * distance, distance)
	return Transform3D(basis, origin)


static func facing(direction: Vector3) -> Basis:
	var axis := direction.normalized()
	var up := Vector3.RIGHT if absf(axis.dot(Vector3.UP)) > 0.995 else Vector3.UP
	return Basis.looking_at(-axis, up)


static func radius_pose(center: Vector3, orientation: Basis, radius: float, offset: Vector3,
		fov: float, margin: float) -> Transform3D:
	# Fit the approved authored cinematic distances while sharing world-space orientation math.
	var distance := maxf(radius * offset.length(), radius / sin(deg_to_rad(fov * 0.5)) * margin)
	var basis := facing(orientation.orthonormalized() * offset)
	return Transform3D(basis, center + basis.z * distance)


static func apply(camera: Camera3D, backdrop: MeshInstance3D, pose: Transform3D, fov: float, viewport := Vector2.ZERO) -> void:
	camera.global_transform = pose
	camera.fov = fov
	if backdrop == null or backdrop.get_meta("infinite_panorama", false): return
	# Older flat backdrops follow the lens. Environment skies stay in world space.
	var depth := 100.0
	var mesh_size := backdrop.mesh.get_aabb().size
	if viewport == Vector2.ZERO: viewport = camera.get_viewport().get_visible_rect().size
	var aspect := viewport.x / maxf(1.0, viewport.y)
	var height := depth * tan(deg_to_rad(fov * 0.5)) * 2.4
	var scale_factor := maxf(height / maxf(0.1, mesh_size.y), height * aspect / maxf(0.1, mesh_size.x))
	backdrop.global_transform = Transform3D(pose.basis.scaled(Vector3.ONE * scale_factor), pose.origin - pose.basis.z * depth)
