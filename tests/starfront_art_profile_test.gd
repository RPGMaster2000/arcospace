extends SceneTree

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

func backdrop(camera: Camera3D, settings: Resource, defense: bool, layers: Array = []) -> Node3D:
	var env := EnvironmentScene.new()
	camera.get_parent().add_child(env)
	env.configure(camera, settings, Visual.random_for(1042, 1, "background"), null, 1.0,
		{"background": layers}, defense)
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
	check(is_equal_approx(normal.sky.material_override.get_shader_parameter("star_size"), 1.0)
		and normal.atmospheric_accent == null, "Non-Starfront maps retain the original presentation")
	var tile := sky.get_shader_parameter("nebula_bank_texture") as Texture2D
	check(sky.get_shader_parameter("nebula_bank_enabled") == true and tile != null
		and tile.get_width() == 512 and tile.get_height() == 512
		and tile.resource_path.begins_with("res://third_party/screaming_brain_space/"),
		"The live Starfront sky inherits one compact CC0 nebula tile")
	check(is_equal_approx(sky.get_shader_parameter("nebula_chart_protection"), Art.nebula_chart_protection)
		and normal.sky.material_override.get_shader_parameter("nebula_bank_enabled") != true,
		"The centered mask is configured only on Starfront skies")
	var art: Resource = Art
	check(is_equal_approx(sky.get_shader_parameter("nebula_edge_boost"), Art.nebula_edge_boost)
		and is_equal_approx(sky.get_shader_parameter("nebula_fade_variation"), Art.nebula_fade_variation)
		and Art.nebula_chart_protection > 0.5 and Art.nebula_chart_protection < 0.76,
		"The live default feathers and brightens the outskirts while allowing more color through a still-protected center")
	check(is_equal_approx(sky.get_shader_parameter("nebula_texture_mask"), Art.nebula_texture_mask)
		and is_equal_approx(sky.get_shader_parameter("nebula_filament_peak"), Art.nebula_filament_peak)
		and Art.nebula_texture_mask > 0.0 and Art.nebula_filament_peak > Art.nebula_bank_peak,
		"Starfront enables the textured feather and gives saturated filaments separate peak headroom")
	var previous_choice: int = art.nebula_bank_choice
	var choices := {}
	for index in range(1, 4):
		art.nebula_bank_choice = index
		var candidate := backdrop(camera, settings, true)
		var texture := candidate.sky.material_override.get_shader_parameter("nebula_bank_texture") as Texture2D
		if texture != null: choices[texture.resource_path] = true
		candidate.free()
	art.nebula_bank_choice = previous_choice
	check(choices.size() == 3, "All three texture choices work through the actual environment")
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
