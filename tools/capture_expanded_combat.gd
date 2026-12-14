extends "res://tools/capture_cinematic_combat.gd"
## Same-process Stage 10 vs expanded library on the actual Combat Bench.

const Catalog := preload("res://resources/presentation/combat_weapons.tres")
const Representative := [&"laser_pulse", &"cutting_beam", &"execution_beam", &"antimatter",
	&"phase", &"plasma_bolt", &"plasma_packets", &"plasma_orb", &"ion_orb", &"branch_lightning",
	&"guided_missile", &"missile_swarm", &"torpedoes", &"warhead", &"railgun", &"kinetic_rapid",
	&"exotic_orb", &"shield_discharge", &"boarding", &"demolition", &"incendiary"]
const Measured := [&"laser_pulse", &"missile_swarm", &"cutting_beam", &"railgun", &"branch_lightning"]
const Contacts := [&"railgun", &"torpedoes", &"plasma_bolt", &"ion_orb", &"incendiary", &"exotic_orb"]


func run() -> void:
	var args := OS.get_cmdline_user_args()
	output = args[0] if not args.is_empty() else "user://expanded-combat"
	OS.set_environment("ARCOSPACE_BATTLE_CINEMATICS", "0")
	OS.set_environment("ARCOSPACE_BATTLE_HUD_BOOT", "0")
	Build.unlock(Build.DEVELOPER_PIN)
	Effects.Preferences.set_battle_vfx(true)
	Effects.Preferences.set_ui_motion(1)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	root.size = Vector2i(1280, 720)
	if "--profile" in args:
		profile = Measurements.new(self, output + "-profile.jsonl", {"fixture": "combat-rotation",
			"compact": "--compact" in args, "glow": "--glow" in args, "phase_seconds": 0.275})
		if profile.file == null:
			quit(1)
			return
	var lab := Lab.new()
	root.add_child(lab)
	lab.open_console()
	var board = lab.console.board
	var deadline := Time.get_ticks_msec() + 30000
	while not board.card_input_ready() and Time.get_ticks_msec() < deadline: await process_frame
	if not board.card_input_ready():
		push_error("Expanded combat benchmark did not settle")
		quit(1)
		return
	lab.console.chrome.hide()
	var viewport: SubViewport = board.battle_camera.get_viewport()
	var fx: Node = board.battle_effects
	var target: Node3D = board.cinematic_director.enemy
	var design: Resource = board.interface_design.duplicate()
	var compact := "--compact" in args
	var glow := "--glow" in args
	design.compact = compact
	board.audition_interface(design, false, false)
	board.set_preview_camera(4)
	board.audition_highlight_glow(glow)
	fx.reduced_override = 0
	fx.preview_vfx = true
	for ship in [board.cinematic_director.player, target]:
		ship.set_process(false)
		ship.position = ship.rest_position
		ship.body.basis = ship._rest_body_basis
		ship.shield.basis = ship._rest_shield_basis
	for frame in 8: await process_frame
	RenderingServer.viewport_set_measure_render_time(viewport.get_viewport_rid(), true)
	print("Native renderer ", RenderingServer.get_current_rendering_method(), " | ",
		RenderingServer.get_video_adapter_name(), " | ", viewport.size, " x ", viewport.scaling_3d_scale)
	if "--contacts" in args or "--reel" in args:
		if "--contacts" in args: await _capture_contacts(board, fx, target)
		else: await _reel(fx)
		root.get_node("Music").play_track("", true)
		lab.free()
		for frame in 8: await process_frame
		quit(int(failed))
		return
	await effect_sample("idle", viewport, fx, target)
	for id in Representative:
		if profile == null and "--captures" not in args and id not in Measured: continue
		var style := Catalog.styles[id] as Weapon.Style
		for variant in (["default"] if profile != null else ["stage10", "default"]):
			var case := {"style": style, "family": style.family, "variant": variant,
				"compact": compact, "intercept": true, "magnitude": 14}
			var started := Time.get_ticks_usec()
			var shot: Tween = fx._play_direct_damage("player", Effects.BEAM_SECONDS, false, false, 1, case)
			shot.pause()
			shot.custom_step(0.275)
			await process_frame
			var label := "%s-%s" % [variant, id]
			if "--captures" in args: await capture(label + "-travel")
			if profile != null:
				await RenderingServer.frame_post_draw
				profile.mark(label + "-first-frame", (Time.get_ticks_usec() - started) / 1000.0)
			if id in Measured or (profile != null and id in [&"plasma_bolt", &"torpedoes"]):
				await effect_sample(label, viewport, fx, target)
			fx.cancel_preview()
			await process_frame
	for variant in ["stage10", "default"]:
		var style: Weapon.Style = Catalog.styles[&"torpedoes"] if variant == "default" else null
		var contact := shield(target, board.cinematic_director.player, fx, 14)
		if style != null:
			contact.kill()
			fx._localized_shield_hit(target, "enemy", 14, {}, style)
			fx.tweens.back().pause()
			fx.tweens.back().custom_step(0.10)
		await effect_sample(variant + "-shield-contact", viewport, fx, target)
		if "--captures" in args: await capture(variant + "-shield-contact")
		contact.kill()
		fx.cancel_preview()
		await process_frame
	await effect_sample("idle-after", viewport, fx, target)
	root.get_node("Music").play_track("", true)
	lab.console.queue_free()
	await process_frame
	lab._settings.hide()
	var stage := lab.stage
	stage.view_from(4)
	var view := stage.get_viewport() as SubViewport
	RenderingServer.viewport_set_measure_render_time(view.get_viewport_rid(), true)
	var cues: Array[StringName] = [&"emp", &"destruction"]
	if profile != null: cues.append_array([&"shield_overflow", &"ship_hull_repair", &"production", &"trap"])
	for cue in cues:
		for variant in (["default"] if profile != null else ["stage10", "default"]):
			stage.prepare_playback()
			var started := Time.get_ticks_usec()
			stage.play(cue, {"side": "enemy", "audio": false, "compact": compact, "variant": variant, "seconds": 1.1})
			if stage._motion != null:
				stage._motion.pause()
				stage._motion.custom_step(0.52 if cue == &"emp" else 0.21)
			elif profile == null:
				continue
			if profile != null:
				await RenderingServer.frame_post_draw
				profile.mark(String(cue) + "-first-frame", (Time.get_ticks_usec() - started) / 1000.0)
			await effect_sample("%s-%s" % [variant, cue], view, stage.effects, stage.ship_for("enemy"))
			if "--captures" in args: await capture_view(view, "%s-%s" % [variant, cue])
	stage.cancel()
	if "--captures" in args:
		lab._settings.show()
		lab._settings.current_tab = lab._settings.get_node("Combat VFX").get_index()
		lab._weapon_style.select(15)
		lab._preview()
		await capture("workbench")
	if profile != null:
		for frame in 20: await process_frame
		profile.mark("auditions-settled")
	lab._stage_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	lab.queue_free()
	for frame in 8: await process_frame
	if profile != null: profile.mark("combat-lab-retired")
	print("Expanded combat benchmark complete")
	quit(int(failed))


func effect_sample(label: String, viewport: SubViewport, fx: Node, target: Node3D) -> void:
	if profile == null:
		await sample(label, viewport, fx, target)
	else:
		await profile.frames(label, viewport, 96, 12, fx)


func _capture_contacts(board: Control, fx: Node, victim: Node3D) -> void:
	var hull := victim.get_node("Body/Hull") as Node3D
	var origin: Vector3 = Effects.ImportedVFX.muzzle_origin(board.cinematic_director.player, victim)
	var point := Effects.ImportedVFX.weapon_endpoint(origin, victim, false, true)
	var contact := {"point": hull.to_local(point), "direction": hull.global_basis.inverse() * (point - origin)}
	for id in Contacts:
		for variant in ["stage10", "default"]:
			var style := Catalog.styles[id] as Weapon.Style if variant == "default" else null
			fx._hit(victim, true, false, "enemy", false, contact, 14, style)
			for tween: Tween in fx.tweens:
				tween.pause()
				tween.custom_step(0.13)
			await capture("%s-%s-contact" % [variant, id])
			if variant == "default":
				for tween: Tween in fx.tweens:
					if tween.is_valid(): tween.custom_step(0.15)
				await capture("default-%s-fade" % id)
			fx.cancel_preview()
			await process_frame


func _reel(fx: Node) -> void:
	for id in Representative:
		var style := Catalog.styles[id] as Weapon.Style
		var intercept: bool = id in [&"laser_pulse", &"branch_lightning", &"shield_discharge", &"phase"]
		fx.preview_weapon("player", Effects.BEAM_SECONDS, false, true, {
			"style": style, "family": style.family, "preview_contact": true,
			"intercept": intercept, "hull_hit": not intercept, "magnitude": 14})
		await create_timer(0.92).timeout
		fx.cancel_preview()
		await create_timer(0.14).timeout
