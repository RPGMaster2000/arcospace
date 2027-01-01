extends RefCounted
## Contact-specific cosmetic adjustments to the production battle environment.
const Planets = preload("res://scripts/presentation/star_system/planet_models.gd")
const Settings = preload("res://resources/presentation/star_system_settings.tres")
# Title's ringed giant reference: a bounded 19–30% illuminated disk,
# near-black night-side surface, and a narrow bright limb.
const ORBITAL_NIGHT_FILL := 0.08
const ORBITAL_PHASE_MIN := -0.62
const ORBITAL_PHASE_MAX := -0.40
const STAR_DISTANCE := 12000.0
const Catalog = preload("res://scripts/presentation/environments/environment_catalog.gd")
# Keep seeded tint secondary to the art-directed key/fill relationship. These
# are shadowless lights: large universal fill floors erase the hull modelling.
const STELLAR_TINT_GAIN := 0.30
const MIN_CONTACT_FILL := 0.42
const MIN_CONTACT_LOCAL_FILL := 0.18
const MAX_CONTACT_AMBIENT := 0.12


# Stable cosmetics from the frozen snapshot, not combat RNG and not the
# camera's current pose. A historic snapshot/explicit dev audition remains
# compatible without requiring any new save fields.
static func sky_composition(snapshot: Dictionary, deep: bool) -> Dictionary:
	if not deep or not snapshot.has("run_seed"):
		return {"gain":0.16, "span":0.8, "layout":Vector4(0,0,0,1)}
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s:%s:%s:combat-sky" % [snapshot.run_seed, snapshot.get("system_number", 1), snapshot.get("starfront_cloud", 0)])
	return {"gain":rng.randf_range(0.28, 0.39), "span":rng.randf_range(0.74, 1.02),
		"layout":Vector4(rng.randf_range(-0.31, 0.31), rng.randf_range(-0.17, 0.17),
			rng.randf_range(-0.19, 0.19), 1.0 if rng.randf() > 0.5 else -1.0)}


static func orbital_composition(record: Dictionary) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s:combat-orbit" % record.seed)
	return {"side":-1.0 if rng.randf() < 0.5 else 1.0,
		"height":rng.randf_range(0.06, 0.20), "distance":rng.randf_range(120.0, 174.0),
		"edge":rng.randf_range(0.86, 1.10), "limb_angle":rng.randf_range(12.0, 36.0),
		"phase":rng.randf_range(ORBITAL_PHASE_MIN, ORBITAL_PHASE_MAX),
		"vertical":1.0 if rng.randf() > 0.22 else -1.0}


# Derive the sun once from the complete frozen composition, not the current
# drifting/cinematic camera. Dot(view, sun) < 0 gives a true crescent rather
# than a dark overlay; prefer a visible upper/lower limb on a cropped planet.
static func visible_surface_normals(pose: Transform3D, center: Vector3, radius: float,
		fov: float, aspect: float) -> PackedVector3Array:
	var result := PackedVector3Array()
	var offset := center - pose.origin
	var tangent := tan(deg_to_rad(fov * 0.5))
	for y in range(17):
		for x in range(31):
			var ray := (pose.basis * Vector3((float(x)/15.0 - 1.0)*tangent*aspect,
				(float(y)/8.0 - 1.0)*tangent, -1.0)).normalized()
			var projection := ray.dot(offset)
			var discriminant := projection * projection - offset.length_squared() + radius * radius
			if discriminant > 0.0 and projection > 0.0:
				result.append((ray * (projection - sqrt(discriminant)) - offset).normalized())
	return result


static func illuminated_fraction(normals: PackedVector3Array, direction: Vector3) -> float:
	var lit := 0
	for normal in normals:
		if normal.dot(direction) > 0.0: lit += 1
	return float(lit) / maxf(1.0, normals.size())


static func orbital_sun_direction(pose: Transform3D, center: Vector3, art: Dictionary,
		radius := 0.0, fov := 0.0) -> Vector3:
	var toward_view := (pose.origin - center).normalized()
	var right := (pose.basis.x - toward_view * pose.basis.x.dot(toward_view)).normalized()
	var up := toward_view.cross(right).normalized()
	var angle := deg_to_rad(float(art.limb_angle))
	var phase: float = art.phase
	var tangent := up * float(art.vertical) * cos(angle) - right * float(art.side) * sin(angle)
	var spread := sqrt(1.0 - phase * phase)
	var best := (tangent * spread + toward_view * phase).normalized()
	if radius <= 0.0 or fov <= 0.0: return best
	# A complete sphere can be a crescent yet show only its bright edge when
	# cropped by the battle camera (especially on narrow desktop/phone views).
	# Sample the frozen authored composition at three representative aspects.
	# Pick a seeded azimuth with a visible sliver and a predominantly dark
	# *visible* portion. This is a tiny one-time analytic ray/sphere solve, not
	# another viewport, per-frame search, camera-facing shader or RNG draw.
	var samples: Array[PackedVector3Array] = []
	for aspect in [1.50, 16.0/9.0, 2.24]:
		var normals := visible_surface_normals(pose, center, radius, fov, aspect)
		if not normals.is_empty(): samples.append(normals)
	if samples.is_empty(): return best
	var best_score := INF
	for delta in [0,-15,15,-30,30,-45,45,-60,60,-75,75,-90,90,-105,105,-120,120,-135,135,-150,150,-165,165,180]:
		var direction := (tangent.rotated(toward_view, deg_to_rad(delta)) * spread + toward_view * phase).normalized()
		var score := absf(delta) / 180.0 * 0.035
		for normals in samples:
			var fraction := illuminated_fraction(normals, direction)
			score += absf(fraction - 0.25) * 0.35 + maxf(fraction - 0.43, 0.0) * 15.0 + maxf(0.075 - fraction, 0.0) * 4.0
		if score < best_score:
			best_score = score
			best = direction
	return best

static func _aim_sun(board: Node, field: Node3D, direction: Vector3) -> Color:
	var sun := field.get_node_or_null("Sun") as DirectionalLight3D
	if sun == null: return Color("ffe4bf")
	# Godot's directional key points along local -Z; the planet shader
	# points toward its source, so both use the same fixed world direction.
	sun.look_at(sun.global_position - direction, Vector3.UP)
	if board.lighting_rig != null: board._lighting_reference = board.lighting_rig.capture_audition()
	return sun.light_color


static func _calibrate_surface(mesh: MeshInstance3D, star_position: Vector3, tint: Color) -> void:
	var material := mesh.material_override as ShaderMaterial
	if material == null or material.shader == null: return
	if material.shader.resource_path not in Planets.Lighting.SHADERS: return
	material.set_shader_parameter("stellar_lighting_enabled", true)
	material.set_shader_parameter("stellar_position", star_position)
	material.set_shader_parameter("stellar_dark_fill", ORBITAL_NIGHT_FILL)
	material.set_shader_parameter("orbital_crescent", true)
	material.set_shader_parameter("orbital_sun_tint", tint)


static func _authored_orbit(board: Node, field: Node3D, planet: MeshInstance3D) -> void:
	var art := orbital_composition({"seed": Catalog.cosmetic_seed(board.battle_environment)})
	var pose: Transform3D = board._authored_pose
	art.side = -1.0 if pose.basis.x.dot(planet.global_position - pose.origin) < 0.0 else 1.0
	var direction := orbital_sun_direction(pose, planet.global_position, art, planet.mesh.radius * planet.global_basis.get_scale().x, board.baseline_fov)
	var tint := _aim_sun(board, field, direction)
	var material := planet.material_override as ShaderMaterial
	# The authored ringed backdrop predates the chart materials. It has an
	# unshaded directional shader, so bind its own source to the same sun.
	if material != null and material.shader != null:
		planet.material_override = material.duplicate()
		if material.shader.resource_path == "res://shaders/orbital_giant.gdshader":
			planet.material_override.set_shader_parameter("sun_direction", direction)
			planet.material_override.set_shader_parameter("terminator", Vector2(-0.015, 0.26))
			planet.material_override.set_shader_parameter("night_fill", Color("101829"))
			planet.material_override.set_shader_parameter("night_rim", 0.035)
		else:
			_calibrate_surface(planet, planet.global_position + direction * STAR_DISTANCE, tint)


static func apply(board: Node, look: Dictionary) -> void:
	var field: Node3D = board.battle_camera.get_parent()
	if not look.is_empty() and board.lighting_rig != null:
		var sun: DirectionalLight3D = field.get_node_or_null("Sun")
		var fill: DirectionalLight3D = field.get_node_or_null("RimLight")
		if sun != null:
			sun.light_color = sun.light_color.lerp(Color.html(look.star_tint), STELLAR_TINT_GAIN)
		if fill != null and sun != null:
			fill.light_energy = clampf(fill.light_energy, MIN_CONTACT_FILL, sun.light_energy * 0.25)
		var environment: Environment = board.lighting_rig.world.environment
		environment.ambient_light_energy = clampf(environment.ambient_light_energy, 0.09, MAX_CONTACT_AMBIENT)
		board._lighting_reference = board.lighting_rig.capture_audition()
	var planet: MeshInstance3D = field.get_node_or_null("BackgroundObjects/Planet")
	if planet == null or not planet.mesh is SphereMesh: return
	if not look.get("orbit", false) or not look.has("planet"):
		_authored_orbit(board, field, planet)
		return
	if board.battle_setup.modifier != 0: return
	var record: Dictionary = look.planet
	var radius: float = planet.mesh.radius
	var art := orbital_composition(record)
	# Freeze a broad off-centre astronomical composition in authored camera
	# coordinates, leaving the central ship action clear. This never tracks the
	# moving camera. Keep the orbital station and secondary moon in world space.
	var pose: Transform3D = board._authored_pose
	var depth: float = art.distance
	var x: float = art.side * depth * art.edge * 0.37
	planet.global_position = pose.origin + pose.basis * Vector3(x, depth * art.height, -depth)
	var direction := orbital_sun_direction(pose, planet.global_position, art, radius * planet.global_basis.get_scale().x, board.baseline_fov)
	var stellar_direction := direction * STAR_DISTANCE
	var sun_tint := _aim_sun(board, field, direction)
	# Keep the detailed ring mesh for gas giants while matching their actual
	# seeded surface and atmosphere.
	var data := {"index": 0, "type": record.type, "radius": float(record.radius),
		"rotation": float(record.rotation), "material_seed": int(record.seed), "alien": record.get("alien", false),
		"licensed_skin": str(record.get("licensed_skin", "")), "licensed_detail": true,
		"licensed_flatten": float(record.get("licensed_flatten", 1.0))}
	var appearance: Node3D = Planets.build(data, Settings, true)
	appearance.name = "ContactPlanetAppearance"
	appearance.scale = Vector3.ONE * radius / data.radius
	planet.add_child(appearance)
	# Keep the entire surface, atmosphere and cloud composition at the authored
	# orbital scale; the original strategic instance remains parked on the map.
	for mesh: MeshInstance3D in appearance.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh is SphereMesh:
			mesh.mesh.radial_segments = maxi(mesh.mesh.radial_segments, 48)
			mesh.mesh.rings = maxi(mesh.mesh.rings, 24)
		_calibrate_surface(mesh, planet.global_position + stellar_direction, sun_tint)

	planet.mesh = null
	var rings: MeshInstance3D = planet.get_node_or_null("Rings")
	if rings != null:
		rings.visible = record.type == "gas_giant"
		if rings.visible and appearance.has_meta("licensed_skin") and rings.mesh is TorusMesh:
			var finish := Planets.Licensed.rings(appearance.get_meta("licensed_skin"), rings.mesh, planet.global_position + stellar_direction)
			if finish != null: rings.material_override = finish
