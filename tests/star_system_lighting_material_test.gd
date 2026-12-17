extends SceneTree
const Lighting = preload("res://scripts/presentation/star_system/stellar_lighting.gd")
const Planets = preload("res://scripts/presentation/star_system/planet_models.gd")
const Models = preload("res://scripts/presentation/star_system/destination_models.gd")
const Rim = preload("res://scripts/presentation/permanent_rim.gd")
var failures := 0
var checks := 0
func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	var settings = preload("res://resources/presentation/star_system_settings.tres").duplicate(true)
	var star := Vector3(2,1,-3)
	var tint: Color = Rim.MATERIAL.get_shader_parameter("edge_color")
	check(tint.b > tint.g * 2.0 and tint.g > tint.r, "Rim favors deep blue over cyan")
	check(is_equal_approx(float(Rim.MATERIAL.get_shader_parameter("strength")), 0.46), "Solid rim strength stays at the reduced calibration")
	check(is_equal_approx(float(Rim.PLANET_MATERIAL.get_shader_parameter("strength")), 0.23) and float(Rim.PLANET_MATERIAL.get_shader_parameter("edge_width")) < float(Rim.MATERIAL.get_shader_parameter("edge_width")), "Planet rim is half-strength and narrower")
	check(is_equal_approx(settings.orbit_color.a, 0.18) and settings.orbit_color.s > Color(0.38, 0.60, 0.72).s and is_equal_approx(settings.orbit_line_width, 1.50), "Orbital paths are modestly more opaque, saturated and wider")
	for kind in ["rocky","barren","terrestrial","frozen","desert","volcanic","gas_giant"]:
		var preset: ShaderMaterial = Planets.PRESETS[kind]
		var colors: Array = []
		for index in range(1,6): colors.append(preset.get_shader_parameter("color_%d" % index))
		var specimen := {"index":0,"radius":0.8,"type":kind,"material_seed":123,"rotation":0.3}
		var planet: Node3D = Planets.build(specimen,settings)
		Lighting.calibrate(planet,settings,star)
		var surface: ShaderMaterial = planet.get_node("Surface").material_override
		check(planet.get_node("Surface").material_overlay == Rim.PLANET_MATERIAL,"Solid planet surface has a gentler dedicated rim overlay")
		check(surface != preset and surface.get_shader_parameter("stellar_lighting_enabled") == true,"Map surface is an independent calibrated material")
		check(surface.get_shader_parameter("stellar_position") == star,"Translated star is used by the shader")
		check(is_equal_approx(surface.get_shader_parameter("stellar_contrast"), settings.day_night_contrast),
			"Planet detail preserves the authored day/night contrast")
		var source: NoiseTexture2D = preset.get_shader_parameter("noise")
		var noise: NoiseTexture2D = surface.get_shader_parameter("noise")
		check(noise.noise == source.noise and noise.width == settings.planet_noise_resolution and noise.height == noise.width,
			"Enhanced texture retains authored noise family at configured resolution")
		check(source.width == 128 and source.height == 128, "Shared preset texture is not resized")
		check(float(surface.get_shader_parameter("surface_detail")) > 0.0, "Enhanced surface detail is enabled")
		check(preset.get_shader_parameter("stellar_lighting_enabled") != true,"Other scenes' shared presets are not opted into map lighting")
		var expected_roughness: float = 0.72 if kind == "gas_giant" else (0.16 if kind == "terrestrial" else 0.55)
		check(is_equal_approx(float(surface.get_shader_parameter("minimum_roughness")), expected_roughness),
			"Gas, ocean and rocky material responses remain distinct")
		check(is_equal_approx(float(surface.get_shader_parameter("specular_strength")), 0.48 if kind == "terrestrial" else (0.18 if kind == "gas_giant" else 0.26)), "Ocean reflection differs from gas and rock")
		var atmosphere_count := 0
		for mesh in planet.find_children("*","MeshInstance3D",true,false):
			var air: ShaderMaterial = mesh.material_override as ShaderMaterial
			if air == null or not air.shader.resource_path.ends_with("atmosphere.gdshader"): continue
			atmosphere_count += 1
			check(is_equal_approx(float(air.get_shader_parameter("alpha")),0.32 if kind in ["terrestrial","frozen","gas_giant"] else 0.14),"Existing material families retain distinct atmosphere strengths")
		check(atmosphere_count == (0 if kind in ["rocky","barren"] else 1),"No new atmosphere shells or rocky-planet halos")
		for index in range(1,6): check(colors[index-1] == preset.get_shader_parameter("color_%d" % index),"Preset colors are never mutated")
		planet.free()
		var legacy_settings = settings.duplicate()
		legacy_settings.enhanced_planet_detail = false
		var legacy: Node3D = Planets.build(specimen, legacy_settings)
		var legacy_surface: ShaderMaterial = legacy.get_node("Surface").material_override
		check(legacy_surface.get_shader_parameter("noise") == source, "Legacy mode retains original texture")
		check(is_equal_approx(float(legacy_surface.get_shader_parameter("minimum_roughness")), 0.72 if kind == "gas_giant" else 0.55), "Legacy roughness retained")
		legacy.free()
	var original = load("res://scenes/ship_3d.tscn").instantiate()
	root.add_child(original)
	var map_ship: Node3D = Models.ship(preload("res://ships/player/endeavour.tres"))
	root.add_child(map_ship)
	var hull: ORMMaterial3D = map_ship.get_child(0).hull_material as ORMMaterial3D
	check(hull != null and hull.orm_texture != null, "Map inspection uses the authored packed alloy")
	if hull == null:
		map_ship.free()
		original.free()
		quit(1)
		return
	var color: Color = hull.albedo_color
	var damage_pass: Material = hull.next_pass
	Lighting.calibrate(map_ship,settings,star)
	check(hull.rim_enabled and is_equal_approx(hull.rim, settings.solid_rim_strength),"Native spacecraft rim is tuned and applied in place")
	check(hull.albedo_color == color and hull.next_pass == damage_pass,"Ship colors and existing damage/repair passes are retained")
	check(not original.hull_material.rim_enabled,"Battle ship keeps its original base material lighting")
	check(original.get_node("Body/Hull").material_overlay == Rim.MATERIAL and map_ship.get_child(0).get_node("Body/Hull").material_overlay == Rim.MATERIAL,"Battle, selection and map ship hulls use the permanent blue edge shader")
	check(original.get_node("Shield").material_overlay == null,"Transparent shields are excluded")
	var station := Models.build({"model_kind":"trading_outpost"}, RandomNumberGenerator.new())
	Lighting.calibrate(station,settings,star)
	for part in station.find_children("*","MeshInstance3D",true,false):
		var material := part.material_override as StandardMaterial3D
		check(material != null and material.rim_enabled and material.emission_enabled, "Textured emissive station receives rim without losing emission")
		check(part.material_overlay == Rim.MATERIAL,"Station mesh has permanent rim overlay")
	station.free()
	settings.directional_rim_intensity = 0.0
	Lighting.calibrate(map_ship,settings,star)
	check(not hull.rim_enabled and map_ship.get_child(0).get_node("Body/Hull").material_overlay == null,"Visual rim setting disables both map effects")
	check(original.get_node("Body/Hull").material_overlay == Rim.MATERIAL,"Disabling map rim does not change battle ship overlay")
	var fallback_settings = settings.duplicate()
	fallback_settings.imported_planets = false
	var fallback = Planets.build({"index":0,"radius":0.8,"type":"barren","material_seed":123,"rotation":0.0},fallback_settings)
	check(fallback.get_node("Surface").material_override.get_shader_parameter("stellar_lighting_enabled") == true,"GL-compatible fallback uses the same calibration")
	Lighting.calibrate(fallback,fallback_settings,star)
	check(fallback.get_node("Surface").material_overlay == null,"Disabled map rim remains disabled for fallback planets")
	fallback_settings.directional_rim_intensity = 0.14
	Lighting.calibrate(fallback,fallback_settings,star)
	check(fallback.get_node("Surface").material_overlay == Rim.PLANET_MATERIAL,"Fallback planet uses the same softer blue rim")
	fallback.free()
	map_ship.free()
	original.free()
	print("Lighting material isolation: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
