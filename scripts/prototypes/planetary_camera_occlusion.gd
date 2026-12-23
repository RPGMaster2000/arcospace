extends RefCounted
## Pure presentation: preserve the desired orbit unless the lens would enter
## the actual triangulated heightfield. Cut away only foreground geometry on
## the viewing rays to the two fighting formations.
const CAMERA_CLEARANCE := 1.4
const CUTAWAY_RADIUS := 3.2
const MAX_SAFE_PITCH := 86.0

var strength := 0.0
var eye := Vector4.ZERO
var ally := Vector4.ZERO
var enemy := Vector4.ZERO
var land := Vector2.ZERO
var sampled_eye := Vector3(INF, INF, INF)
var sampled_ally := Vector4(INF, INF, INF, INF)
var sampled_enemy := Vector4(INF, INF, INF, INF)
var published_land := Vector2(INF, INF)
var published_eye := Vector4(INF, INF, INF, INF)
var published_ally := Vector4(INF, INF, INF, INF)
var published_enemy := Vector4(INF, INF, INF, INF)

static func ground_clearance(field: Node3D, at: Vector3) -> float:
	var p := field.to_local(at)
	return p.y - float(field.height_at(p.x, p.z))

# Includes the HUD's lens-plane offset, so changing the elevation never
# reintroduces the old off-center engagement framing.
static func orbit_pose(focus: Vector3, yaw: float, pitch: float, distance: float, screen_offset: Vector2, height: float, fov: float) -> Transform3D:
	var azimuth := deg_to_rad(yaw)
	var elevation := deg_to_rad(pitch)
	var offset := Vector3(sin(azimuth)*cos(elevation), sin(elevation), cos(azimuth)*cos(elevation)) * distance
	var pose := Transform3D(Basis.IDENTITY, offset).looking_at(Vector3.ZERO, Vector3.UP)
	var units_per_pixel := 2.0 * distance * tan(deg_to_rad(fov * 0.5)) / maxf(height, 1.0)
	var aim := focus + (pose.basis.y * screen_offset.y - pose.basis.x * screen_offset.x) * units_per_pixel
	return Transform3D(pose.basis, aim + offset)

# Cheap sampled sight check against the same physical triangles. Avoid
# raising the camera for a tiny foreground prop; the shader handles those.
static func sight_clear(field: Node3D, origin: Vector3, targets: Array[Vector3]) -> bool:
	for target in targets:
		for i in range(1, 13):
			var at := origin.lerp(target, float(i) / 13.0)
			if ground_clearance(field, at) < .20: return false
	return true

static func safe_pose(field: Node3D, focus: Vector3, yaw: float, pitch: float, distance: float, screen_offset: Vector2, height: float, fov: float, targets: Array[Vector3] = []) -> Transform3D:
	var candidate := orbit_pose(focus, yaw, pitch, distance, screen_offset, height, fov)
	var angle := pitch
	var first_safe := candidate
	var has_safe := false
	# Keep the requested orbit if it is clear. If a ridge blocks the whole
	# fight, try a slightly higher angle before resorting to a large cutaway.
	while true:
		if ground_clearance(field, candidate.origin) >= CAMERA_CLEARANCE:
			if not has_safe:
				first_safe = candidate
				has_safe = true
			if sight_clear(field, candidate.origin, targets): return candidate
		if angle >= MAX_SAFE_PITCH: break
		angle = minf(MAX_SAFE_PITCH, angle + (8.0 if has_safe else 4.0))
		candidate = orbit_pose(focus, yaw, angle, distance, screen_offset, height, fov)
	# If no angle can clear all targets, keep the first safe lens position;
	# depth-bounded reveal corridors preserve readability at this angle.
	if has_safe: return first_safe
	# Pathological high ground: pull back at the steepest angle, rather than
	# looking out from inside a mesh. Bounded by actual height plus margin.
	for i in 4:
		distance += maxf(2.0, CAMERA_CLEARANCE - ground_clearance(field, candidate.origin) + 2.0)
		candidate = orbit_pose(focus, yaw, MAX_SAFE_PITCH, distance, screen_offset, height, fov)
		if ground_clearance(field, candidate.origin) >= CAMERA_CLEARANCE: return candidate
	return candidate

static func formation_target(formation: Node3D) -> Vector4:
	if not is_instance_valid(formation) or not formation.is_visible_in_tree(): return Vector4.ZERO
	var instrument = formation.get_node("FormationInstrument")
	if not instrument._present: return Vector4.ZERO
	# Center on the actual spread of the rendered units, not the road root.
	var at := Vector3.ZERO
	var count := 0
	for i in mini(6, formation.get_child_count()):
		var unit := formation.get_child(i) as Node3D
		if unit != null and unit.is_visible_in_tree():
			at += unit.global_position
			count += 1
	if count == 0: return Vector4.ZERO
	at = at / float(count) + Vector3.UP * 0.65
	return Vector4(at.x, at.y, at.z, CUTAWAY_RADIUS)

func update(camera: Camera3D, field: Node3D, groups: Array[Dictionary], lane: int, enabled: bool, delta: float, reduced_motion: bool) -> void:
	var target := 1.0 if enabled and lane >= 0 and lane < groups.size() else 0.0
	# Fade in quickly; restore gently after leaving the engagement. Reduced
	# motion avoids a decorative transition but never blocks visibility.
	strength = target if reduced_motion else move_toward(strength, target, maxf(delta, 0.0) * (8.0 if target > strength else 4.0))
	if target > 0.0:
		ally = formation_target(groups[lane].player)
		enemy = formation_target(groups[lane].enemy)
	var at := camera.global_position
	eye = Vector4(at.x, at.y, at.z, strength)
	# If the safer orbit already exposed the road, leave its terrain opaque.
	# Recheck only when the view/formation changes, not on every idle frame.
	if strength <= 0.0:
		land = Vector2.ZERO
		sampled_eye = Vector3(INF, INF, INF)
	elif at != sampled_eye or ally != sampled_ally or enemy != sampled_enemy:
		land = Vector2(_land_blocked(field, at, ally), _land_blocked(field, at, enemy))
		sampled_eye = at
		sampled_ally = ally
		sampled_enemy = enemy
	_publish()

static func _land_blocked(field: Node3D, from: Vector3, target: Vector4) -> float:
	if target.w <= 0.0: return 0.0
	var at := Vector3(target.x, target.y, target.z)
	var targets: Array[Vector3] = [at]
	return 0.0 if sight_clear(field, from, targets) else 1.0

func reset() -> void:
	strength = 0.0
	eye = Vector4.ZERO
	ally = Vector4.ZERO
	enemy = Vector4.ZERO
	land = Vector2.ZERO
	sampled_eye = Vector3(INF, INF, INF)
	_publish()

func _publish() -> void:
	if land != published_land:
		RenderingServer.global_shader_parameter_set(&"planetary_cutaway_land", land)
		published_land = land
	if eye != published_eye:
		RenderingServer.global_shader_parameter_set(&"planetary_cutaway_eye", eye)
		published_eye = eye
	if ally != published_ally:
		RenderingServer.global_shader_parameter_set(&"planetary_cutaway_ally", ally)
		published_ally = ally
	if enemy != published_enemy:
		RenderingServer.global_shader_parameter_set(&"planetary_cutaway_enemy", enemy)
		published_enemy = enemy

# CPU equivalent of the shader's aperture, used to verify a known
# foreground sample and a sample behind the troops without GPU readback.
static func aperture(at: Vector3, from: Vector3, target: Vector4) -> float:
	if target.w <= 0.0: return 0.0
	var path := Vector3(target.x, target.y, target.z) - from
	var span := maxf(path.length(), .001)
	var axis := path / span
	var relative := at - from
	var depth := relative.dot(axis)
	if depth <= .02 or depth >= span - .65: return 0.0
	var radius := target.w * clampf(depth / span, .12, 1.0)
	var gap := (relative - axis * depth).length()
	return (1.0 - smoothstep(radius * .68, radius, gap)) * smoothstep(.65, 1.2, span - depth)
