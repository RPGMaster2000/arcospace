extends SceneTree
## Render the developer-selected late environments in the production expedition scene.
const State = preload("res://scripts/expedition_state.gd")
const Rules = preload("res://encounters/expedition_rules.tres")
const Variation = State.SystemVariation
const Names = preload("res://scripts/presentation/star_system/astronomical_names.gd")
const Art = preload("res://resources/presentation/starfront_art_profile.tres")
const Preferences = preload("res://scripts/ui/menu_preferences.gd")
var failures := 0
var checks := 0


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, text: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(text)


func settle() -> void:
	for frame in 4: await process_frame


func check_opening_readability(map: Control) -> void:
	var light: Resource = map._scene_lighting
	check(light != map.settings and light.dark_side_fill > map.settings.dark_side_fill * 0.70
		and light.solid_fill_energy > map.settings.solid_fill_energy * 0.60
		and light.ambient_light_energy < map.settings.ambient_light_energy,
		"Starfront lifts dark bodies locally without replacing the darker grade")
	var Planets = preload("res://scripts/presentation/star_system/planet_models.gd")
	for planet in map.planet_nodes.values():
		var body: ShaderMaterial = planet.get_node("Surface").material_override
		check(is_equal_approx(float(body.get_shader_parameter("planet_exposure")), Planets.STARFRONT_EXPOSURE),
			"Planet-only exposure lift is applied on the modern Starfront map")
	var unrelated := Planets.build({"index": 0, "type": "rocky", "radius": 0.6, "rotation": 0.0, "material_seed": 12}, map.settings)
	var ungraded: Variant = unrelated.get_node("Surface").material_override.get_shader_parameter("planet_exposure")
	check(ungraded == null or is_equal_approx(float(ungraded), 1.0),
		"Non-map planet materials keep their original exposure")
	unrelated.free()
	var sun = map.objects[-100]
	var sun_material: ShaderMaterial = sun.material_override
	check(float(sun_material.get_shader_parameter("corona_spread")) < map.settings.sun_corona_spread
		and bool(sun_material.get_shader_parameter("map_corona_visibility")),
		"The optical halo is tighter and still respects projected visibility")
	var unit_radius: float = State.EnvironmentData.Solar.CORE_RADIUS_PER_SCALE
	var expected_radius: float = Variation.star_radius(map.system_variation, map.settings.sun_core_scale * unit_radius)
	var solar := preload("res://scripts/presentation/star_system/solar_interference.gd").primary(map.environment_instances())
	if not solar.is_empty(): expected_radius = float(solar.configuration.star_radius)
	check(is_equal_approx(float(sun_material.get_shader_parameter("core_scale")), expected_radius / unit_radius),
		"Readability does not change the apparent star core or gameplay radius")
	var planet_orbits: Array = map.orbit_nodes.values()
	check(not planet_orbits.is_empty(), "Opening map contains orbital guides")
	if not planet_orbits.is_empty():
		var ink: Color = planet_orbits[0].material_override.get_shader_parameter("line_color")
		check(is_equal_approx(ink.a, map.settings.orbit_color.a * Art.inactive_orbit_gain), "Inactive orbit guides recede")
	var destination := -1
	for key in map.visual_data.assignments:
		if int(key) >= 0 and map.markers.has(key):
			destination = key
			break
	check(destination >= 0, "Opening map has a selectable planetary destination")
	if destination >= 0:
		var marker = map.markers[destination]
		var hitbox: Rect2 = marker.get_global_rect()
		var orbit = map.orbit_nodes[map.visual_data.assignments[destination]]
		var mesh: Mesh = orbit.mesh
		map._select_destination(destination)
		check(orbit.material_override.get_shader_parameter("line_color") == Art.selected_orbit_color
			and marker.planet_name.get_theme_color("font_color") == Art.priority_name_color,
			"The selected destination gets a bright route guide and neutral name")
		check(marker.get_global_rect() == hitbox and orbit.mesh == mesh,
			"Visual emphasis never moves the touch target or rebuilds the orbit")
		map._select_destination(-1)
		var ink: Color = orbit.material_override.get_shader_parameter("line_color")
		check(is_equal_approx(ink.a, map.settings.orbit_color.a * Art.inactive_orbit_gain),
			"Deselect restores the subdued orbit")
	check(is_equal_approx(map.defense_effects.home_panel.get_theme_stylebox("panel").bg_color.a, Art.homeworld_plate_opacity),
		"Homeworld callout has dedicated backing to separate it from the sky")


func capture_opening_color_comparisons(map: Control) -> void:
	if DisplayServer.get_name() == "headless": return
	var target := "res://.godot/testlogs/starfront-color"
	if DirAccess.make_dir_recursive_absolute(target) != OK: return
	var old_size := root.size
	root.size = Vector2i(1920, 864)
	await settle()
	var sky := map.background.sky.material_override as ShaderMaterial
	var previous_pause := paused
	paused = true
	await RenderingServer.frame_post_draw
	var new_sky := root.get_texture().get_image()
	# Isolate resolution from differences between the two supplied archives.
	# This is a downsample of the identical 1024px source, not the old art.
	var texture := sky.get_shader_parameter("clean_nebula_texture") as Texture2D
	var source_512 := texture.get_image() if texture != null else null
	var low_sky: Image
	if source_512 != null and not source_512.is_empty():
		source_512.clear_mipmaps()
		source_512.resize(512, 512, Image.INTERPOLATE_LANCZOS)
		source_512.generate_mipmaps()
		sky.set_shader_parameter("clean_nebula_texture", ImageTexture.create_from_image(source_512))
		await RenderingServer.frame_post_draw
		low_sky = root.get_texture().get_image()
		sky.set_shader_parameter("clean_nebula_texture", texture)
	var reference := {
		"starfront_atmosphere": false, "nebula_punctuated": false, "fine_stars": false, "star_resolution": 220.0,
		"star_density": 0.095, "star_brightness": 0.38, "star_size": 0.70,
		"space_color": Vector3(0.002, 0.004, 0.008),
		"cloud_intensity": float(sky.get_shader_parameter("cloud_intensity")) * 0.105 / Art.cloud_intensity,
	}
	var saved := {}
	for key: String in reference:
		saved[key] = sky.get_shader_parameter(key)
		sky.set_shader_parameter(key, reference[key])
	await RenderingServer.frame_post_draw
	var feathered := root.get_texture().get_image()
	for key: String in saved: sky.set_shader_parameter(key, saved[key])
	paused = previous_pause
	root.size = old_size
	await settle()
	var renderer := RenderingServer.get_current_rendering_method()
	if new_sky == null or feathered == null or new_sky.is_empty() or feathered.is_empty():
		check(false, "Fixed-camera Starfront A/B produced two images")
		return
	check(new_sky.save_png("%s/%s-soft-atmosphere.png" % [target, renderer]) == OK
		and feathered.save_png("%s/%s-291-sky-reference.png" % [target, renderer]) == OK,
		"Fixed-camera Starfront A/B saves both new art and #291 shader calibration reference")
	check(low_sky != null and not low_sky.is_empty()
		and low_sky.save_png("%s/%s-soft-atmosphere-512-downsample.png" % [target, renderer]) == OK,
		"Save a same-palette 512px render to isolate source resolution from art changes")


func check_opening_scattering_depth() -> void:
	var old_settings := ConfigFile.new()
	old_settings.load(Preferences.PATH)
	var old_value: Variant = old_settings.get_value("presentation", "stellar_shafts") if old_settings.has_section_key("presentation", "stellar_shafts") else null
	old_settings.set_value("presentation", "stellar_shafts", true)
	check(old_settings.save(Preferences.PATH) == OK, "Simulate legacy user with light shafts enabled")
	var rules = Rules.duplicate(true)
	var state := State.new()
	state.start(0, rules, 214)
	var host = load("res://scenes/expedition.tscn").instantiate()
	host.persistence_enabled = false
	host.play_system_intro = false
	host.rules = rules
	host.resume_data = {"state":state, "battle":{}}
	root.size = Vector2i(960, 540)
	root.add_child(host)
	await settle()
	var map = host.star_map
	check_opening_readability(map)
	await capture_opening_color_comparisons(map)
	var saved_shafts := Preferences.stellar_shafts()
	check(not saved_shafts and not map.visual_root.has_node("StellarShafts"),
		"Opening Starfront has no scattering volume even with legacy ON preference")
	map._sync_stellar_shafts(true) # Explicit isolated legacy fixture; no player setting.
	var camera: Camera3D = map.camera
	var field := map.visual_root.get_node_or_null("StellarShafts/SystemScatteringField") as MeshInstance3D
	check(host.state.system_number == 1 and host.state.defense != null and field != null,
		"Opted-in opening Starfront has the production scattering field")
	if field != null:
		map.camera.zoom_by(100.0)
		map.camera.zoom_scale = map.camera.zoom_target
		map.camera.overview(map.settings, true)
		await settle()
		var close_far := camera.far
		map.camera.zoom_by(0.001)
		map.camera.zoom_scale = map.camera.zoom_target
		map.camera.overview(map.settings, true)
		await settle()
		var bounds := field.custom_aabb
		# The shader draws back faces. Check the center and both sides of
		# the real map viewport, including a rotated and tilted overview.
		for angles in [Vector2.ZERO, Vector2(40, -20)]:
			map.camera.set_overview_angles(angles.x, angles.y)
			await settle()
			var forward := -camera.global_basis.z
			var viewport_size := Vector2(map.viewport.size)
			var farthest_depth := 0.0
			for position in [Vector2(0.25, 0.5), Vector2(0.5, 0.5), Vector2(0.75, 0.5)]:
				var ray := camera.project_ray_normal(viewport_size * position)
				var back_face = bounds.intersects_segment(
					field.to_local(camera.global_position + ray * 1000.0),
					field.to_local(camera.global_position))
				if back_face is Vector3:
					farthest_depth = maxf(farthest_depth, forward.dot(field.to_global(back_face) - camera.global_position))
			print("Opening Starfront far zoom %s: far=%.2f scattering depth=%.2f" % [angles, camera.far, farthest_depth])
			check(farthest_depth > 0.0 and camera.far > farthest_depth,
				"Full opening Starfront zoom keeps the scattering back face inside the camera")
		map.camera.set_overview_angles(0.0, 0.0)
		map.camera.zoom_by(100.0)
		map.camera.zoom_scale = map.camera.zoom_target
		map.camera.overview(map.settings, true)
		await settle()
		check(is_equal_approx(camera.far, close_far), "Zooming back in restores the normal far plane")
	map._sync_stellar_shafts(false)
	check(not map.visual_root.has_node("StellarShafts"), "Fixture removal unmounts the volume")
	var restored := ConfigFile.new()
	restored.load(Preferences.PATH)
	if old_value == null: restored.erase_section_key("presentation", "stellar_shafts")
	else: restored.set_value("presentation", "stellar_shafts", old_value)
	restored.save(Preferences.PATH)
	host.free()
	await process_frame


func check_system_palettes(rendered: bool, method: String) -> void:
	for system_name in ["Belel", "Capella"]:
		var seed_value := -1
		for candidate in range(1, 2000):
			if Names.system_name(candidate, 1) == system_name:
				seed_value = candidate
				break
		check(seed_value > 0, "Find an opening seed for " + system_name)
		if seed_value < 0: continue
		var state := State.new()
		state.start(0, Rules, seed_value)
		var host = load("res://scenes/expedition.tscn").instantiate()
		host.persistence_enabled = false
		host.play_system_intro = false
		host.rules = Rules
		host.resume_data = {"state":state, "battle":{}}
		root.size = Vector2i(1920, 864) if rendered else Vector2i(960, 540)
		root.add_child(host)
		await settle()
		var map = host.star_map
		var sky: ShaderMaterial = map.background.sky.material_override
		var tile: Texture2D = sky.get_shader_parameter("nebula_bank_texture")
		var index := 0 if system_name == "Belel" else 2
		var palette: Array = Art.system_palette(index)
		var tint: Color = palette[1]
		check(map.visual_data.name == system_name and tile.resource_path.ends_with(
			"blue-2.png" if index == 0 else "green-6.png"), "Named sky bank selected in live Starfront: " + system_name)
		check(sky.get_shader_parameter("nebula_highlight_tint") == Vector3(tint.r, tint.g, tint.b)
			and map._map_environment.ambient_light_color == map.settings.ambient_light_tint.lerp(Color("b8c6df").lerp(tint, 0.34), 0.45)
			and map._map_environment.adjustment_enabled == false
			and sky.get_shader_parameter("starfront_atmosphere") == true,
			"Authored ambient and sky identity, without forcing a custom grade: " + system_name)
		if rendered:
			await RenderingServer.frame_post_draw
			var folder := "res://.godot/testlogs/starfront-color"
			var image := root.get_texture().get_image()
			check(DirAccess.make_dir_recursive_absolute(folder) == OK and image.get_size() == Vector2i(1920, 864)
				and image.save_png("%s/%s-%s-system-grade.png" % [folder, method, system_name.to_lower()]) == OK,
				"Save the named opening Starfront palette: " + system_name)
		host.free()
		await process_frame


func run() -> void:
	var rendered := DisplayServer.get_name() != "headless"
	var method := RenderingServer.get_current_rendering_method()
	if rendered and not OS.get_cmdline_user_args().is_empty():
		check(method == OS.get_cmdline_user_args()[0], "Requested renderer initialized")
	await check_opening_scattering_depth()
	await check_system_palettes(rendered, method)
	var examples := Variation.ARCHETYPES + ["binary"] if "--capture-all" in OS.get_cmdline_user_args() else ["crowded", "binary"]
	for label in examples:
		var archetype: String = "asymmetric" if label == "binary" else label
		var config := {"mode":"defense","stage":5,"rank":-1,"environment":archetype,
			"seed":"214","binary":int(label == "binary")}
		if label == "binary": config.size_class = "Expansive"
		var state := State.new()
		state.start(0, Rules, 0, config)
		check(state.seed_used == 214 and state.system_variation.archetype == archetype, "Developer seed and archetype apply " + label)
		var host = load("res://scenes/expedition.tscn").instantiate()
		host.persistence_enabled = false
		host.play_system_intro = false
		host.resume_data = {"state":state, "battle":{}}
		host.rules = Rules
		root.size = Vector2i(960, 540)
		root.add_child(host)
		await settle()
		var map = host.star_map
		var model: MeshInstance3D = map.objects[-100]
		var multiplier: float = model.material_override.get_shader_parameter("core_scale")
		check(is_equal_approx(multiplier, float(state.system_variation.star_radius) / State.EnvironmentData.Solar.CORE_RADIUS_PER_SCALE),
			"Visible central radius follows committed class")
		var companion: Node3D = map.visual_root.get_node_or_null("VisualCompanionStar")
		check((companion != null) == (label == "binary"), "Binary visibility follows committed record")
		var radii := State.SystemLayout.planetary_radii(state.encounters, state.system_variation.planet_scales)
		for index in radii:
			var planet: Node3D = map.objects[index]
			check(planet.position.distance_to(state.defense.anchors[index]) < 0.001, "Rendered planet at authoritative destination")
			check(is_equal_approx(float(planet.get_meta("radius")) * 1.035, float(radii[index])),
				"Rendered planet matches clearance radius")
			var expected_type: String = state.system_variation.planet_types[str(index)]
			var post: Dictionary = state.defense.snapshot().get("invasion", {}).get("planets", {}).get(str(index), {})
			var alien := false
			if not post.is_empty():
				var theme: int = int(post.environment)
				expected_type = ["frozen", "desert", "volcanic", "terrestrial", "barren", "terrestrial"][theme]
				alien = theme == 5
			var appearance: Dictionary = map.visual_data.planets[map.visual_data.assignments[index]]
			check(appearance.type == expected_type and appearance.get("alien", false) == alien,
				"Planetary PoI appearance matches committed ground theme or ordinary geometry")
		for dimensions in ([Vector2i(960, 540), Vector2i(686, 384)] if label == "binary" else [Vector2i(960, 540)]):
			root.size = dimensions
			await settle()
			map.fit_overview()
			# fit_overview changes the camera immediately, but the marker layer
			# projects and resolves HUD occlusion in its next _process pass.
			# Sample the fitted camera and its markers in the same settled frame.
			await settle()
			var bounds := Rect2(Vector2.ZERO, Vector2(map.viewport.size))
			var visible := 0
			for index in state.defense.anchors:
				var point: Vector2 = map.camera.unproject_position(map.objects[index].position)
				check(bounds.has_point(point), "Fit projects the whole playable environment")
				visible += int(map.markers[index].is_visible_in_tree())
			if visible == 0:
				print("Environment marker diagnostics: archetype=%s window=%s map=%s HUD=%s camera=%s focused=%s introducing=%s" % [
					label, dimensions, map.get_global_rect(), map.hud_regions, map.camera.global_position, map.focused, map.introducing])
				for index in state.defense.anchors:
					var marker: Button = map.markers[index]
					print("Destination %s: marker=%s anchor=%s shown=%s model=%s" % [index,
						marker.get_global_rect(), map.camera.unproject_position(map.objects[index].position),
						marker.is_visible_in_tree(), map.objects[index].visible])
			check(visible > 0, "Destination markers retained")
			if rendered and dimensions.x == 960:
				await RenderingServer.frame_post_draw
				var path := "res://.godot/testlogs/later-starfront"
				DirAccess.make_dir_recursive_absolute(path)
				root.get_texture().get_image().save_webp("%s/%s-%s.webp" % [path, method, label], false, 0.80)
		host.free()
		await process_frame
	print("Starfront environment rendering: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
