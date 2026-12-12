extends RefCounted
## Pure shot composition. Takes world transforms and local bounds from any scene host.
const Shot = preload("res://scripts/presentation/cameras/camera_shot.gd")


static func solve(shot: Shot, reference: Transform3D, camera: Camera3D,
		primary: Transform3D, primary_bounds: AABB, secondary: Transform3D,
		secondary_bounds: AABB, region := Rect2(Vector2.ZERO, Vector2.ONE)) -> Transform3D:
	if shot.framing == Shot.Framing.AUTHORED: return reference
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
	var limit := Vector2.ONE if hud_frame else Vector2(2.0, 2.0)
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
