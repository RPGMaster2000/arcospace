extends "res://tools/capture_developer_workbench.gd"
## Native same-process comparisons of the Stage 06 adapters and production Stage 07 cues.
const Effects = preload("res://scripts/battle_effects.gd")
const Weapon = preload("res://scripts/effects/weapon_presentation.gd")
const Dreadnought = preload("res://ships/enemy/sentinel_dreadnought.tres")


func run() -> void:
	var args := OS.get_cmdline_user_args()
	output = args[0] if not args.is_empty() else "user://cinematic-combat"
	OS.set_environment("ARCOSPACE_BATTLE_CINEMATICS", "0")
	OS.set_environment("ARCOSPACE_BATTLE_HUD_BOOT", "0")
	Build.unlock(Build.DEVELOPER_PIN)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	root.size = Vector2i(1280, 720)
	var lab := Lab.new()
	root.add_child(lab)
	lab.open_console()
	var board = lab.console.board
	var deadline := Time.get_ticks_msec() + 90000
	while not board.card_input_ready() and Time.get_ticks_msec() < deadline: await process_frame
	if not board.card_input_ready():
		push_error("Combat benchmark did not settle")
		quit(1)
		return
	lab.console.chrome.hide()
	var viewport: SubViewport = board.battle_camera.get_viewport()
	var rid := viewport.get_viewport_rid()
	var fx: Node = board.battle_effects
	var victim: Node3D = board.cinematic_director.enemy
	for ship in [board.cinematic_director.player, victim]:
		ship.set_process(false)
		ship.position = ship.rest_position
		ship.body.basis = ship._rest_body_basis
		ship.shield.basis = ship._rest_shield_basis
	var compact := "--compact" in args
	if compact:
		board.environment_look.apply(board.environment_look.profile, true)
		viewport.scaling_3d_scale = 1.5
	RenderingServer.viewport_set_measure_render_time(rid, true)
	print("Native renderer ", RenderingServer.get_current_rendering_method(), " | ",
		RenderingServer.get_video_adapter_name(), " | viewport ", viewport.size, " × ", viewport.scaling_3d_scale)
	for camera in [0, 3]:
		board.set_preview_camera(camera)
		var view_name := "classic" if camera == 0 else "shoulder"
		for frame in 8: await process_frame
		await sample(view_name + "-idle-before", viewport, fx, victim)
		for variant in ["legacy", "default", "default", "legacy"]:
			var shot: Tween = fx._play_direct_damage("player", Effects.BEAM_SECONDS, false, false, 1,
				{"family": Weapon.BEAM, "variant": variant, "compact": compact, "intercept": true})
			shot.pause()
			shot.custom_step(0.17)
			for frame in 7: await process_frame
			await sample(view_name + "-" + variant + "-beam", viewport, fx, victim)
			fx.cancel_preview()
		if "--captures" in args:
			for family: StringName in Weapon.FAMILIES:
				for variant in (["legacy", "default"] if family in [Weapon.BEAM, Weapon.PLASMA] else ["default"]):
					var shot: Tween = fx._play_direct_damage("player", Effects.BEAM_SECONDS,
						family == Weapon.PLASMA and variant == "legacy", false, 1, {
						"family": family, "variant": variant, "compact": compact, "magnitude": 18, "intercept": true})
					shot.pause()
					var tag: String = view_name + "-" + String(family) + "-" + variant
					shot.custom_step(0.045)
					if family in [Weapon.BEAM, Weapon.PLASMA]: await capture_view(viewport, tag + "-charge")
					shot.custom_step(0.23)
					await capture_view(viewport, tag + "-travel")
					if family == Weapon.PLASMA and variant == "default": await capture(tag + "-hud")
					shot.custom_step(0.155)
					if family in [Weapon.BEAM, Weapon.PLASMA, Weapon.MISSILE]: await capture_view(viewport, tag + "-arrival")
					fx.cancel_preview()
		var contact: Tween = shield(victim, board.cinematic_director.player, fx, 18)
		for frame in 6: await process_frame
		await sample(view_name + "-shield-contact", viewport, fx, victim)
		var heavy: Tween = fx._play_direct_damage("player", Effects.BEAM_SECONDS, false, false, 1,
			{"family": Weapon.HEAVY, "magnitude": 22, "compact": compact, "intercept": true})
		heavy.pause()
		heavy.custom_step(0.19)
		await sample(view_name + "-combined", viewport, fx, victim)
		fx.cancel_preview()
		if "--captures" in args:
			contact.kill()
			contact = shield(victim, board.cinematic_director.player, fx, 18)
			await capture_view(viewport, view_name + "-shield-heavy")
			contact.custom_step(0.18)
			await capture_view(viewport, view_name + "-shield-fade")
		contact.kill()
		victim.clear_shield_effects()
		await sample(view_name + "-idle-after", viewport, fx, victim)
		if "--captures" in args:
			var impact: Tween = shield(victim, board.cinematic_director.player, fx, 5)
			await capture_view(viewport, view_name + "-shield-normal")
			impact.kill()
			victim.clear_shield_effects()
	if "--captures" in args:
		lab.console.queue_free()
		await process_frame
		lab._settings.hide()
		var stage := lab.stage
		var view := stage.get_viewport() as SubViewport
		RenderingServer.viewport_set_measure_render_time(view.get_viewport_rid(), true)
		for index in 4:
			stage.select_environment(index)
			var options := {"side": "enemy", "audio": false, "magnitude": 14, "compact": compact, "seconds": 0.6}
			for cue: StringName in [&"ship_hull_impact", &"emp", &"ship_hull_repair", &"overdrive", &"shield_overflow"]:
				stage.prepare_playback()
				stage.play(cue, options)
				if stage._motion != null:
					stage._motion.pause()
					stage._motion.custom_step(0.28)
				else:
					await create_timer(0.14).timeout
				await capture_view(view, "environment-%d-%s" % [index, cue])
				if index == 0 and cue == &"emp":
					await sample("lab-emp", view, stage.effects, stage.ship_for("enemy"))
		for scale_name in ["small", "capital"]:
			if scale_name == "capital":
				stage.profiles[1] = Dreadnought
				stage.rebuild()
			for variant in ["legacy", "default"]:
				stage.prepare_playback()
				stage.play(&"destruction", {"side": "enemy", "audio": false, "variant": variant, "reduced": 0})
				if stage._motion == null: continue
				stage._motion.pause()
				for delta in [0.08, 0.91, 0.82, 0.50]:
					stage._motion.custom_step(delta)
					await capture_view(view, "destruction-%s-%s-%d" % [scale_name, variant, roundi(delta * 100)])
					if delta == 0.82:
						await sample("lab-destruction-%s-%s" % [scale_name, variant], view, stage.effects, stage.ship_for("enemy"))
		lab._settings.show()
		lab._settings.current_tab = lab._settings.get_node("Combat VFX").get_index()
		await capture("workbench-combat-vfx")
	lab.free()
	await process_frame
	quit(int(failed))


func shield(ship: Node3D, source_ship: Node3D, fx: Node, magnitude: int) -> Tween:
	var source := Effects.ImportedVFX.muzzle_origin(source_ship, ship)
	var point: Vector3 = ship.shield_contact_from(source, ship.shield.global_position)
	var tween := fx.create_tween()
	tween.pause()
	ship.flash_shield(tween, point, point - source, magnitude, 0.32)
	tween.custom_step(0.08)
	return tween


func sample(label: String, viewport: SubViewport, fx: Node, ship: Node3D) -> void:
	var frames: Array[float] = []
	var cpu: Array[float] = []
	var gpu: Array[float] = []
	var rid := viewport.get_viewport_rid()
	await RenderingServer.frame_post_draw
	var then := Time.get_ticks_usec()
	for i in 45:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		frames.append((now - then) / 1000.0)
		then = now
		cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
	frames.sort()
	cpu.sort()
	gpu.sort()
	var weapon_nodes: int = 0
	var particles: int = 0
	var materials: Dictionary = {}
	for effect in fx.imported_nodes:
		if not is_instance_valid(effect): continue
		weapon_nodes += 1
		for part in effect.find_children("*", "GeometryInstance3D", true, false):
			weapon_nodes += 1
			if part.material_override != null: materials[part.material_override] = true
			if part is GPUParticles3D and part.emitting and part.visible: particles += part.amount
	var shields := 0
	for patch in ship.shield_contacts.patches: shields += int(patch.visible)
	var voices := 0
	for voice in root.get_node("Sfx").players: voices += int(voice.playing)
	var draws := RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,
		RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	print("sample ", JSON.stringify({"scene": label, "median_ms": frames[22], "p95_ms": frames[42],
		"cpu_ms": cpu[22], "gpu_ms": gpu[22], "draws": draws, "effect_nodes": weapon_nodes,
		"effect_materials": materials.size(), "shield_patches": shields, "particles": particles, "voices": voices,
		"texture_bytes": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)}))
