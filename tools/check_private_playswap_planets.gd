extends SceneTree
const Planets = preload("res://scripts/presentation/star_system/planet_models.gd")
const Licensed = Planets.Licensed
const Settings = preload("res://resources/presentation/star_system_settings.tres")
const ContactLook = preload("res://scripts/presentation/environments/contact_look.gd")
var checks := 0
var failures := 0
func _initialize() -> void: call_deferred("run")
func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func run() -> void:
	check(Licensed.available().size() == 29, "Twenty-nine owner-installed skins available")
	for skin in Licensed.all_skins():
		var kind: String = ""
		for family in Licensed.FAMILIES:
			if Licensed.valid_skin(family, skin):
				kind = family
				break
		var data := {"index":0,"type":kind,"radius":1.8,"rotation":.7,"material_seed":42,"licensed_skin":skin}
		var map := Planets.build(data, Settings, true)
		var surface: MeshInstance3D = map.get_node("Surface")
		var mat: ShaderMaterial = surface.material_override
		check(map.get_meta("licensed_skin","") == skin and mat.shader == Licensed.SURFACE, skin + " loads through actual planet builder")
		var color: Texture2D = mat.get_shader_parameter("surface_color")
		check(color != null and color.get_width() <= 1024 and not mat.get_shader_parameter("detail"), skin+" has bounded map texture")
		check(is_equal_approx(map.get_meta("radius"), 2.7) and is_equal_approx(surface.rotation.y, .7), skin+" keeps size, axis, rotation")
		check(surface.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, skin+" map casts no real-time shadows")
		data.licensed_detail = true
		var battle := Planets.build(data, Settings, true)
		var detail: ShaderMaterial = battle.get_node("Surface").material_override
		check(battle.get_meta("licensed_skin","") == skin and detail.get_shader_parameter("detail"), skin+" same battle skin, detailed tier")
		check(detail.get_shader_parameter("surface_color") != null and detail.get_shader_parameter("has_normal") and detail.get_shader_parameter("has_orm"), skin+" detailed texture maps")
		check(battle.get_node("Surface").mesh.radial_segments >= 96, skin+" smooth orbital silhouette")
		check(map.get_node("Surface").material_override != detail, skin+" independent map and battle material")
		var star := Vector3(8000, 4000, -6000)
		for layer in battle.find_children("*", "MeshInstance3D", true, false):
			ContactLook._calibrate_surface(layer, star, Color("ffe4bf"))
			check(layer.material_override.get_shader_parameter("orbital_crescent")
				and layer.material_override.get_shader_parameter("stellar_position") == star,
				skin+" actual detailed surface/cloud/atmosphere uses combat crescent")
		check(mat.get_shader_parameter("orbital_crescent") != true, skin+" strategic map retains its original lighting")
		if skin in ["city", "colony"]:
			check(detail.get_shader_parameter("has_emission"), skin+" original licensed emission map remains attached")
		if Licensed.texture(skin,"clouds",false) != null:
			check(map.has_node("Surface/LicensedClouds") and battle.has_node("Surface/LicensedClouds"), skin+" textured cloud shell")
		map.free()
		battle.free()
	var ring := Licensed.rings("gas-azure", TorusMesh.new(), Vector3(1,2,3))
	check(ring != null and ring.get_shader_parameter("ring_image") != null, "Licensed gas giant uses actual striped ring texture")
	var host = preload("res://scenes/expedition.tscn").instantiate()
	host.persistence_enabled = false
	host.rules = host.rules.duplicate(true)
	host.rules.game_mode = "defense"
	host.rules.debug_seed = 38
	host.rules.log_rolls = false
	root.add_child(host)
	for i in 12: await process_frame
	var map: Node = host.star_map
	var home: Node3D = map.planet_nodes.get(0)
	check(home != null and Licensed.HABITABLE.has(home.get_meta("licensed_skin","")), "Actual Starfront Homeworld uses habitat skin")
	var chosen: Array = []
	for planet in map.planet_nodes.values():
		var skin: String = planet.get_meta("licensed_skin","")
		check(not skin.is_empty() and not chosen.has(skin), "Actual procedural system has distinct installed skins")
		chosen.append(skin)
	# Use the actual nearest-contact snapshot at the Homeworld position.
	var prior = host.state.navigation.position
	var home_position: Vector3 = host.state.defense.home
	host.state.navigation.position = [home_position.x, home_position.y, home_position.z]
	var context: Dictionary = host.engagement._contact_context(map, host.state)
	host.state.navigation.position = prior
	check(context.orbit and context.planet.get("licensed_skin","") == home.get_meta("licensed_skin",""), "Battle contact receives exact real Homeworld skin")
	host.free()
	await process_frame
	print("Private planet library: %d checks, %d failures" % [checks,failures])
	quit(int(failures > 0))
