extends SceneTree

const Preferences = preload("res://scripts/ui/menu_preferences.gd")
const Art = preload("res://resources/presentation/starfront_art_profile.tres")
const MapSettings = preload("res://scripts/presentation/star_system/map_settings.gd")
const EnvironmentScene = preload("res://scripts/presentation/star_system/space_environment.gd")
const Visual = preload("res://scripts/presentation/star_system/visual_system.gd")
const Planets = preload("res://scripts/presentation/star_system/planet_models.gd")

var checks := 0
var failures := 0

func _initialize() -> void: run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func backdrop(camera: Camera3D, settings: Resource, defense: bool, layers: Array = [], painted: bool = false) -> Node3D:
	var env := EnvironmentScene.new()
	camera.get_parent().add_child(env)
	env.configure(camera, settings, Visual.random_for(1042, 1, "background"), null, 1.0,
		{"background": layers}, defense, "", painted)
	env.add_atmospheric_accent({}, camera, defense)
	return env

func run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var camera := Camera3D.new()
	world.add_child(camera)
	var settings := MapSettings.new()
	var normal := backdrop(camera, settings, false)
	var styled := backdrop(camera, settings, true)
	var sky: ShaderMaterial = styled.sky.material_override
	check(is_equal_approx(sky.get_shader_parameter("star_size"), Art.star_size)
		and is_equal_approx(sky.get_shader_parameter("star_density"), Art.star_density)
		and sky.get_shader_parameter("star_brightness") < 0.6,
		"Starfront stars use restrained, independently editable size, density and gain")
	check(is_equal_approx(sky.get_shader_parameter("star_resolution"), Art.star_resolution)
		and Art.star_resolution >= 700.0 and Art.star_density > 0.076
		and Art.star_size < 0.8,
		"The modern chart enables the denser, compact analytic pinpoint field")
	check(is_equal_approx(normal.sky.material_override.get_shader_parameter("star_size"), 1.0)
		and normal.atmospheric_accent == null, "Non-Starfront maps retain the original presentation")
	check(styled.dust.size() == 2 and normal.dust.size() == 2, "Map dust retains two batches")
	for layer in range(2):
		var dust: MultiMeshInstance3D = styled.dust[layer]
		var material := dust.multimesh.mesh.material as ShaderMaterial
		var span: float = material.get_shader_parameter("depth_span")
		var near: float = material.get_shader_parameter("near_depth")
		check(span > 20.0 and dust.multimesh.instance_count == normal.dust[layer].multimesh.instance_count,
			"Modern dust extends depth without increasing particle count")
		check(normal.dust[layer].multimesh.mesh.material.get_shader_parameter("depth_span") == 4.0,
			"Exploration keeps the prior depth cell")
		var rng := RandomNumberGenerator.new()
		rng.seed = 389024
		for index in dust.multimesh.instance_count:
			var depth := -EnvironmentScene.dust_position(rng, near, span).z
			check(depth >= near and depth <= near + span, "Seeded mote generator is in its broader depth cell")
			if DisplayServer.get_name() != "headless":
				var actual := -dust.multimesh.get_instance_transform(index).origin.z
				check(actual >= near and actual <= near + span, "Submitted mote is in its broader depth cell")
	var tile := sky.get_shader_parameter("nebula_bank_texture") as Texture2D
	check(sky.get_shader_parameter("nebula_bank_enabled") == true and tile != null
		and tile.get_width() == 1024 and tile.get_height() == 1024
		and tile.resource_path.begins_with("res://third_party/screaming_brain_space/"),
		"The live Starfront sky inherits one native 1024px CC0 nebula tile")
	check(is_equal_approx(sky.get_shader_parameter("nebula_chart_protection"), Art.nebula_chart_protection)
		and normal.sky.material_override.get_shader_parameter("nebula_bank_enabled") != true,
		"The centered mask is configured only on Starfront skies")
	var art: Resource = Art
	check(is_equal_approx(sky.get_shader_parameter("nebula_edge_boost"), Art.nebula_edge_boost)
		and is_equal_approx(sky.get_shader_parameter("nebula_fade_variation"), Art.nebula_fade_variation)
		and Art.nebula_chart_protection > 0.5 and Art.nebula_chart_protection < 0.76,
		"The live default feathers and brightens the outskirts while allowing more color through a still-protected center")
	check(sky.get_shader_parameter("nebula_punctuated") == true
		and sky.get_shader_parameter("fine_stars") == true
		and sky.get_shader_parameter("star_resolution") > 400.0
		and is_equal_approx(sky.get_shader_parameter("nebula_black_floor"), Art.nebula_black_floor),
		"Starfront uses a graded source and fine procedural stars at render resolution")
	var previous_choice: int = art.nebula_bank_choice
	var choices := {}
	for index in range(1, 4):
		art.nebula_bank_choice = index
		var candidate := backdrop(camera, settings, true)
		var texture := candidate.sky.material_override.get_shader_parameter("nebula_bank_texture") as Texture2D
		if texture != null:
			choices[texture.resource_path] = true
			check(texture.get_size() == Vector2(1024, 1024), "Each seeded palette loads at native 1024px")
		candidate.free()
	art.nebula_bank_choice = previous_choice
	check(choices.size() == 3, "All three texture choices work through the actual environment")
	var painted_choices := {}
	var first_basis := Basis.IDENTITY
	for index in range(1, 4):
		art.nebula_bank_choice = index
		camera.rotation.y = float(index) * 0.4
		var candidate := backdrop(camera, settings, true, [], true)
		var paint: ShaderMaterial = candidate.sky.material_override
		var texture := paint.get_shader_parameter("authored_cloud_texture") as Texture2D
		check(paint.get_shader_parameter("authored_cloud_bank") and texture != null,
			"Modern Starfront binds the authored cloud plate")
		if texture != null:
			painted_choices[texture.resource_path] = true
			check(texture.get_size() == Vector2(1859, 846), "Cloud plate keeps native ultrawide resolution")
		var basis: Basis = paint.get_shader_parameter("authored_cloud_basis")
		if index == 1: first_basis = basis
		else: check(basis == first_basis, "Clouds stay fixed in world space when overview yaw changes")
		check(is_equal_approx(paint.get_shader_parameter("authored_residual_tint_gain"), 1.10)
			and paint.get_shader_parameter("starfront_sky_dither"), "Clouds keep the approved tint lift and local sky dithering")
		candidate.free()
	art.nebula_bank_choice = previous_choice
	camera.rotation.y = 0.0
	check(painted_choices.size() == 3 and not normal.sky.material_override.get_shader_parameter("authored_cloud_bank")
		and not styled.sky.material_override.get_shader_parameter("authored_cloud_bank"),
		"All three painted profiles are distinct, and the ordinary/legacy sky stays untouched")
	var expanded := {}
	var old_paint_choice: int = art.painted_bank_choice
	for choice in range(1, 10):
		art.painted_bank_choice = choice
		var candidate := backdrop(camera, settings, true, [], true)
		var material: ShaderMaterial = candidate.sky.material_override
		var texture := material.get_shader_parameter("authored_cloud_texture") as Texture2D
		check(texture != null and material.get_shader_parameter("authored_cloud_bank"), "Explicit painted variant binds")
		if texture != null:
			expanded[texture.resource_path] = true
			check(texture.get_height() == 846 and texture.get_width() >= 1859, "Expanded banks preserve ultrawide resolution")
		var palette: Array = art.painted_palette(choice - 1)
		var ink: Color = palette[1]
		var actual: Vector3 = material.get_shader_parameter("nebula_highlight_tint")
		check(actual.is_equal_approx(Vector3(ink.r, ink.g, ink.b)), "Painted variant informs its own scene hue")
		candidate.free()
	art.painted_bank_choice = 0
	var seeded := {}
	var deterministic := true
	for sample in range(64):
		for legacy in range(3):
			var choice: int = art.painted_bank_index(legacy, sample)
			seeded[choice] = true
			deterministic = deterministic and choice == art.painted_bank_index(legacy, sample)
	check(expanded.size() == 9 and seeded.size() == 9 and deterministic, "Nine painted variants are selectable and deterministic")
	art.painted_bank_choice = old_paint_choice
	check(is_instance_valid(styled.atmospheric_accent) and styled.layers.size() == 1,
		"A quiet Starfront sky uses one localized licensed panorama")
	if is_instance_valid(styled.atmospheric_accent):
		var panel := styled.atmospheric_accent.material_override as ShaderMaterial
		var asset := panel.get_shader_parameter("source_texture") as Texture2D
		check(asset != null and asset.resource_path.begins_with("res://third_party/willosuna_space/")
			and float(panel.get_shader_parameter("foreground_protection")) >= 0.8,
			"The asset is already licensed in the repo and fades behind the tactical foreground")
		var repeat := backdrop(camera, settings, true)
		check(repeat.atmospheric_accent.material_override.get_shader_parameter("source_texture") == asset
			and repeat.atmospheric_accent.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] == styled.atmospheric_accent.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX],
			"Same seed yields the same panorama and framing")
	var saved_cutout := Preferences.celestial_cutouts()
	check(not saved_cutout and styled.get_node_or_null("CelestialCutoutPreview") == null,
		"The normal Starfront sky is unchanged by the off-by-default preview")
	var settings_menu = preload("res://scripts/ui/settings_menu.gd").new()
	root.add_child(settings_menu)
	settings_menu.present()
	var preview := settings_menu.find_child("CelestialCutouts", true, false) as CheckButton
	check(is_instance_valid(preview) and not preview.button_pressed, "Graphics exposes a separate opt-in control")
	if is_instance_valid(preview):
		preview.button_pressed = true
		var art_layer := styled.get_node_or_null("CelestialCutoutPreview")
		check(is_instance_valid(art_layer) and art_layer.visible and art_layer.get_child_count() == 2
			and sky.get_shader_parameter("nebula_bank_enabled") == false and not styled.atmospheric_accent.visible,
			"Preview uses just two cutout layers in place of the existing nebula and photo")
		if is_instance_valid(art_layer):
			var cloud := art_layer.get_node("NebulaFilament").material_override as ShaderMaterial
			var body := art_layer.get_node("DistantCelestialBody").material_override as ShaderMaterial
			var image := (body.get_shader_parameter("source_texture") as Texture2D).get_image()
			check(cloud.get_shader_parameter("cutout_mode") == 2 and body.get_shader_parameter("cutout_mode") == 1
				and cloud.get_shader_parameter("opacity") == 1.0 and body.get_shader_parameter("opacity") == 1.0
				and image != null and image.get_pixel(0, 0).a == 0.0,
				"Materials use full opacity; distant planet uses its actual transparent PNG")
			check(not normal.has_node("CelestialCutoutPreview"), "Preview does not change ordinary sky modes")
			preview.button_pressed = false
			check(not art_layer.visible and sky.get_shader_parameter("nebula_bank_enabled") == true
				and styled.atmospheric_accent.visible, "Turning the preview off restores the current backdrop")
	Preferences.set_celestial_cutouts(saved_cutout)
	settings_menu.dismiss()
	settings_menu.free()
	var layer := {"size": [30, 20], "kind": 0, "color": Color("365382"), "opacity": 0.14,
		"rotation": 0.0, "variation": 1.0, "yaw": 0.5, "pitch": 0.15}
	var busy := backdrop(camera, settings, true, [layer, layer])
	check(busy.layers.size() == 2 and busy.atmospheric_accent == null, "Busy skies do not stack another panorama")
	var hues := {}
	for seed in range(10, 34):
		var data := {"index": 1, "type": "gas_giant", "radius": 0.9, "rotation": 0.4, "material_seed": seed}
		var model := Planets.build(data, settings, true)
		var legacy := Planets.build(data, settings)
		var color: Color = model.get_node("Surface").material_override.get_shader_parameter("color_1")
		var baseline: Color = legacy.get_node("Surface").material_override.get_shader_parameter("color_1")
		hues[roundi(color.h * 100.0)] = true
		check(model.get_meta("radius") == legacy.get_meta("radius") and color != baseline,
			"Seeded color changes surface appearance without changing body dimensions")
		model.free()
		legacy.free()
	check(hues.size() >= 5, "A seeded range yields visibly different gas-giant palettes")
	world.free()
	print("Starfront art profile: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
