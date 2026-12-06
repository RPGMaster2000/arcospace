extends SceneTree

const Battle = preload("res://scenes/board_3d.tscn")
const Preferences = preload("res://scripts/ui/menu_preferences.gd")
const Build = preload("res://scripts/build_profile.gd")
const Lab = preload("res://scripts/ui/combat_presentation_lab.gd")
var failures := 0
var checks := 0


func _initialize() -> void:
	run.call_deferred()


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)


func run() -> void:
	Preferences.set_battle_vfx(true)
	var board := Battle.instantiate()
	root.add_child(board)
	board.enemy_timer.stop()
	await process_frame
	var effects = board.battle_effects
	var events: Array = []
	effects.feedback_started.connect(func(kind, side, amount): events.append([kind, side, amount]))
	check(effects.feedback_profile.envelope(&"hull_hit", 80, false) > effects.feedback_profile.envelope(&"hull_hit", 4, false),
		"Larger impacts increase the cosmetic envelope")
	check(effects.feedback_profile.envelope(&"hull_hit", 80, true) < effects.feedback_profile.envelope(&"hull_hit", 80, false),
		"Reduced motion shrinks the cosmetic envelope")
	var before: Dictionary = board._both_states()
	var running: int = effects.jobs
	effects.reduced_override = 1
	effects.present_feedback(&"shield_restore", "enemy", 8, false)
	effects.present_feedback(&"repair", "player", 2, false)
	check(events == [[&"shield_restore", "enemy", 8], [&"repair", "player", 2]], "Both ships receive their own feedback")
	check(board._both_states() == before and effects.jobs == running, "Cosmetics cannot mutate state or lock the action")
	check(effects.cosmetic_cues.size() >= 2, "Compatible effects overlap")
	for i in 30: effects.present_feedback(&"materials", "player", i, false)
	check(effects.cosmetic_cues.size() == effects.feedback_profile.maximum_cues, "Active geometry is bounded")
	Preferences.set_battle_vfx(false)
	check(effects.cosmetic_cues.is_empty(), "Turning VFX off releases cosmetic cues")
	Preferences.set_battle_vfx(true)
	events.clear()
	var shot: Tween = effects._play_direct_damage("enemy")
	check(events.has([&"charge", "enemy", 1]) and not events.has([&"discharge", "enemy", 1]), "Charge precedes discharge")
	await shot.finished
	check(events.has([&"discharge", "enemy", 1]) and board._both_states() == before, "Discharge leaves authoritative combat unchanged")
	events.clear()
	shot = effects._play_direct_damage("player", effects.BEAM_SECONDS, true)
	await shot.finished
	check(events.has([&"plasma", "player", 5]) and not events.has([&"discharge", "player", 1]), "Piercing projectile uses a distinct cue")
	var reserve: Label = board.player_materials_label
	effects._count(reserve, 11, 25)
	await process_frame
	effects._count(reserve, 25, 30)
	board.player_materials = 31
	board.refresh_display()
	if effects.busy: await effects.finished
	check(reserve.text == "31", "Overlapping counters settle at the latest authoritative number")
	board.free()

	root.size = Vector2i(686, 384)
	Build.lock()
	var lab := Lab.new()
	root.add_child(lab)
	await process_frame
	check(not is_instance_valid(lab), "Presentation lab is gated by development profile")
	Build.unlock(Build.DEVELOPER_PIN)
	lab = Lab.new()
	root.add_child(lab)
	await process_frame
	for i in 3: await process_frame
	check(root.get_visible_rect().encloses(lab.replay.get_global_rect())
		and root.get_visible_rect().encloses(lab.back.get_global_rect()), "Lab controls remain reachable in compact landscape")
	lab.audio.button_pressed = false
	lab.side_picker.select(1)
	lab.reduced.button_pressed = true
	lab._combined()
	check(lab.effects.preview_vfx and lab.effects.reduced_override == 1, "The real lab forwards preview settings")
	lab._preview()
	check(lab.effects.cosmetic_cues.size() <= 1, "Replay cancels earlier preview visuals")
	if DisplayServer.get_name() != "headless" and "--captures" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		var folder := "res://.godot/testlogs"
		DirAccess.make_dir_recursive_absolute(folder)
		root.get_texture().get_image().save_webp(folder + "/combat-lab-" + RenderingServer.get_current_rendering_method() + ".webp", false, 0.80)
	lab._close()
	await process_frame
	check(not is_instance_valid(lab), "Closing the lab frees its preview and stage")
	print("Combat feedback: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
