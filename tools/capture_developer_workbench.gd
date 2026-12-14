extends SceneTree
# Native visual/performance probe for the standard Endeavour benchmark.
const Build = preload("res://scripts/build_profile.gd")
const Lab = preload("res://scripts/ui/combat_presentation_lab.gd")
const Stage02 = preload("res://resources/presentation/lighting/deep_space.tres")
const Measurements := preload("res://tools/presentation_measurements.gd")
const Preferences := preload("res://scripts/ui/menu_preferences.gd")
var output: String
var failed := false
var profile: Measurements


func _initialize() -> void:
	run.call_deferred()


func capture(name: String) -> void:
	await capture_view(root, name)


func capture_view(viewport: Viewport, name: String) -> void:
	await RenderingServer.frame_post_draw
	var image := viewport.get_texture().get_image()
	if image == null or image.save_webp(output + "-" + name + ".webp", true, 0.88) != OK:
		push_error("Failed to capture %s" % name)
		failed = true
	else:
		print("Captured ", output + "-" + name + ".webp")


func run() -> void:
	var arguments := OS.get_cmdline_user_args()
	output = arguments[0] if not arguments.is_empty() else "user://developer-benchmark"
	OS.set_environment("ARCOSPACE_BATTLE_CINEMATICS", "0")
	OS.set_environment("ARCOSPACE_BATTLE_HUD_BOOT", "0")
	Build.unlock(Build.DEVELOPER_PIN)
	root.size = Vector2i(1280, 720)
	for argument in arguments:
		if argument.begins_with("--audition-glb="):
			await audition_glb(argument.trim_prefix("--audition-glb="), "--turn-sideways" in arguments)
			return
	if "--spacecraft" in arguments:
		await run_spacecraft(arguments)
		return
	if "--camera-shots" in arguments:
		await run_camera_shots("--short" in arguments)
		return
	if "--environments" in arguments:
		await run_environments("--preview" in arguments)
		return
	if "--fidelity" in arguments:
		await run_fidelity("--preview" in arguments)
		return
	if "--lighting" in arguments:
		await run_lighting(arguments)
		return
	var lab := Lab.new()
	root.add_child(lab)
	lab._settings.show()
	for frame in 7: await process_frame
	await capture("playground")
	lab.open_console()
	var board = lab.console.board
	var deadline := Time.get_ticks_msec() + 90000
	while not board.card_input_ready() and Time.get_ticks_msec() < deadline: await process_frame
	if not board.card_input_ready():
		push_error("Benchmark battle failed to settle")
		quit(1)
		return
	var frames: Array[float] = []
	var viewport_rid: RID = board.get_node("BattleView/Viewport").get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport_rid, true)
	lab.console.chrome.hide()
	await capture("benchmark")
	var start := Time.get_ticks_usec()
	for frame in 24:
		await process_frame
		var now := Time.get_ticks_usec()
		frames.append((now - start) / 1000.0)
		start = now
	frames.sort()
	print("Workstation metrics %s median %.2f ms p95 %.2f ms viewport CPU %.2f ms draws %d" % [
		RenderingServer.get_current_rendering_method(), frames[12], frames[22],
		RenderingServer.viewport_get_measured_render_time_cpu(viewport_rid),
		RenderingServer.viewport_get_render_info(viewport_rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,
			RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)])
	lab.console.chrome.show()
	await capture("console")
	lab.console.chrome.hide()
	board.battle_effects.preview_vfx = true
	board.battle_effects.preview_weapon("player", 1.1, false, false)
	await create_timer(0.30).timeout
	await capture("beam")
	lab.free()
	await process_frame
	quit(int(failed))


# Run both passes in the same process, with identical ship and camera transforms.
func run_lighting(arguments: PackedStringArray) -> void:
	var lab := Lab.new()
	root.add_child(lab)
	var stage := lab.stage
	var original = null
	var cinematic = Stage02
	for side in 2: stage.select_surfaces(side, false)
	stage.select_backdrop(null)
	stage.ship_for("player").set_process(false)
	stage.ship_for("enemy").set_process(false)
	stage.select_lighting(original)
	await lighting_frame("before-stage")
	stage.select_lighting(cinematic)
	await lighting_frame("after-stage")
	for side: String in ["player", "enemy"]:
		stage.ship_for(side).set_shield_strength(0)
	var detail := stage.ship_for("player").position
	stage.camera.position = detail + Vector3(-1.6, 2.0, 5.2)
	stage.camera.look_at(detail)
	stage.select_lighting(original)
	await lighting_frame("before-close")
	stage.select_lighting(cinematic)
	await lighting_frame("after-close")
	if "--candidates" in arguments:
		var profile = cinematic.duplicate()
		for texture: Texture2D in Lab.HDRIS.slice(1):
			profile.panorama = texture
			stage.select_lighting(profile)
			await lighting_frame(texture.resource_path.get_file().get_basename())
		profile.panorama = cinematic.panorama
		profile.key_shadows = true
		stage.select_lighting(profile)
		await lighting_frame("key-shadows")
		stage.select_lighting(cinematic)
	stage.view_from(0)
	lab._settings.current_tab = 1
	lab._settings.show()
	await lighting_frame("lighting-controls")
	stage.select_lighting(original)
	lab.open_console()
	var board = lab.console.board
	var deadline := Time.get_ticks_msec() + 90000
	while not board.card_input_ready() and Time.get_ticks_msec() < deadline: await process_frame
	if not board.card_input_ready() or board.lighting_rig == null:
		push_error("Deep-space benchmark did not initialize")
		quit(1)
		return
	lab.console.chrome.hide()
	board.set_revised_materials(false)
	board.backdrop_binding.apply(null)
	var viewport := board.get_node("BattleView/Viewport") as SubViewport
	RenderingServer.viewport_set_measure_render_time(viewport.get_viewport_rid(), true)
	for ship in [board.cinematic_director.player, board.cinematic_director.enemy]: ship.set_process(false)
	for pass_name in ["before", "after"]:
		board.set_lighting_profile(original if pass_name == "before" else cinematic)
		await lighting_frame(pass_name + "-combat")
		await time_lighting(pass_name, viewport)
		board.battle_effects.preview_vfx = true
		var shot: Tween = board.battle_effects._play_direct_damage("player", 1.1, false, false)
		shot.pause()
		shot.custom_step(0.35)
		await capture(pass_name + "-beam")
		board.battle_effects.cancel_preview()
	board.set_lighting_profile(original)
	await process_frame
	lab.free()
	await process_frame
	quit(int(failed))


func run_fidelity(preview: bool) -> void:
	var lab := Lab.new()
	root.add_child(lab)
	var stage := lab.stage
	var passes := ["01-original", "02-lighting", "03-materials", "04-recalibrated", "05-combined"]
	var configurations := [0, 1, 2, 3, 4] if not preview else [1, 4]
	for side in ["player", "enemy"]:
		var ship := stage.ship_for(side)
		ship.set_process(false)
		ship.set_shield_strength(0)
	stage.view_from(1)
	for index in configurations:
		for side in 2: stage.select_surfaces(side, index >= 2)
		stage.select_lighting(null if index == 0 else (Stage02 if index < 3 else stage.default_lighting))
		stage.select_backdrop(stage.default_backdrop if index == 4 else null)
		await lighting_frame(passes[index] + "-endeavour")
	for shot in [[2, "rustjack"], [4, "rear-quarter"], [5, "low-angle"], [6, "telephoto"], [7, "confrontation"]]:
		if preview and shot[0] != 2: continue
		stage.view_from(shot[0])
		await lighting_frame(shot[1])
	if not preview:
		stage.view_from(1)
		lab._settings.current_tab = 2
		lab._settings.show()
		await lighting_frame("surfaces-tab")
	lab.open_console()
	var board = lab.console.board
	var deadline := Time.get_ticks_msec() + 90000
	while not board.card_input_ready() and Time.get_ticks_msec() < deadline: await process_frame
	if not board.card_input_ready() or board.backdrop_binding == null:
		push_error("Fidelity benchmark failed to initialize")
		quit(1)
		return
	lab.console.chrome.hide()
	var viewport := board.get_node("BattleView/Viewport") as SubViewport
	RenderingServer.viewport_set_measure_render_time(viewport.get_viewport_rid(), true)
	for ship in [board.cinematic_director.player, board.cinematic_director.enemy]: ship.set_process(false)
	for index in configurations:
		board.set_revised_materials(index >= 2)
		board.set_lighting_profile(null if index == 0 else (Stage02 if index < 3 else stage.default_lighting))
		board.backdrop_binding.apply(stage.default_backdrop if index == 4 else null)
		await lighting_frame(passes[index] + "-battle")
		if not preview and index in [1, 2, 4]: await time_lighting(passes[index], viewport)
	if not preview:
		board.battle_effects.preview_vfx = true
		var shot: Tween = board.battle_effects._play_direct_damage("player", 1.1, false, false)
		shot.pause()
		shot.custom_step(0.35)
		await capture("05-beam")
		board.battle_effects.cancel_preview()
		var candidate = stage.default_lighting.duplicate()
		candidate.key_shadows = true
		board.set_lighting_profile(candidate)
		await lighting_frame("shadow-audition")
		await time_lighting("shadow-audition", viewport)
		if stage.LightingRig.supports_hdr_post():
			candidate.key_shadows = false
			candidate.glow = true
			board.set_lighting_profile(candidate)
			await lighting_frame("glow-audition")
			await time_lighting("glow-audition", viewport)
	await process_frame
	lab.free()
	await process_frame
	quit(int(failed))


func run_environments(preview: bool) -> void:
	var lab := Lab.new()
	root.add_child(lab)
	if not preview:
		lab._settings.current_tab = 3
		lab._settings.show()
		await lighting_frame("environment-controls")
	lab.open_console()
	var console = lab.console
	var stage := lab.stage
	var entries := ["reach", "orbit", "veil", "belt"]
	for index in entries.size():
		var scene: PackedScene = load(stage.EnvironmentCatalog.SCENES[index])
		if index > 0:
			var specification: Dictionary = console.configuration.duplicate()
			specification.modifier = [0, 0, 4, 1][index]
			console.start_scenario(specification, {}, scene)
		var board = console.board
		var deadline := Time.get_ticks_msec() + 90000
		while not board.card_input_ready() and Time.get_ticks_msec() < deadline: await process_frame
		if not board.card_input_ready() or board.environment_look == null:
			push_error("Environment benchmark failed to mount %s" % entries[index])
			quit(1)
			return
		console.chrome.hide()
		for ship in [board.cinematic_director.player, board.cinematic_director.enemy]: ship.set_process(false)
		var view: SubViewport = board.get_node("BattleView/Viewport")
		RenderingServer.viewport_set_measure_render_time(view.get_viewport_rid(), true)
		var profile = board.environment_look.profile
		var label: String = entries[index]
		board.set_environment_profile(null)
		if index == 0: board.set_lighting_profile(profile.lighting)
		await lighting_frame(label + "-original")
		if index == 0:
			board.backdrop_binding.apply(stage.default_backdrop)
			await lighting_frame("reach-high-detail")
			if not preview: await time_lighting("reach-high-detail", view)
		board.set_environment_profile(profile)
		await lighting_frame(label + "-playable")
		if not preview:
			if index == 0:
				await time_lighting("reach-playable", view)
				board.environment_look.apply(profile, true)
				await lighting_frame("reach-compact-texture")
				await time_lighting("reach-compact", view)
				board.environment_look.apply(profile, false)
			board.environment_look.set_treatment(1.0)
			await lighting_frame(label + "-cinematic")
			if index == 0:
				for ship in [board.cinematic_director.player, board.cinematic_director.enemy]: ship.set_shield_strength(0)
				var camera: Camera3D = board.battle_camera
				var ship: Node3D = board.cinematic_director.player
				var focus: Vector3 = ship.to_global(ship.measure_hull().get_center())
				camera.global_position = focus + ship.global_basis.orthonormalized() * Vector3(-3.2, 1.8, 4.0)
				camera.look_at(focus)
				camera.fov = 34.0
				await capture_view(view, "reach-close")
			elif index == 1:
				for ship in [board.cinematic_director.player, board.cinematic_director.enemy]: ship.set_shield_strength(0)
				var camera: Camera3D = board.battle_camera
				camera.position += Vector3(-4, 1, 4)
				camera.look_at(Vector3(0, -0.5, 0))
				camera.fov = 32.0
				await capture_view(view, "orbit-wide")
			elif index == 2:
				for ship in [board.cinematic_director.player, board.cinematic_director.enemy]: ship.set_shield_strength(0)
				var camera: Camera3D = board.battle_camera
				camera.global_position += camera.global_basis.z * 10.0
				camera.fov *= 0.65
				await capture_view(view, "veil-telephoto")
			elif index == 3:
				board.environment_look.set_treatment(0.0)
				board.battle_effects.preview_vfx = true
				var shot: Tween = board.battle_effects._play_direct_damage("player", 1.1, false, false)
				shot.pause()
				shot.custom_step(0.35)
				await capture("belt-beam")
				board.battle_effects.cancel_preview()
	lab.free()
	await process_frame
	quit(int(failed))


func audition_glb(path: String, turn_sideways: bool) -> void:
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	if document.append_from_file(path, state) != OK:
		push_error("Cannot load audition model " + path)
		quit(1)
		return
	var subject := document.generate_scene(state) as Node3D
	if subject == null:
		push_error("Cannot instance audition model " + path)
		quit(1)
		return
	var lab := Lab.new()
	root.add_child(lab)
	var stage := lab.stage
	lab._settings.hide()
	var frame := Node3D.new()
	stage.add_child(frame)
	frame.add_child(subject)
	if turn_sideways: subject.rotation.y = PI / 2.0
	var bounds := AABB()
	var triangles := 0
	for part: MeshInstance3D in subject.find_children("*", "MeshInstance3D", true, false):
		if part.mesh == null: continue
		var part_bounds := part.global_transform * part.get_aabb()
		if triangles == 0: bounds = part_bounds
		else: bounds = bounds.merge(part_bounds)
		triangles += int(part.mesh.get_faces().size() / 3.0)
	if triangles == 0:
		push_error("Audition model has no mesh")
		lab.free()
		quit(1)
		return
	print("Audition source ", path.get_file(), " triangles ", triangles, " original bounds ", bounds)
	subject.position = -bounds.get_center()
	frame.scale = Vector3.ONE * (2.78 / bounds.size.x)
	for scene_index in [0, 1]:
		stage.select_environment(scene_index)
		stage.ship_for("player").hide()
		stage.ship_for("enemy").hide()
		var lens: Camera3D = stage.camera
		lens.position = Vector3(-3.1, 2.0, 4.7)
		lens.look_at(Vector3.ZERO)
		lens.fov = 28.0
		for frame_index in 12: await process_frame
		await capture_view(lab._stage_viewport, ["tarantula", "aureline"][scene_index])
	lab.free()
	await process_frame
	quit(int(failed))


func run_spacecraft(arguments: PackedStringArray) -> void:
	var lab := Lab.new()
	if "--wide" in arguments: root.size = Vector2i(1680, 720)
	root.add_child(lab)
	lab.open_console()
	var console = lab.console
	var scene_index := 1 if "--orbit" in arguments else 0
	var specification: Dictionary = console.configuration.duplicate()
	var enemy_name := "reclaimer" if "--reclaimer" in arguments else "rustjack"
	for argument in arguments:
		if argument.begins_with("--enemy="): enemy_name = argument.get_slice("=", 1)
		if argument.begins_with("--player="): specification.player = int(argument.get_slice("=", 1))
		if argument.begins_with("--environment="):
			scene_index = clampi(int(argument.get_slice("=", 1)), 0, lab.stage.EnvironmentCatalog.SCENES.size() - 1)
		if argument.begins_with("--size="):
			var dimensions := argument.get_slice("=", 1).split("x")
			if dimensions.size() == 2: root.size = Vector2i(int(dimensions[0]), int(dimensions[1]))
	var enemy_path := "res://ships/enemy/%s.tres" % enemy_name
	specification.enemy = console.Ships.ENEMIES.find(load(enemy_path))
	if specification.enemy == -1:
		push_error("Unsupported spacecraft benchmark enemy: " + enemy_name)
		quit(1)
		return
	var arena: PackedScene = load(lab.stage.EnvironmentCatalog.SCENES[scene_index])
	if "--profile" in arguments:
		if "--normal-pacing" not in arguments:
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
			Engine.max_fps = 0
		profile = Measurements.new(self, output + "-profile.jsonl", {"fixture": "spacecraft",
			"seed": specification.seed, "arena": arena.resource_path, "ship": specification.player,
			"enemy": enemy_name, "compact": "--compact" in arguments})
		if profile.file == null:
			quit(1)
			return
		profile.mark("workbench-open")
	var setup_started := Time.get_ticks_usec()
	console.start_scenario(specification, {}, arena)
	if profile != null: profile.mark("battle-built", (Time.get_ticks_usec() - setup_started) / 1000.0)
	print("Synchronous battle creation %.2f ms" % ((Time.get_ticks_usec() - setup_started) / 1000.0))
	var board = console.board
	var deadline := Time.get_ticks_msec() + 90000
	while not board.card_input_ready() and Time.get_ticks_msec() < deadline: await process_frame
	if not board.card_input_ready():
		push_error("Spacecraft benchmark did not settle")
		quit(1)
		return
	console.chrome.hide()
	if "--normal-pacing" not in arguments:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
	if profile != null: profile.mark("battle-playable", (Time.get_ticks_usec() - setup_started) / 1000.0)
	var models := [board.cinematic_director.player, board.cinematic_director.enemy]
	if "--compact" in arguments:
		var design = board.interface_design.duplicate()
		design.compact = true
		board.audition_interface(design, false, false)
	for model in models:
		model.set_process(false)
		model.position = model.rest_position
		if is_instance_valid(model.shield_identity): model.shield_identity.cancel_transient()
		var count := 0
		var surfaces := 0
		for part in model.hull_meshes() + model._mechanical_details:
			if part.mesh == null or not part.visible: continue
			count += int(part.mesh.get_faces().size() / 3.0)
			surfaces += part.mesh.get_surface_count()
		print("Model ", model.name, " ", model.measure_hull(), " world ", model.global_transform * model.measure_hull(),
			" triangles ", count, " surfaces ", surfaces)
	var view: SubViewport = board.battle_camera.get_viewport()
	RenderingServer.viewport_set_measure_render_time(view.get_viewport_rid(), true)
	var lifecycle_only := profile != null and "--lifecycle-only" in arguments
	var reference_path := ""
	for argument in arguments:
		if argument.begins_with("--sky-reference="):
			reference_path = argument.trim_prefix("--sky-reference=")
	if not reference_path.is_empty():
		await compare_sky(board, view, reference_path)
	elif not lifecycle_only:
		await capture_spacecraft_views(board, lab, models, view, arguments)
	if profile != null and ("--rebuild" in arguments or lifecycle_only):
		for cycle in 6:
			var start := Time.get_ticks_usec()
			console.start_scenario(specification, {}, arena)
			var built_ms := (Time.get_ticks_usec() - start) / 1000.0
			board = console.board
			view = board.battle_camera.get_viewport()
			var ready_by := Time.get_ticks_msec() + 15000
			while not board.card_input_ready() and Time.get_ticks_msec() < ready_by: await process_frame
			if not board.card_input_ready():
				push_error("Rebuilt battle did not become playable")
				failed = true
				break
			var ready_ms := (Time.get_ticks_usec() - start) / 1000.0
			for frame in 24: await process_frame
			profile.mark("rebuild-%d" % (cycle + 1), ready_ms, {"built_ms": built_ms, "actor": board.current_actor})
	# Retire the rendered battle before the console restores the laboratory viewport.
	board.checkpoint_exit = true
	board.battle_effects.cancel_preview()
	board.cinematic_director.cancel()
	board.process_mode = Node.PROCESS_MODE_DISABLED
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	console.viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	lab._stage_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	# This standalone process has no live menu to resume.
	root.get_node("Music").play_track("", true)
	for frame in 3: await process_frame
	lab.queue_free()
	for frame in 3: await process_frame
	if profile != null:
		for frame in 30: await process_frame
		profile.mark("workbench-retired")
	print("Spacecraft capture: %d failures" % int(failed))
	quit(int(failed))


func compare_sky(board: Control, view: SubViewport, reference_path: String) -> void:
	var source := FileAccess.get_file_as_string(reference_path)
	var binding = board.backdrop_binding
	if source.is_empty() or binding == null or binding._override == null:
		push_error("Sky comparison needs a reference shader file and an active arena backdrop")
		failed = true
		return
	var surface: MeshInstance3D = binding._surface
	var production: ShaderMaterial = binding._override
	var reference := ShaderMaterial.new()
	reference.shader = Shader.new()
	reference.shader.code = source
	for parameter in reference.shader.get_shader_uniform_list():
		var value: Variant = production.get_shader_parameter(parameter.name)
		if value != null: reference.set_shader_parameter(parameter.name, value)
	var label := ["classic", "telephoto", "close-pursuit"]
	var shots := [0, 2, 5]
	for index in shots.size():
		if not board.set_preview_camera(shots[index]):
			push_error("Sky comparison camera failed")
			failed = true
			break
		for sample in 4:
			var baseline := sample == 0 or sample == 3
			var name := "%s-%s" % [label[index], "baseline" if baseline else "revised"]
			surface.material_override = reference if baseline else production
			await time_lighting("%s-%d" % [name, sample + 1], view)
			if sample < 2: await capture(name)
	surface.material_override = production


func capture_spacecraft_views(board: Control, lab: Lab, models: Array, view: SubViewport, arguments: PackedStringArray) -> void:
	for shot in board.gameplay_shots().size():
		if not board.set_preview_camera(shot):
			push_error("Spacecraft benchmark camera failed")
			failed = true
			return
		await lighting_frame("camera-%d" % (shot + 1))
		var lens: Camera3D = board.battle_camera
		var first: Node3D = models[0]
		print("Shot ", shot + 1, " lens ", lens.fov, " foreground distance ",
			lens.global_position.distance_to(first.global_position))
		if profile != null or shot in [0, 2, 3, 4, 5]: await time_lighting("camera-%d" % (shot + 1), view)
	if "--console-compare" in arguments:
		await measure_console_cost(board, models, view)
	if profile != null:
		await profile_interface(board, view)
	var beauty: Resource = lab.stage.CameraShots.cinematic[1]
	var player = models[0]
	var enemy = models[1]
	var pose: Transform3D = lab.stage.CameraFraming.solve(beauty, board._classic_pose, board.battle_camera,
		player.global_transform, player.measure_hull(), enemy.global_transform, enemy.measure_hull())
	board.cinematic_director._set_camera(pose, beauty.fov)
	for frame in 7: await process_frame
	await capture_view(view, "mechanical")
	if "--fixed-details" in arguments:
		for i in models.size():
			var ship: Node3D = models[i]
			var lens: Camera3D = board.battle_camera
			var offset := ship.global_basis.orthonormalized() * Vector3(-2.8, 1.65, 3.96)
			lens.global_position = ship.global_position + offset
			lens.look_at(ship.global_position)
			lens.fov = 33.0
			for frame in 7: await process_frame
			await capture_view(view, "fixed-detail-" + str(i + 1))
	if "--console-states" in arguments: await capture_console_states(board, models)
	if "--actions" in arguments: await capture_spacecraft_actions(board, models)


func profile_interface(board: Control, view: SubViewport) -> void:
	var original: Resource = board.interface_design.duplicate()
	board.set_preview_camera(4)
	for compact in [original.compact, not original.compact]:
		var design: Resource = original.duplicate()
		design.compact = compact
		var name := "compact" if compact else "full"
		for setting in ["idle", "drift", "glow", "idle-repeat"]:
			board.audition_interface(design, setting == "drift", true)
			board.audition_highlight_glow(setting == "glow")
			await profile.frames(name + "-" + setting, view, Measurements.STEADY_FRAMES, Measurements.WARM_FRAMES, board.battle_effects)
	board.audition_interface(original, true, true)
	board.audition_highlight_glow(false)
	profile.cpu_case("display-snapshot", board._display_snapshot)
	profile.cpu_case("unchanged-display-refresh", board.refresh_display, 30)
	profile.cpu_case("active-drift-step", board._update_cinematic_drift.bind(1.0 / 60.0))
	profile.cpu_case("battle-vfx-preference", Preferences.battle_vfx)
	board.audition_interface(original, false, false)


func measure_console_cost(board: Node, models: Array, view: SubViewport) -> void:
	var backdrop: ShaderMaterial = board.backdrop_binding._override
	var detail: Vector3 = backdrop.get_shader_parameter("angular_detail")
	board.set_preview_camera(2)
	for model in models: model.configure_shield_identity(false, false, 8.0, 0.0)
	# Change only shader inputs and resting shell visibility at the same pose.
	for pass_index in 2:
		for mode in ["base", "detail", "detail-fields"]:
			backdrop.set_shader_parameter("angular_detail", Vector3.ZERO if mode == "base" else detail)
			for model in models: model.configure_idle_shield_field(mode == "detail-fields")
			for frame in 7: await process_frame
			await time_lighting("%s-%d" % [mode, pass_index + 1], view)
	backdrop.set_shader_parameter("angular_detail", detail)
	board._configure_shield_identity()


func capture_console_states(board: Node, models: Array) -> void:
	board.set_preview_camera(4)
	var snapshot: Dictionary = board._display_snapshot()
	snapshot.emp.charge = int(snapshot.emp.charge_target * 0.88)
	board.hud.refresh_emp(snapshot)
	await lighting_frame("emp-critical")
	board.hud.player_panel.handle.pressed.emit()
	await lighting_frame("drawer-open")
	board.hud.player_panel.handle.pressed.emit()
	board._set_discard_mode(true)
	await lighting_frame("discard")
	board._set_discard_mode(false)
	board.hud.cards[2].set_playable(false, 0)
	board.hud.cards[4].set_playable(false, 0)
	await lighting_frame("affordability")
	board.refresh_display()
	var enemy = models[1]
	var contact: Vector3 = enemy.shield_contact_from(models[0].global_position, enemy.global_position)
	board.present_ship_event(enemy, -10, "Hull", Color("#ff8168"), contact)
	await capture("combat-feedback")
	board.ship_events.clear()
	var shield_strength: int = enemy.shield_strength
	enemy.set_shield_strength(0)
	snapshot.enemy.shields = 0
	board.hud.refresh_ships_and_cards(snapshot)
	await lighting_frame("shield-offline-console")
	enemy.set_shield_strength(shield_strength)
	board.refresh_display()


func capture_spacecraft_actions(board: Node, models: Array) -> void:
	const Catalog = preload("res://resources/presentation/combat_weapons.tres")
	board.set_preview_camera(4)
	var effects = board.battle_effects
	effects.preview_vfx = true
	var pulse: Tween = effects._play_direct_damage("player", 0.9, false, false, 1, {
		"style": Catalog.for_identity("32_antimatter_lance"), "intercept": true, "magnitude": 8
	})
	pulse.pause()
	pulse.custom_step(.55)
	await capture("weapon-discharge")
	await time_lighting("weapon-discharge", board.battle_camera.get_viewport())
	effects.cancel_preview()
	for model in models: model.set_process(true)
	var shield: Tween = models[1].create_tween()
	var origin: Vector3 = models[0].global_position
	var contact: Vector3 = models[1].shield_contact_from(origin, models[1].global_position)
	models[1].flash_shield(shield, contact, origin.direction_to(contact), 10)
	shield.pause()
	shield.custom_step(.09)
	await capture("shield-contact")
	await time_lighting("shield-contact", board.battle_camera.get_viewport())
	shield.kill()
	models[1].clear_shield_effects()
	var shield_strength: int = models[1].shield_strength
	models[1].set_shield_strength(0)
	await lighting_frame("shield-offline")
	models[1].set_shield_strength(shield_strength)
	var restore: Tween = models[1].create_tween()
	models[1].animate_shield(restore, .4, true)
	restore.pause()
	restore.custom_step(.17)
	await capture("shield-restored")
	restore.custom_step(1.0)
	models[0].set_propulsion(models[0].Propulsion.Mode.ACCELERATE, 1.0, 0.0, true)
	await lighting_frame("propulsion")
	var destruction: Tween = models[1].create_tween()
	models[1].animate_destruction(destruction, false)
	destruction.pause()
	destruction.custom_step(1.21)
	await capture("destruction")
	await time_lighting("destruction", board.battle_camera.get_viewport())
	destruction.custom_step(4.0)


func run_camera_shots(short: bool) -> void:
	var lab := Lab.new()
	root.add_child(lab)
	var stage := lab.stage
	var shots := stage.CameraShots
	var field_names := ["reach", "orbit", "veil", "belt"]
	lab.open_console()
	var console = lab.console
	for index in (1 if short else 4):
		if index > 0:
			var specification: Dictionary = console.configuration.duplicate()
			specification.modifier = [0, 0, 4, 1][index]
			console.start_scenario(specification, {}, load(stage.EnvironmentCatalog.SCENES[index]))
		var board = console.board
		var deadline := Time.get_ticks_msec() + 90000
		while not board.card_input_ready() and Time.get_ticks_msec() < deadline: await process_frame
		if not board.card_input_ready():
			push_error("Camera benchmark failed to settle")
			quit(1)
			return
		console.chrome.hide()
		var models := [board.cinematic_director.player, board.cinematic_director.enemy]
		for model in models:
			model.set_process(false)
			model.position = model.rest_position
		var lens: Camera3D = board.battle_camera
		var view: SubViewport = lens.get_viewport()
		if index == 0: RenderingServer.viewport_set_measure_render_time(view.get_viewport_rid(), true)
		for shot in shots.gameplay.size():
			if not board.set_preview_camera(shot):
				push_error("Camera shot could not be selected")
				quit(1)
				return
			var label: String = "%s-camera-%d" % [field_names[index], shot + 1]
			var low := Vector2(INF, INF)
			var high := Vector2(-INF, -INF)
			var centers := []
			for model in models:
				var hull: AABB = model.measure_hull()
				centers.append(lens.unproject_position(model.to_global(hull.get_center())) / Vector2(view.size))
				for corner in 8:
					var point := lens.unproject_position(model.to_global(hull.get_endpoint(corner)))
					low = low.min(point)
					high = high.max(point)
			print("Camera metrics %s | hull coverage %s | centers %s | fov %.1f" % [label, (high - low) / Vector2(view.size), centers, lens.fov])
			await lighting_frame(label)
			if not short and index == 0 and shot in [0, 3]: await time_lighting(label, view)
		if index == 0 and not short:
			board.battle_effects.preview_vfx = true
			var beam: Tween = board.battle_effects._play_direct_damage("player", 1.1, false, false)
			beam.pause()
			beam.custom_step(.35)
			await capture("rear-quarter-beam")
			board.battle_effects.cancel_preview()
			board.set_preview_camera(0)
			var player = models[0]
			var enemy = models[1]
			player.set_shield_strength(0)
			enemy.set_shield_strength(0)
			var beauty := shots.cinematic[1]
			var pose := stage.CameraFraming.solve(beauty, board._classic_pose, lens, player.global_transform,
				player.measure_hull(), enemy.global_transform, enemy.measure_hull())
			board.cinematic_director._set_camera(pose, beauty.fov)
			board.environment_look.set_treatment(1.0)
			for frame in 7: await process_frame
			await capture_view(view, "hull-spotlights")
	console._close()
	await process_frame
	lab._settings.hide()
	for model in [stage.ship_for("player"), stage.ship_for("enemy")]:
		model.set_process(false)
		model.set_shield_strength(0)
	for shot_index in ([0, 1, 4] if short else [0, 1, 2, 3, 4]):
		var shot = shots.cinematic[shot_index]
		stage.audition_camera(shot, shot_index == 4, false)
		for frame in 7: await process_frame
		await capture_view(lab._stage_viewport, "clean-" + str(shot_index))
	if not short:
		stage.profiles[1] = preload("res://ships/enemy/sentinel_dreadnought.tres")
		stage.rebuild()
		stage.select_environment(1)
		stage.ship_for("player").set_shield_strength(0)
		stage.ship_for("enemy").set_shield_strength(0)
		stage.audition_camera(shots.cinematic[0], true, false)
		for frame in 7: await process_frame
		await capture_view(lab._stage_viewport, "dreadnought-wide")
		stage.profiles[1] = preload("res://ships/enemy/rustjack.tres")
		stage.select_environment(0)
		var picker: OptionButton = lab._settings.get_node("Camera/ShotControls/ShotPicker")
		picker.select(shots.gameplay.size() + 1)
		picker.item_selected.emit(picker.selected)
		lab._settings.current_tab = 4
		lab._settings.show()
		await lighting_frame("camera-workbench")
	lab.free()
	await process_frame
	quit(int(failed))


func lighting_frame(name: String) -> void:
	for frame in 8: await process_frame
	await capture(name)


func time_lighting(pass_name: String, viewport: SubViewport) -> void:
	if profile != null:
		await profile.frames(pass_name, viewport)
		return
	var frames: Array[float] = []
	var cpu: Array[float] = []
	var gpu: Array[float] = []
	var rid := viewport.get_viewport_rid()
	var start := Time.get_ticks_usec()
	for frame in 32:
		await process_frame
		var now := Time.get_ticks_usec()
		frames.append((now - start) / 1000.0)
		start = now
		cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
	frames.sort()
	cpu.sort()
	gpu.sort()
	var draws := RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,
		RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	var primitives := RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,
		RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
	print("Lighting metrics %s %s %.2f ms median %.2f ms p95 %.2f ms CPU %.2f ms GPU %d draws %s × %.2f" % [
		RenderingServer.get_current_rendering_method(), pass_name, frames[16], frames[30],
		cpu[16], gpu[16], draws, str(viewport.size), viewport.scaling_3d_scale])
	print("Viewport workload %s %d primitives %.2f MiB allocated textures" % [pass_name, primitives,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0])
