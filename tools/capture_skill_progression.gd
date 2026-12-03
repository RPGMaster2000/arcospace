extends SceneTree
## Native rendered capture of the actual expedition controls and battle scene.
const State = preload("res://scripts/expedition_state.gd")
const Preferences = preload("res://scripts/ui/menu_preferences.gd")
const OUTPUT := "res://docs/skill_progression_captures/"
var expedition: Control
var state: Resource
var failures := 0
var suffix := ""


func _initialize() -> void:
	call_deferred("_capture")


func _capture() -> void:
	if not OS.get_cmdline_user_args().is_empty():
		suffix = "-" + OS.get_cmdline_user_args()[0].validate_filename()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT))
	Preferences.set_skip_cinematics(true)
	_resize(Vector2i(1280, 720))
	expedition = preload("res://scenes/expedition.tscn").instantiate()
	expedition.persistence_enabled = false
	expedition.selected_ship = 1
	expedition.rules = expedition.rules.duplicate()
	expedition.rules.game_mode = "exploration"
	expedition.rules.warzone_campaign_enabled = false
	expedition.rules.debug_seed = 88115
	expedition.rules.log_rolls = false
	root.add_child(expedition)
	await process_frame
	state = expedition.state
	expedition._show_skill_grid()
	var grid = expedition.skill_grid
	await _shot("01-initial-overview")
	grid._select("orion")
	await _shot("02-locked-orion")
	grid._overview()
	grid._select("universal")
	await _shot("03-universal")
	grid._overview()
	state.grant_skill_points(14)
	grid._select("thunderbolt")
	for id in ["energy", "tactical_assessment", "crew", "reactive_payload", "rapid_deployment"]:
		grid._select("thunderbolt/" + id)
		grid._purchase("")
	await _shot("04-developed-thunderbolt")
	grid._select("thunderbolt/coordinated_assault")
	await _shot("05-card-node")
	grid._select("thunderbolt/reactive_payload")
	await _shot("06-passive-node")
	grid._overview()
	grid._choose_discipline()
	await _shot("07-discipline-selection")
	grid._select("orion")
	grid._unlock()
	await _shot("08-unlocked-orion")
	grid._overview()
	for dimensions in [Vector2i(686, 384), Vector2i(960, 540), Vector2i(1920, 1080), Vector2i(2560, 1080)]:
		_resize(dimensions)
		await _shot("overview-%dx%d" % [dimensions.x, dimensions.y])
	grid.dismiss()
	_resize(Vector2i(1280, 720))
	expedition._show_current_deck()
	var archive = expedition.current_deck_viewer
	archive._select(state.owned_cards()[0])
	await _shot("09-card-upgrades")
	archive.dismiss()
	state.salvage = 100
	if state.service.is_empty():
		state.service = {"kind": "service", "title": state.rules.trading_outpost.title, "poi": state.rules.trading_outpost}
	expedition.show_outpost()
	expedition._progression_station_service("shield", state.service_revision)
	await _shot("10-shield-preparation")
	expedition._show_arsenal("merchant")
	await _shot("11-seven-card-merchant")
	_resize(Vector2i(686, 384))
	await _shot("12-compact-merchant")
	_resize(Vector2i(1280, 720))
	expedition.card_management.dismiss(true)
	expedition._progression_station_service("random", state.service_revision)
	await _shot("13-random-arsenal")
	expedition.card_management.dismiss(true)
	state.choose_arsenal_card(state.arsenal.random_offers[0], state.service_revision)
	expedition.show_system()
	for index in state.encounters.size():
		if state.encounters[index].kind == "battle":
			expedition.start_battle(index, 35219)
			break
	await create_timer(2.0).timeout
	if is_instance_valid(expedition.battle):
		expedition.battle.hud.player_panel.set_open(true, true)
		await _shot("14-combat-effects")
	else:
		failures += 1
	expedition.queue_free()
	await process_frame
	var selection = preload("res://scenes/battle_setup.tscn").instantiate()
	selection.initial_settings = {"player_ship": 1}
	selection.save_store.path = "user://capture_skill_progression.json"
	root.add_child(selection)
	selection.showcase.advance()
	selection.showcase.advance()
	await create_timer(1.0).timeout
	await _shot("15-ship-selection")
	_resize(Vector2i(686, 384))
	await _shot("16-compact-ship-selection")
	selection.queue_free()
	await process_frame
	print("Skill progression visual capture: %d failures" % failures)
	quit(1 if failures else 0)


func _resize(dimensions: Vector2i) -> void:
	root.content_scale_size = dimensions
	root.size = dimensions


func _shot(id: String) -> void:
	await create_timer(0.35).timeout
	await RenderingServer.frame_post_draw
	var capture := root.get_texture().get_image()
	var filename := OUTPUT + id + suffix + ".webp"
	if capture == null or capture.save_webp(filename, true, 0.9) != OK:
		failures += 1
	else:
		print("%s %s" % [filename, capture.get_size()])
