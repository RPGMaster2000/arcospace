extends SceneTree
# Run headless for isolation/integration checks; rendering also checks shaders and writes screenshots.
const Board = preload("res://scenes/board_3d.tscn")
const Planet = preload("res://scenes/battlefield_planetary_orbit.tscn")
const Catalog = preload("res://scripts/presentation/environments/environment_catalog.gd")
const Setup = preload("res://scripts/combat/battle_setup.gd")
const Art = preload("res://resources/presentation/starfront_art_profile.tres")
const Rig = preload("res://scripts/presentation/lighting/light_rig.gd")
var checks: int = 0
var failures: int = 0
func _initialize() -> void: call_deferred("run")
func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
func settle() -> void:
	for i in range(8): await process_frame
func run() -> void:
	# Full standalone/headless matrix; hosted GL splits the same three sizes.
	var sizes := [Vector2i(1280,720), Vector2i(1680,720), Vector2i(960,540)]
	if "--split-environments" in OS.get_cmdline_user_args(): sizes = [sizes[0]]
	await run_cases(sizes, true)

func run_cases(sizes: Array, include_isolation: bool) -> void:
	var paths: Array = preload("res://scripts/board_3d.gd").BATTLEFIELDS
	if include_isolation: await check_scene_isolation(paths)
	await check_matrix(paths, sizes)
	if include_isolation: await check_modifier_override(paths)
	print("Battlefield environments: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)

func check_scene_isolation(paths: Array) -> void:
	# Inspect scene-local Resources in isolation, including duplicate instances of one scene.
	for scene in paths + [Planet]:
		var a = scene.instantiate()
		var b = scene.instantiate()
		root.add_child(a)
		root.add_child(b)
		var material: ShaderMaterial = a.get_node("MeshInstance3D").material_override
		check(material != b.get_node("MeshInstance3D").material_override, "Backdrop material isolated: " + scene.resource_path)
		check(a.get_node("WorldEnvironment").environment != b.get_node("WorldEnvironment").environment, "Environment isolated")
		var old: Variant = b.get_node("MeshInstance3D").material_override.get_shader_parameter("space_color")
		material.set_shader_parameter("space_color", Color.RED)
		check(b.get_node("MeshInstance3D").material_override.get_shader_parameter("space_color") == old, "Editing one instance cannot recolor another")
		check(not a.get_node("Sun").shadow_enabled and not a.get_node("RimLight").shadow_enabled, "Decorative lighting casts no shadows")
		var profile = Catalog.for_scene(scene.resource_path)
		var look = profile.lighting if profile != null else Catalog.modifier_lighting(scene.resource_path)
		if look != null:
			var rig := Rig.new(a.get_node("WorldEnvironment"), a.get_node("Sun"), a.get_node("RimLight"))
			rig.apply(look)
			var key_ok: bool = rig.key.light_energy >= 3.0
			if scene.resource_path == Planet.resource_path:
				key_ok = rig.key.light_energy >= 2.3 and rig.key.light_energy <= 2.5
			check(key_ok and rig.fill.light_energy < rig.key.light_energy * 0.30
				and rig.world.environment.ambient_light_energy <= 0.12, "Cinematic contrast remains directional: " + scene.resource_path)
			if look.fill_sweep_yaw > 0.0:
				var rest := rig.capture_audition()
				var key_pose: Transform3D = rig.key.transform
				var other_pose: Transform3D = b.get_node("RimLight").transform
				rig.sample_fill_sweep(rest, look, PI * 0.5)
				check(not rig.fill.transform.is_equal_approx(rest.fill.transform) and rig.key.transform == key_pose,
					"Storm sweep moves the fill only")
				check(rig.fill.light_energy <= look.fill_energy * 1.25 and b.get_node("RimLight").transform == other_pose,
					"Storm energy is bounded and scene-local")
				rig.sample_fill_sweep(rest, look, 0.0, 0.0)
				check(rig.fill.transform == rest.fill.transform and rig.fill.light_energy == rest.fill.light_energy,
					"Minimal motion restores exact authored fill")
			rig.restore_baseline()
		if a.has_node("Asteroids"):
			var rocks = a.get_node("Asteroids")
			check(rocks.get_child_count() == 8 and rocks.asteroid_count == 6, "Eight editable rocks, six initially visible")
			var first: Node3D = rocks.get_child(0)
			var original: Transform3D = first.transform
			rocks.set_process(false)
			rocks._process(2)
			check(not first.transform.is_equal_approx(original), "Rocks drift and rotate")
			rocks._process(100000)
			check(absf(first.position.x) <= rocks.wrap_width / 2 and absf(first.position.y) <= rocks.wrap_height / 2, "Rock movement wraps instead of spawning")
			rocks.asteroid_count = 0
			check(not first.visible, "Inspector count can hide rocks")
			rocks.asteroid_count = 8
			check(rocks.get_child(7).visible, "Inspector count can reveal authored rocks")
			check(not first is CollisionObject3D and first.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "Decoration only; no shadow/collision")
			var camera: Camera3D = a.get_node("Camera3D")
			check(camera.to_local(first.global_position).z < camera.to_local(a.get_node("PlayerShip").global_position).z - 5, "Rocks are behind combat geometry")
		if scene == Planet:
			check(a.has_node("BackgroundObjects/Planet") and a.get_node("BackgroundObjects/Planet").mesh is SphereMesh, "Orbit landmark is actual stationary spherical geometry")
		a.queue_free(); b.queue_free()
		await process_frame

func check_matrix(paths: Array, sizes: Array) -> void:
	var ui_snapshot: Dictionary = {}
	for dimensions in sizes:
		var started := Time.get_ticks_msec()
		root.size = dimensions
		for selection in range(9):
			var board = Board.instantiate()
			board.setup_settings = {"player_ship":0,"enemy_ship":0,"modifier":selection if selection < 8 else 0}
			board.get_node("CardHand").rng.seed = 777
			# One deterministic Deep Space fixture; retain ordinary random selection at other sizes.
			if selection == 0 and dimensions == Vector2i(1280,720):
				board.normal_battlefield = paths[0]
			if selection == 8:
				board.setup_settings.modifier = 0
				board.normal_battlefield = Planet
			root.add_child(board)
			await settle()
			if board.battle_effects.busy: await board.battle_effects.finished
			var field: Node3D = board.get_node("BattleView/Viewport/Battlefield")
			check(field.scene_file_path in ([paths[0].resource_path, Planet.resource_path] if selection == 0 else [Planet.resource_path if selection == 8 else paths[selection].resource_path]), "Normal battles randomize deep space/planet; modifier and explicit arenas remain correct")
			check(board.modifier.kind == (0 if selection == 8 else selection), "Visual variant never introduces a modifier")
			if field.scene_file_path == Planet.resource_path:
				var body: MeshInstance3D = field.get_node("BackgroundObjects/Planet")
				var source: Vector3 = body.material_override.get_shader_parameter("sun_direction")
				var key: DirectionalLight3D = field.get_node("Sun")
				check(source.is_equal_approx(key.global_basis.z)
					and source.dot((board._authored_pose.origin - body.global_position).normalized()) < -0.38,
					"Authored standalone orbit has an actual sun-aligned crescent")
			var initial_sky: ShaderMaterial = board.backdrop.material_override
			var initial_panorama: Variant = initial_sky.get_shader_parameter("panorama")
			var original_gain: Variant = initial_sky.get_shader_parameter("system_cloud_gain")
			check(original_gain == null or original_gain == 0.0, "Unseeded arena stays unchanged")
			# Exercise the common binding in all nine production arena scenes.
			# Actual map entry and resume are separately covered by the handoff tests.
			var cloud_setup := Setup.new()
			cloud_setup.environment = {"starfront_cloud": selection}
			board.battle_setup = cloud_setup
			board._apply_system_cloud()
			check(initial_sky.get_shader_parameter("system_cloud_texture") == Art.painted_bank_texture(selection)
				and is_equal_approx(initial_sky.get_shader_parameter("system_cloud_gain"), 0.16)
				and initial_sky.get_shader_parameter("panorama") == initial_panorama,
				"Seeded ink uses the same shared shader without replacing authored panorama")
			if field.scene_file_path == paths[0].resource_path:
				cloud_setup.environment.run_seed = "1337"
				cloud_setup.environment.system_number = 1
				board._apply_system_cloud()
				var first: Vector4 = initial_sky.get_shader_parameter("system_cloud_layout")
				var gain: float = initial_sky.get_shader_parameter("system_cloud_gain")
				check(gain >= 0.28 and gain <= 0.39 and first != Vector4(0,0,0,1), "Actual seeded deep space has stronger distinct system art")
				board._apply_system_cloud()
				check(initial_sky.get_shader_parameter("system_cloud_layout") == first, "Same system preserves exact sky composition")
				cloud_setup.environment.run_seed = "1338"
				board._apply_system_cloud()
				check(initial_sky.get_shader_parameter("system_cloud_layout") != first, "Different system seed changes sky composition")
			board.battle_setup = null
			# Render each seeded variation in this fixture; the next scene's default
			# zero-gain check also proves that the previous board did not leak art.

			if selection in [2, 6, 7]:
				var storm_geometry: Node = field.get_node("EnvironmentGeometry")
				var clouds: Array[ShaderMaterial] = storm_geometry._cloud_materials
				check(clouds.size() >= 2 and clouds.size() <= 3, "Storm has bounded depth cloud layers")
				for fog in clouds:
					check(fog.get_shader_parameter("cloud_plate") != null and fog.get_shader_parameter("veil_plate") != null
						and fog.get_shader_parameter("fog_plate") != null, "All storm arenas bind painted cloud domains")
				storm_geometry._sync_cloud_motion(0)
				check(clouds.all(func(fog): return fog.get_shader_parameter("motion_enabled") == 0.0), "Storm sheets honor Reduced Motion")
				storm_geometry._sync_cloud_motion(1)
			var storm = Catalog.modifier_lighting(field.scene_file_path)
			if storm != null:
				check(board._lighting_profile == storm and board.lighting_rig != null, "Production uses authored storm profile")
				if storm.fill_sweep_yaw > 0.0:
					board._motion_allowed = true
					board._update_environment_fill(2.0)
					check(board._fill_sweep_active, "Production advances the slow storm fill")
					board._motion_allowed = false
					board._update_environment_fill(0.0)
					check(not board._fill_sweep_active and board.lighting_rig.fill.transform == board._lighting_reference.fill.transform,
						"Production respects minimal motion")
				else:
					check(not board._fill_sweep_active, "Static stellar profile does not sweep")
			# Exercise the exact Starfront contact lighting binding on each live
			# arena with both extreme seeded hues, then restore for normal capture.
			var rig = board.lighting_rig
			check(rig != null and board._lighting_profile != null, "All production arenas have a calibrated key/fill rig")
			if rig != null and board._lighting_profile != null:
				var profile = board._lighting_profile
				var light_count := field.find_children("*", "Light3D", true, false).size()
				var authored: Dictionary = board._lighting_reference.duplicate(true)
				for tint in ["ff6337", "4d85ff"]:
					rig.apply_audition(authored, 0)
					var look := {"star_tint": tint, "orbit": false}
					preload("res://scripts/presentation/environments/contact_look.gd").apply(board, look)
					# The orbital key now follows the visible planet's phase, so
					# its old high-energy grazing key would flatten front-lit hulls.
					# Require a bounded, still-directional exposure specific to orbit.
					var key_ok: bool = rig.key.light_energy >= 3.0
					if field.scene_file_path == Planet.resource_path:
						key_ok = rig.key.light_energy >= 2.3 and rig.key.light_energy <= 2.5 \
							and profile.local_fill_energy >= 0.5 and profile.local_fill_energy <= 0.6
					check(key_ok and rig.fill.light_energy >= 0.419
						and rig.fill.light_energy < rig.key.light_energy * 0.30
						and rig.world.environment.ambient_light_energy <= 0.12,
						"Starfront contacts retain directional contrast and readable fill: " + field.scene_file_path)
					check(rig.key.light_color.is_equal_approx(profile.key_color.lerp(Color.html(tint), 0.30))
						and rig.fill.light_color.is_equal_approx(profile.fill_color),
						"Seeded color complements rather than replaces the authored palette")
					check(not rig.key.shadow_enabled and not rig.fill.shadow_enabled
						and field.find_children("*", "Light3D", true, false).size() == light_count,
						"No added lighting cost or shadowmaps")
				board._lighting_reference = authored
				rig.apply_audition(authored, 0)
				if selection == 3:
					check(rig.key.basis.z.dot(rig.fill.basis.z) < -0.75
						and profile.local_fill_energy >= 0.14 and profile.local_fill_energy <= 0.25,
						"Solar Flare has an opposing fill instead of two near-aligned suns")
			check(board.player_hull == board.player_ship_data.hull_capacity and board.enemy_hull == board.enemy_ship_data.hull_capacity, "Lighting does not change ship stats")
			for slot in board.card_slots:
				var card: Control = board.get_node(slot)
				var key: String = str(dimensions) + str(slot)
				if selection == 0: ui_snapshot[key] = card.get_rect()
				check(card.get_rect() == ui_snapshot[key], "Environment does not move/resize combat cards")
			if DisplayServer.get_name() != "headless":
				# Let the initial modifier announcement finish before checking the battlefield capture.
				await create_timer(1.3).timeout
				await RenderingServer.frame_post_draw
				DirAccess.make_dir_recursive_absolute("res://.godot/testlogs")
				root.get_texture().get_image().save_png("res://.godot/testlogs/environment-%d-%d.png" % [selection,dimensions.x])
			board.queue_free()
			await process_frame
		print("REGRESSION_METRIC " + JSON.stringify({"phase": "environment-%d" % dimensions.x, "seconds": (Time.get_ticks_msec() - started) / 1000.0}))

func check_modifier_override(paths: Array) -> void:
	# A normal override must not change an active modifier's presentation selection.
	var board = Board.instantiate()
	board.setup_settings = {"modifier":2}
	board.normal_battlefield = Planet
	root.add_child(board)
	await settle()
	check(board.get_node("BattleView/Viewport/Battlefield").scene_file_path == paths[2].resource_path, "Normal override ignored for modifiers")
	board.queue_free()
	await process_frame
