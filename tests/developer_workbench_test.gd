extends SceneTree
const Preferences = preload("res://scripts/ui/menu_preferences.gd")

const Build = preload("res://scripts/build_profile.gd")
const Lab = preload("res://scripts/ui/combat_presentation_lab.gd")
const Console = preload("res://scripts/ui/developer_combat_console.gd")
const Checkpoint = preload("res://scripts/combat/progression_checkpoint.gd")
const Save = preload("res://scripts/persistence/expedition_save.gd")
const Rig = preload("res://scripts/presentation/lighting/light_rig.gd")
const DeepSpace = preload("res://resources/presentation/lighting/deep_space.tres")
const ColdOrbit = preload("res://resources/presentation/lighting/cold_orbit.tres")
const PaintedArmour = preload("res://resources/presentation/materials/naval_alloys.tres")
const Tarantula = preload("res://resources/presentation/backdrops/tarantula_playable.tres")
const SlotCard = preload("res://cards/14_energy_surge.tres")
var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)


func settle(board: Control) -> bool:
	var deadline := Time.get_ticks_msec() + 50000
	while not board.card_input_ready() and Time.get_ticks_msec() < deadline:
		await process_frame
	return board.card_input_ready()


func save_fingerprint() -> String:
	return FileAccess.get_sha256(Save.PATH) if FileAccess.file_exists(Save.PATH) else "absent"


func run() -> void:
	var previous_drift := Preferences.cinematic_drift()
	# Geometry / camera restoration comparison needs the fixed reference pose.
	Preferences.set_cinematic_drift(false)
	OS.set_environment("ARCOSPACE_BATTLE_CINEMATICS", "0")
	OS.set_environment("ARCOSPACE_BATTLE_HUD_BOOT", "0")
	root.size = Vector2i(686, 384)
	var before_save := save_fingerprint()
	var prior_back := quit_on_go_back
	Build.lock()
	var denied := Console.new()
	root.add_child(denied)
	await process_frame
	check(not is_instance_valid(denied), "A directly constructed console still requires developer access")
	Build.unlock(Build.DEVELOPER_PIN)
	var music := root.get_node("Music")
	music.play_title()
	var lab := Lab.new()
	root.add_child(lab)
	await process_frame
	var stage = lab.stage
	check(stage != null and stage.ship_for("player").is_inside_tree(), "The standalone stage uses live spacecraft")
	await check_lighting(stage)
	check_surfaces(stage)
	check_environment_looks(stage)
	await check_camera_library(stage)
	var calls: Array[String] = []
	check(stage.register(&"probe", func(options): calls.append(options.side)), "A caller can register a local effect")
	check(not stage.register(&"probe", func(_options): pass), "Duplicate effect keys are rejected")
	check(stage.play(&"probe", {"side": "enemy"}) and calls == ["enemy"], "Independent registry dispatch needs no Board or expedition")
	check(not stage.play(&"missing"), "Unknown effects are rejected")
	for index in 12:
		stage.prepare_playback()
		stage.play(&"beam", {"audio": false})
		await process_frame
	check(stage.effects.tweens.size() <= 1 and stage.effects.temporary_nodes.size() <= 1,
		"Repeated weapon playback keeps one current timeline and beam")
	stage.prepare_playback()
	stage.play(&"destruction", {"side": "enemy", "audio": false, "reduced": 0})
	var old_field: WeakRef = weakref(stage.field)
	var original_light: float = stage.sun.light_energy
	stage.prepare_playback()
	check(old_field.get_ref() == null and stage.is_ancestor_of(stage.ship_for("enemy"))
		and is_equal_approx(stage.sun.light_energy, original_light), "Destruction cancellation frees its fragments and restores the stage")
	stage.play(&"shield_collapse", {"audio": false, "reduced": 0})
	var ship = stage.ship_for("player")
	check(ship.shield_strength == 0, "Collapse runs the real shield shatter")
	stage.prepare_playback()
	check(ship.shield_strength > 0, "Cancel restores the original shield strength")
	lab.open_console()
	check(lab._stage_viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED,
		"The hidden independent viewport does not render under the combat bench")
	var console = lab.console
	if not await settle(console.board):
		check(false, "Real production board reaches input-ready state")
		lab.free()
		print("Developer workbench: %d checks, %d failures" % [checks, failures])
		quit(1)
		return
	var initial: Dictionary = Checkpoint.capture(console.board)
	var board: WeakRef = weakref(console.board)
	check(console.viewport.world_3d != root.world_3d and console.board.expedition == null, "Bench owns a private world with no expedition")
	check(console.board.player_ship_data.ship_name == "Endeavour"
		and console.board.enemy_ship_data.ship_name == "Rustjack", "Benchmark uses two authored ship models")
	var combat := Checkpoint.capture(console.board)
	var combat_player = console.board.cinematic_director.player
	check(combat_player.hull_material is ORMMaterial3D
		and console.board.backdrop.material_override.get_shader_parameter("panorama") == Tarantula.resolve_panorama(false)
		and console.board.backdrop.material_override.get_shader_parameter("angular_focus") == Tarantula.angular_focus,
		"Deep Space uses the same material and environment families as the playground")
	var deep_sky: ShaderMaterial = console.board.backdrop.material_override
	check(deep_sky.get_shader_parameter("packed_stars") and deep_sky.get_shader_parameter("cloud_window") == Tarantula.cloud_window
		and deep_sky.get_shader_parameter("cloud_black_point") == Tarantula.cloud_black_point
		and Tarantula.cloud_window.x > 0.0,
		"Production Deep Space isolates its cloud colour while retaining the independent star channel")
	console.board.set_revised_materials(false)
	check(combat_player.hull_material is StandardMaterial3D and Checkpoint.capture(console.board) == combat,
		"Restoring the original hull material changes presentation only")
	console.board.set_revised_materials(true)
	var preview_board = console.board
	var classic_pose: Transform3D = preview_board.battle_camera.global_transform
	var preview_button: MenuButton = preview_board.get_node("PreviewCamera")
	var menu := preview_button.get_popup()
	check(not preview_button.disabled and preview_button.visible and preview_button.size.y >= 48.0
		and menu.item_count == 7 and menu.is_item_checked(0)
		and menu.get_item_text(4) == "Cinematic Confrontation" and menu.get_item_text(5) == "Close Pursuit" and menu.get_item_text(6) == "Top Down",
		"The developer camera menu exposes both cinematic views and the current selection")
	for index in range(1, 4):
		check(preview_board.set_preview_camera(index) and not preview_board.battle_camera.global_transform.is_equal_approx(classic_pose),
			"Preview angle %d changes the camera" % index)
		var lens: Camera3D = preview_board.battle_camera
		var frame := lens.get_viewport().get_visible_rect()
		var fits := true
		var front := true
		var low := Vector2(INF, INF)
		var high := Vector2(-INF, -INF)
		for model in [preview_board.cinematic_director.player, preview_board.cinematic_director.enemy]:
			var hull: AABB = model.measure_hull()
			var center: Vector3 = model.to_global(hull.get_center())
			fits = fits and not lens.is_position_behind(center) and frame.has_point(lens.unproject_position(center))
			for corner in range(8):
				var point: Vector3 = model.to_global(hull.get_endpoint(corner))
				front = front and not lens.is_position_behind(point)
				var screen_point := lens.unproject_position(point)
				low = low.min(screen_point)
				high = high.max(screen_point)
		check(fits and front, "Detail angle %d keeps both ship centers in frame and the camera outside the hulls" % index)
		var selected_shots := 0
		for option in menu.item_count:
			if menu.is_item_checked(option): selected_shots += 1
		check(menu.is_item_checked(index) and selected_shots == 1, "The camera menu marks only the active shot")
		var coverage: Vector2 = (high - low) / preview_board._flight_frame().size
		# Tactical polish deliberately widens the non-shoulder lens by 8%.
		# Keep the original hull-fill floor for the unchanged shoulder and legacy shots.
		var widened: bool = preview_board.interface_design.aerospace and preview_board.interface_design.tactical_polish and preview_board.gameplay_shots()[index].title != "Over the shoulder"
		var minimum_coverage: float = 0.90 / 1.08 if widened else 0.90
		check(maxf(coverage.x, coverage.y) >= minimum_coverage,
			"Detail angle %d fills the frame with hulls rather than distant shield bounds (coverage %.3f, minimum %.3f)" % [index, maxf(coverage.x, coverage.y), minimum_coverage])
		if index == 2:
			check(lens.global_basis.z.dot(classic_pose.basis.z) < cos(deg_to_rad(30.0)),
				"Telephoto shot is at least 30 degrees from the classic angle")
	var alternate: Transform3D = preview_board.battle_camera.global_transform
	preview_board.cinematic_director._begin("camera_preview_regression", false)
	check(preview_board.battle_camera.global_transform.is_equal_approx(classic_pose)
		and not preview_board.set_preview_camera(2) and not preview_button.visible,
		"Cinematics receive the original camera and lock preview selection")
	preview_board.cinematic_director.cancel()
	check(preview_board.camera_preview_index == 3 and preview_board.battle_camera.global_transform.is_equal_approx(alternate),
		"Cinematic cancellation restores the selected preview")
	preview_board.cinematic_director._begin("destruction", false)
	preview_board.environment_look.set_treatment(1.0)
	preview_board.cinematic_director.cancel()
	var restore_deadline := Time.get_ticks_msec() + 5000
	while not is_zero_approx(preview_board.environment_look.amount) and Time.get_ticks_msec() < restore_deadline:
		await process_frame
	check(is_zero_approx(preview_board.environment_look.amount) and preview_board.camera_preview_index == 3,
		"Interrupted cinematic restores the gameplay grade and camera selection")
	var lens: Camera3D = preview_board.battle_camera
	var compact_size := lens.get_viewport().get_visible_rect().size
	root.size = Vector2i(1280, 540)
	for frame in 6: await process_frame
	var wide_frame := lens.get_viewport().get_visible_rect()
	var wide_centers_fit := true
	for model in [preview_board.cinematic_director.player, preview_board.cinematic_director.enemy]:
		var center: Vector3 = model.to_global(model.measure_hull().get_center())
		wide_centers_fit = wide_centers_fit and wide_frame.has_point(lens.unproject_position(center))
	check(wide_frame.size.x > compact_size.x and wide_centers_fit and preview_board.camera_preview_index == 3,
		"Resizing to a wide viewport reframes both ship centers and retains the selected angle")
	root.size = Vector2i(686, 384)
	for frame in 6: await process_frame
	check(preview_board.set_preview_camera(0) and preview_board.battle_camera.global_transform.is_equal_approx(preview_board._classic_pose)
		and preview_board.battle_camera.global_basis.is_equal_approx(classic_pose.basis)
		and is_equal_approx(preview_board.battle_camera.fov, preview_board._classic_fov)
		and preview_board.backdrop.scale.is_equal_approx(preview_board._classic_backdrop_scale)
		and Checkpoint.capture(preview_board) == combat, "Classic restores camera, backdrop and combat snapshot")
	var port: SpotLight3D = combat_player.body.get_node("HullAccentPort")
	var starboard: SpotLight3D = combat_player.body.get_node("HullAccentStarboard")
	check(port.visible and starboard.visible and not port.shadow_enabled and not starboard.shadow_enabled
		and port.light_cull_mask == preview_board.PLAYER_HULL_LIGHT_LAYER
		and starboard.light_cull_mask == port.light_cull_mask, "The player owns two isolated shadowless hull accents")
	var port_local: Vector3 = combat_player.to_local(port.global_position)
	var starboard_local: Vector3 = combat_player.to_local(starboard.global_position)
	var hull_center: Vector3 = combat_player.measure_hull().get_center()
	check(is_equal_approx(port_local.x, starboard_local.x) and is_equal_approx(port_local.y, starboard_local.y)
		and is_equal_approx((port_local.z + starboard_local.z) * 0.5, hull_center.z),
		"Hull accents mirror across the ship centerline")
	var hull_fill: OmniLight3D = console.board.cinematic_director.player.body.get_node("HullVisibilityLight")
	var transform: Transform3D = console.board.battle_camera.transform
	check(console.board.set_lighting_profile(null) and console.board.lighting_rig.world.environment.sky == null
		and is_equal_approx(hull_fill.light_energy, 1.65) and not port.visible and not starboard.visible,
		"The live Board can restore its authored light without replacing the scene")
	check(console.board.set_lighting_profile(DeepSpace) and transform == console.board.battle_camera.transform
		and is_equal_approx(hull_fill.light_energy, DeepSpace.local_fill_energy)
		and combat == Checkpoint.capture(console.board), "A/B lighting leaves the production camera and combat snapshot unchanged")

	check(root.get_visible_rect().encloses(console.inspector.get_global_rect()), "Inspector fits compact landscape")
	var retired_board: Control = console.board
	var retired_viewport: SubViewport = retired_board.get_node("BattleView/Viewport")
	console.benchmark()
	check(retired_board.is_queued_for_deletion() and not retired_board.visible and not retired_board.can_process()
		and retired_viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED,
		"Replay disables the old board and viewport before deferred deletion")
	await process_frame
	check(await settle(console.board), "Reset settles")
	check(board.get_ref() == null and initial == Checkpoint.capture(console.board),
		"Reset recreates a deterministic hand, stats and RNG snapshot")
	console.stats.energy.value = 89
	check(console.apply_stats() and console.board.player_energy == 89, "Stat changes reach only the sandbox board")
	console._pick_card("energy surge")
	check(console.card_picker.item_count > 0 and console.inject(SlotCard, "player", 0), "Catalogue search and slot injection work")
	check(console.store_checkpoint(), "A settled player turn can store a development checkpoint")
	check(await console.board._act("player", 0, false) and console.board.player_energy == 92
		and console.board.current_actor == "player", "A test card uses normal payment, effect and Play Again")
	console.manual.button_pressed = true
	check(await console.board._act("player", 0, true) and console.board.current_actor == "enemy"
		and console.board.enemy_timer.paused, "Player discard hands control to the manual enemy")
	check(await console.board._act("enemy", 0, true) and console.board.current_actor == "player",
		"Manual enemy actions use the same turn resolver")
	console.manual.button_pressed = false
	var saved: Dictionary = console.checkpoint.snapshot
	console._restart()
	check(await settle(console.board) and console.board.player_energy != 89, "Restart discards edited stats")
	var pre_restore: WeakRef = weakref(console.board)
	check(console.restore_checkpoint() and saved == Checkpoint.capture(console.board)
		and console.board.hand.cards[0] == SlotCard, "Checkpoint restores injected hand and exact combat state")
	await process_frame
	check(pre_restore.get_ref() == null, "Checkpoint restore releases the retired board at frame cleanup")
	console.board.battle_effects.enabled = false
	check(console.force_result("enemy") and console.board.result_recorded, "Defeat runs normal result resolution")
	console.benchmark()
	check(await settle(console.board), "Another replay can start after defeat")
	console.board.battle_effects.enabled = false
	check(console.force_result("player") and console.board.result_recorded, "Victory runs normal result resolution")
	check(save_fingerprint() == before_save, "The playground and bench leave production saves untouched")
	console._close()
	await process_frame
	check(music.current_track == "title", "Returning from the bench restores the host track")
	lab.open_console()
	music.play_starmap()
	lab.queue_free()
	await process_frame
	check(not is_instance_valid(lab) and quit_on_go_back == prior_back, "Closing frees both scenes and restores Back behavior")
	check(music.current_track == "starsystem", "Disposing the bench leaves the next screen's track in control")
	music.play_track("", true)
	check(music.player.stream == null and (music.outgoing == null or music.outgoing.stream == null),
		"Stopping music releases both stream references")
	if DisplayServer.get_name() == "headless":
		await check_strategic()
	check(save_fingerprint() == before_save, "The unsaved map controls also preserve the production save")
	Preferences.set_cinematic_drift(previous_drift)
	print("Developer workbench: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)



func check_strategic() -> void:
	var state = preload("res://scripts/expedition_state.gd").new()
	var launch = preload("res://scripts/expedition/developer_launch.gd")
	state.start(0, preload("res://encounters/expedition_rules.tres"), 19,
		launch.configuration("warzone", 1, -1))
	var host = preload("res://scenes/expedition.tscn").instantiate()
	host.resume_data = {"state": state}
	root.add_child(host)
	await process_frame
	check(not host.persistence_enabled, "Development map disables persistence")
	host._developer_grant()
	check(state.salvage >= 50, "Runtime grants are applied to the sandbox state")
	host._developer_advance(false)
	var overview = host.strategic_overview
	check(overview.activity != null and overview._dev_controls.visible, "Development map exposes clock controls during committed spans")
	if overview.activity != null:
		var old_time: float = overview.activity.elapsed
		var stepped: bool = overview.developer_step()
		check(stepped and is_equal_approx(overview.activity.elapsed - old_time, overview.Activity.STEP),
			"Step consumes exactly one authoritative activity slice")
		var paused_time: float = overview.activity.elapsed
		for frame in 8: await process_frame
		check(is_equal_approx(overview.activity.elapsed, paused_time), "Paused activity stays at its current authoritative slice")
		overview.finish_immediately()
	host.free()
	await process_frame


func check_lighting(stage: Node3D) -> void:
	var world := WorldEnvironment.new()
	var key := DirectionalLight3D.new()
	var fill := DirectionalLight3D.new()
	var shared: Environment = stage.environment
	world.environment = shared
	var rig := Rig.new(world, key, fill)
	check(world.environment != shared and world.environment.sky != shared.sky
		and world.environment.sky.sky_material != shared.sky.sky_material,
		"Scene ownership includes separate Environment, Sky and panorama material resources")
	var stage_color: Color = stage.sun.light_color
	var authored := rig.capture()
	rig.apply(ColdOrbit)
	check(is_equal_approx(key.light_energy, ColdOrbit.key_energy) and key.light_color == ColdOrbit.key_color
		and world.environment.sky.sky_material.panorama == ColdOrbit.panorama, "A second scene applies its own directional and HDRI profile")
	check(stage.sun.light_color == stage_color and shared.sky.sky_material.panorama == DeepSpace.panorama,
		"Changing the second scene leaves the first profile in place")
	check(world.environment.background_mode == shared.background_mode
		and world.environment.reflected_light_source == Environment.REFLECTION_SOURCE_SKY,
		"Only specular lighting samples the hidden panorama")
	var owned_sky := world.environment.sky
	rig.set_panorama(null, 0.4, 0.0)
	check(world.environment.sky == null and world.environment.reflected_light_source == Environment.REFLECTION_SOURCE_DISABLED,
		"An absent HDRI falls back to directional and ambient lighting")
	rig.set_glow(true)
	check(world.environment.glow_enabled, "Glow is available independently of HDR tonemap support")
	var original_tone := world.environment.tonemap_mode
	Rig.apply_highlight_glow(world.environment, true)
	var full_intensity := world.environment.glow_intensity
	check(world.environment.glow_enabled and is_zero_approx(world.environment.glow_bloom)
		and world.environment.tonemap_mode == original_tone, "Highlight treatment preserves tone and excludes broad bloom")
	Rig.apply_highlight_glow(world.environment, true, true)
	check(world.environment.glow_intensity < full_intensity and not shared.glow_enabled,
		"Compact glow is restrained and scene-local")
	Rig.apply_highlight_glow(world.environment, false)
	check(not world.environment.glow_enabled, "Disabling highlight glow removes the optical pass")
	await process_frame
	rig.restore(authored)
	check(world.environment.sky == owned_sky and world.environment.sky.sky_material.panorama == DeepSpace.panorama,
		"Restoring a snapshot reuses the scene's radiance resource and restores its panorama")
	world.environment.background_mode = Environment.BG_SKY
	rig.set_panorama(ColdOrbit.panorama, 0.4, 0.0)
	check(world.environment.sky.sky_material.panorama == DeepSpace.panorama,
		"A visible authored sky cannot be replaced by a reflection override")
	world.free()
	key.free()
	fill.free()

	stage.select_lighting(ColdOrbit)
	stage.fill.light_energy = 0.23
	stage.rebuild(true)
	check(stage.selected_lighting == ColdOrbit and is_equal_approx(stage.fill.light_energy, 0.23)
		and stage.environment.sky.sky_material.panorama == ColdOrbit.panorama,
		"Scene rebuild preserves HDRI and edited light settings")
	stage.select_lighting(null)
	check(stage.environment.sky == null and is_equal_approx(stage.environment.ambient_light_energy, 0.68),
		"The original bench configuration remains directly available")
	stage.select_lighting(DeepSpace)


func check_surfaces(stage: Node3D) -> void:
	var player = stage.ship_for("player")
	var enemy = stage.ship_for("enemy")
	var geometry: Mesh = player.get_node("Body/Hull").mesh
	var shield_pose: Transform3D = player.shield.transform
	var revised: ORMMaterial3D = player.hull_material
	check(revised != PaintedArmour and revised.orm_texture == PaintedArmour.orm_texture
		and revised.normal_texture != null and revised.next_pass == player.damage_material,
		"Revised armour shares texture data while keeping its own material and impact pass")
	check(enemy.hull_material is ORMMaterial3D and enemy.hull_material.orm_texture == revised.orm_texture
		and enemy.hull_material != revised, "Rustjack shares the packed atlas with separately owned plating")
	stage.edit_surface(0, &"roughness", 0.41)
	check(player.hull_material is StandardMaterial3D
		and player.hull_material.roughness_texture == revised.orm_texture
		and player.hull_material.metallic_texture == revised.orm_texture
		and player.hull_material.next_pass == player.damage_material,
		"Packed channel controls retain material maps and can change the visible roughness")
	stage.edit_surface(0, &"emission_enabled", true)
	stage.edit_surface(0, &"emission_energy_multiplier", 0.8)
	stage.select_backdrop(null)
	check(is_equal_approx(PaintedArmour.roughness, 1.0) and is_equal_approx(enemy.hull_material.roughness, 1.0),
		"Temporary edits stay local to the previewed ship")
	stage.rebuild(true)
	player = stage.ship_for("player")
	check(is_equal_approx(player.hull_material.roughness, 0.41) and player.hull_material.emission_enabled
		and stage.selected_backdrop == null and player.hull_material.next_pass == player.damage_material,
		"Rebuild restores the selected backdrop and material overrides with the new effect owner")
	var original_mesh: Mesh = player.get_node("Body/Hull").mesh
	stage.select_surfaces(0, false)
	check(player.hull_material is StandardMaterial3D and not player.hull_material.emission_enabled
		and player.get_node("Body/Hull").mesh == original_mesh and player.shield.transform == shield_pose,
		"Reset restores the original material while retaining mesh and shield fitting")
	check(geometry.get_aabb().is_equal_approx(original_mesh.get_aabb()), "The benchmark hull geometry retains its authored bounds")
	var authored_roughness: float = player.hull_material.roughness
	stage.edit_surface(0, &"roughness", 0.19)
	stage.select_surfaces(0, false)
	check(is_equal_approx(player.hull_material.roughness, authored_roughness),
		"Reset also removes temporary overrides on an original material")
	stage.select_surfaces(0, true)
	stage.select_backdrop(stage.default_backdrop)


func check_environment_looks(stage: Node3D) -> void:
	stage.select_environment(1)
	var orbit = stage.environment_look
	var planet: Node3D = orbit.planet()
	var appearance: Material = planet.material_override
	check(orbit.profile.title == "Aureline Orbit" and planet.scale.x > 1.8,
		"Orbit preview mounts the shared profile and large authored planetary limb")
	orbit.set_treatment(0.35)
	var blend: Vector4 = stage.field.get_node("MeshInstance3D").material_override.get_shader_parameter("backdrop_grade")
	var authored: Vector4 = orbit.profile.backdrop.playable_grade
	check(blend.is_equal_approx(authored.lerp(orbit.profile.backdrop.scenic_grade, 0.35)),
		"Presentation blend updates the current sky without moving the planet")
	stage.compact_backdrop = true
	stage.select_backdrop(stage.selected_backdrop)
	var texture: Texture2D = stage.field.get_node("MeshInstance3D").material_override.get_shader_parameter("panorama")
	check(texture.get_width() == 2048 and is_equal_approx(orbit.amount, 0.35),
		"Compact quality preserves treatment and uses a separate texture")
	stage.set_objects_visible(false)
	planet.position.y -= 4.0
	var moved := planet.position
	stage.rebuild(true)
	check(stage.environment_look.planet().position.is_equal_approx(moved)
		and not stage.environment_look.planet().is_visible_in_tree()
		and is_equal_approx(stage.environment_look.amount, 0.35), "Rebuilding retains active composition preview")
	stage.reset_environment()
	check(stage.environment_look.planet().material_override == appearance and stage.environment_look.amount == 0.0
		and stage.environment_look.planet().position != moved, "Reset restores authored scene styling")
	stage.select_environment(3)
	var mount: Node3D = stage.field.get_node("EnvironmentGeometry")
	check(mount.has_node("UmberBelt") and not mount.get_node("RockyMiddleField").visible,
		"Curated rock field replaces old visible density")
	stage.environment_look.transition(stage, true, true)
	stage.environment_look.apply(null, false)
	check(not mount.has_node("UmberBelt") and mount.get_node("RockyMiddleField").visible
		and stage.environment_look.amount == 0.0, "Restoring the field releases scenery and cancels its transition")
	stage.select_environment(4)
	check(stage.environment_look.profile.title == "Viridian Sea" and stage.field.get_node("EnvironmentGeometry").has_node("ViridianSea"), "Developer can directly preview new seeded belt variation")
	stage.rebuild(true)
	check(stage.environment_look.profile.title == "Viridian Sea", "Viridian preview survives ship rebuild")
	stage.reset_environment()
	check(stage.environment_look.profile.title == "Viridian Sea", "Reset retains selected cinematic environment")
	stage.compact_backdrop = false
	stage.select_environment(0)


func check_camera_library(stage: Node3D) -> void:
	var library = stage.CameraShots
	stage.restore_authored_camera()
	var original: Transform3D = stage.camera.global_transform
	var lens: float = stage.camera.fov
	var shot = library.cinematic[1].duplicate()
	shot.fov = 33.0
	stage.audition_camera(shot, false, false)
	var player_shot: Transform3D = stage.camera.global_transform
	check(is_equal_approx(stage.camera.fov, 33.0) and is_equal_approx(stage.environment_look.amount, 1.0)
		and not is_equal_approx(shot.fov, library.cinematic[1].fov), "Audition edits use the shared shot without mutating its resource")
	stage.audition_camera(shot, true, false)
	check(not stage.camera.global_transform.is_equal_approx(player_shot), "Focus changes the subject of the same reusable shot")
	stage.audition_cut_pair(false, true)
	stage.restore_authored_camera()
	await create_timer(0.46).timeout
	check(stage.camera.global_transform.is_equal_approx(original) and is_equal_approx(stage.camera.fov, lens)
		and is_zero_approx(stage.environment_look.amount), "Reset cancels a preview sequence and restores authored framing and grade")
	stage.view_from(0)
