extends RefCounted
## Contact-specific cosmetic adjustments to the production battle environment.
const Planets = preload("res://scripts/presentation/star_system/planet_models.gd")
const Settings = preload("res://resources/presentation/star_system_settings.tres")
const ORBITAL_FILL_GAIN := 0.78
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
		"edge":rng.randf_range(0.86, 1.10), "light_yaw":rng.randf_range(-36.0, 36.0),
		"light_pitch":rng.randf_range(-18.0, 16.0)}


static func apply(board: Node, look: Dictionary) -> void:
	if look.is_empty(): return
	var field: Node3D = board.battle_camera.get_parent()
	if board.lighting_rig != null:
		var sun: DirectionalLight3D = field.get_node_or_null("Sun")
		var fill: DirectionalLight3D = field.get_node_or_null("RimLight")
		if sun != null:
			sun.light_color = sun.light_color.lerp(Color.html(look.star_tint), STELLAR_TINT_GAIN)
		if fill != null and sun != null:
			fill.light_energy = clampf(fill.light_energy, MIN_CONTACT_FILL, sun.light_energy * 0.25)
		var environment: Environment = board.lighting_rig.world.environment
		environment.ambient_light_energy = clampf(environment.ambient_light_energy, 0.09, MAX_CONTACT_AMBIENT)
		board._lighting_reference = board.lighting_rig.capture_audition()
	if not look.orbit or not look.has("planet") or board.battle_setup.modifier != 0: return
	var record: Dictionary = look.planet
	var planet: MeshInstance3D = field.get_node_or_null("BackgroundObjects/Planet")
	if planet == null or not planet.mesh is SphereMesh: return
	var radius: float = planet.mesh.radius
	var art := orbital_composition(record)
	# Freeze a broad off-centre astronomical composition in authored camera
	# coordinates, leaving the central ship action clear. This never tracks the
	# moving camera. Keep the orbital station and secondary moon in world space.
	var pose: Transform3D = board._authored_pose
	var depth: float = art.distance
	var x: float = art.side * depth * art.edge * 0.37
	planet.global_position = pose.origin + pose.basis * Vector3(x, depth * art.height, -depth)
	var star := field.get_node_or_null("Sun") as DirectionalLight3D
	var stellar_direction := Vector3(-300, 240, 250)
	if star != null:
		star.rotation_degrees += Vector3(art.light_pitch, art.light_yaw, 0.0)
		stellar_direction = star.global_basis.z * 600.0
		if board.lighting_rig != null:
			board._lighting_reference = board.lighting_rig.capture_audition()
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
		if mesh.material_override is ShaderMaterial:
			mesh.material_override.set_shader_parameter("stellar_position", planet.global_position + stellar_direction)
			# Reduce only the planet surface's night-side fill; ship lights and the atmospheric rim stay intact.
			if mesh.name == "Surface":
				mesh.material_override.set_shader_parameter("stellar_dark_fill", Settings.dark_side_fill * ORBITAL_FILL_GAIN)
				if mesh.material_override.shader.resource_path == "res://shaders/licensed_planet_surface.gdshader":
					mesh.material_override.set_shader_parameter("planet_bounce_gain", ORBITAL_FILL_GAIN)
	planet.mesh = null
	var rings: MeshInstance3D = planet.get_node_or_null("Rings")
	if rings != null:
		rings.visible = record.type == "gas_giant"
		if rings.visible and appearance.has_meta("licensed_skin") and rings.mesh is TorusMesh:
			var finish := Planets.Licensed.rings(appearance.get_meta("licensed_skin"), rings.mesh, planet.global_position + stellar_direction)
			if finish != null: rings.material_override = finish
