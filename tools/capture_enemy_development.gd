extends SceneTree
## Native expedition UI and battle renderer. Reports image sizes and exercise failures.
const State = preload("res://scripts/expedition_state.gd")
const Preferences = preload("res://scripts/ui/menu_preferences.gd")
const Drive = preload("res://scripts/combat/resource_overdrive.gd")
var output := "res://docs/enemy_development_captures/"
var failures := 0
var host: Control
var state: Resource
var battle: Control


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty(): output = args[0].trim_suffix("/") + "/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output))
	Preferences.set_skip_cinematics(true)
	Preferences.set_battle_vfx(true)
	_resize(Vector2i(1280, 720))
	host = preload("res://scenes/expedition.tscn").instantiate()
	host.persistence_enabled = false
	host.selected_ship = 4
	host.use_star_map = false
	host.rules = host.rules.duplicate()
	host.rules.game_mode = "exploration"
	host.rules.warzone_campaign_enabled = false
	host.rules.log_rolls = false
	host.rules.debug_seed = 15011
	root.add_child(host)
	await process_frame
	state = host.state
	state.ftl_access = true
	state._award_system_completion()
	host.show_system()
	await _shot("01-major-boon")
	var reactor: Button = _find_button(host.view, "Reactor")
	if reactor == null:
		push_error("Missing native Reactor selection")
		quit(1)
		return
	reactor.pressed.emit()
	await _shot("02-reactor-selected")
	var confirm: Button = _find_button(host.view, "Permanently Link Reactor")
	if confirm == null:
		push_error("Missing confirmation")
		quit(1)
		return
	confirm.pressed.emit()
	state.generate_system()
	state.ftl_access = true
	state.generate_system()
	host.show_system()
	var index: int = state.encounters.find_custom(func(entry):
		return entry.kind == "battle" and not entry.enemy_development.passives.is_empty())
	if index < 0:
		push_error("No developed encounter found")
		quit(1)
		return
	state.encounters[index].modifier = 0
	host.show_battle_preview(index)
	await _shot("03-doctrine-briefing")
	host.start_battle(index, 88231)
	battle = host.battle
	if battle == null:
		push_error("Could not start developed battle")
		quit(1)
		return
	battle.interface_motion.finish_boot()
	await create_timer(1.0).timeout
	battle.player_energy = 110
	battle.player_hull = 32
	battle.enemy_hull_capacity = 90
	battle.enemy_hull = 90
	battle.refresh_display()
	battle.hud.enemy_panel.handle.pressed.emit()
	await _shot("04-enemy-passives")
	battle.hud.close_panels()
	battle.hud.player_panel.handle.pressed.emit()
	await _shot("05-overdrive-ready")
	var modes: PopupMenu = battle.overdrive_button.get_popup()
	modes.popup(Rect2i(Vector2i(battle.overdrive_button.global_position + Vector2(0, 40)), Vector2i(320, 0)))
	await _shot("05b-overdrive-modes")
	modes.hide()
	for dimensions in [Vector2i(686, 384), Vector2i(960, 540), Vector2i(1920, 1080), Vector2i(2560, 1080)]:
		_resize(dimensions)
		await _shot("combat-%dx%d" % [dimensions.x, dimensions.y])
	_resize(Vector2i(1280, 720))
	battle.enemy_timer.wait_time = 30.0
	var developed: Resource = battle.enemy_hand.card_pool.filter(func(card): return card.upgrade_level > 0).front()
	var card_motion: Node = battle.get_node("CardMotion")
	var shown: Resource = battle._card_preview(developed, "enemy")
	card_motion.animate_action(shown, null, "enemy", false, func(): await _shot("06-developed-card", 0.0))
	await create_timer(1.3).timeout
	if not battle.activate_overdrive(Drive.Mode.ATTACK, "energy"):
		push_error("Attack activation failed")
		failures += 1
	await _shot("07-charging")
	battle.enemy_timer.stop()
	battle._finish_turn("enemy")
	for frame in 160:
		if is_instance_valid(battle.battle_effects.active_beam): break
		await process_frame
	await _shot("08-offensive-release", 0.02)
	for frame in 250:
		if not battle.resolving_card: break
		await process_frame
	battle.hud.player_panel.handle.pressed.emit()
	await _shot("09-cooldown")
	battle.hud.close_panels()
	battle.major_overdrive.cooldown = 0
	battle.player_energy = 90
	if not battle.activate_overdrive(Drive.Mode.SHIELDS, "energy"):
		push_error("Defensive activation failed")
		failures += 1
	await create_timer(0.7).timeout
	battle.enemy_timer.stop()
	await battle._finish_turn("enemy")
	await _shot("10-defensive-release", 0.02)
	host.queue_free()
	await process_frame
	print("Enemy development visual capture: %d failures" % failures)
	quit(1 if failures > 0 else 0)


func _find_button(owner: Node, caption: String) -> Button:
	for control in owner.find_children("*", "Button", true, false):
		if caption in control.text:
			return control
		for label in control.find_children("*", "Label", true, false):
			if label.text == caption: return control
	return null


func _resize(dimensions: Vector2i) -> void:
	root.content_scale_size = dimensions
	root.size = dimensions


func _shot(id: String, delay := 0.35) -> void:
	if delay > 0: await create_timer(delay).timeout
	await RenderingServer.frame_post_draw
	var capture := root.get_texture().get_image()
	var path := output + id + ".webp"
	if capture == null or capture.save_webp(path, true, 0.90) != OK:
		failures += 1
	else:
		print("%s %s" % [path, capture.get_size()])
