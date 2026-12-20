extends RefCounted
## Contact-specific cosmetic adjustments to the production battle environment.
const Planets = preload("res://scripts/presentation/star_system/planet_models.gd")
const Settings = preload("res://resources/presentation/star_system_settings.tres")


static func apply(board: Node, look: Dictionary) -> void:
	if look.is_empty(): return
	var field: Node3D = board.battle_camera.get_parent()
	if board.lighting_rig != null:
		var sun: DirectionalLight3D = field.get_node_or_null("Sun")
		var fill: DirectionalLight3D = field.get_node_or_null("RimLight")
		if sun != null: sun.light_color = sun.light_color.lerp(Color.html(look.star_tint), 0.28)
		if fill != null: fill.light_energy = maxf(fill.light_energy, 0.68)
		var environment: Environment = board.lighting_rig.world.environment
		environment.ambient_light_energy = maxf(environment.ambient_light_energy, 0.20)
		board._lighting_reference = board.lighting_rig.capture_audition()
	if not look.orbit or not look.has("planet") or board.battle_setup.modifier != 0: return
	var record: Dictionary = look.planet
	# Gas giants keep the high-detail authored orbital composition and rings.
	if record.type == "gas_giant": return
	var planet: MeshInstance3D = field.get_node_or_null("BackgroundObjects/Planet")
	if planet == null or not planet.mesh is SphereMesh: return
	var radius: float = planet.mesh.radius
	var data := {"index": 0, "type": record.type, "radius": float(record.radius),
		"rotation": float(record.rotation), "material_seed": int(record.seed), "alien": record.get("alien", false)}
	var appearance: Node3D = Planets.build(data, Settings, true)
	appearance.name = "ContactPlanetAppearance"
	appearance.scale = Vector3.ONE * radius / data.radius
	planet.add_child(appearance)
	# Keep the entire surface, atmosphere and cloud composition at the authored
	# orbital scale; the original strategic instance remains parked on the map.
	for mesh: MeshInstance3D in appearance.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh is SphereMesh:
			mesh.mesh.radial_segments = 48
			mesh.mesh.rings = 24
		if mesh.material_override is ShaderMaterial:
			mesh.material_override.set_shader_parameter("stellar_position", planet.global_position + Vector3(-300, 240, 250))
	planet.mesh = null
	var rings: Node3D = planet.get_node_or_null("Rings")
	if rings != null: rings.hide()
