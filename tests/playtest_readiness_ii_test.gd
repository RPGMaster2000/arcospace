extends SceneTree

const State = preload("res://scripts/expedition_state.gd")
const Save = preload("res://scripts/persistence/expedition_save.gd")
const Preferences = preload("res://scripts/ui/menu_preferences.gd")
const Rules = preload("res://encounters/expedition_rules.tres")
const Details = preload("res://scripts/ui/system_details.gd")
const Expedition = preload("res://scenes/expedition.tscn")
const Build = preload("res://scripts/build_profile.gd")

var failures := 0
var checks := 0


func _initialize() -> void:
	run.call_deferred()


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)


func settle() -> void:
	for frame in 8: await process_frame


# A normal scene shutdown must retire live viewport/audio work before freeing.
# The Mobile CI fixture twice reported all 289 assertions and then timed out
# during engine shutdown. Retire each expedition after its last assertion;
# no gameplay steps, timing waits or assertions are removed.
func retire_expedition(host: Node) -> void:
	root.get_node("Music").play_track("", true)
	root.get_node("Sfx").stop_all()
	host._prepare_departure()
	if is_instance_valid(host.star_map):
		host.star_map.set_active(false)
	host.process_mode = Node.PROCESS_MODE_DISABLED
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		await process_frame
		RenderingServer.force_sync()
	host.queue_free()
	await host.tree_exited
	await process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		await process_frame
		RenderingServer.force_sync()


func touch(index: int, point: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = point
	event.pressed = down
	root.push_input(event, true)


func drag(index: int, point: Vector2, relative: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = point
	event.relative = relative
	root.push_input(event, true)


func mouse(point: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.device = InputEvent.DEVICE_ID_EMULATION
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = point
	event.pressed = down
	root.push_input(event, true)


func run() -> void:
	root.size = Vector2i(1280, 720)
	Preferences.set_skip_cinematics(true)
	var host = Expedition.instantiate()
	host.persistence_enabled = false
	host.rules = Rules.duplicate()
	host.rules.debug_seed = 777
	root.add_child(host)
	var map = host.star_map
	check(map.markers.values().all(func(marker): return not marker.visible), "New map markers wait for first projection and eligibility check")
	await settle()
	check(map.markers.values().any(func(marker): return marker.visible), "Normal map presentation restores eligible markers")
	map.begin_introduction()
	check(map.markers.values().all(func(marker): return not marker.visible), "Introduction hides existing markers synchronously")
	map.finish_introduction()
	await verify_station(host)
	await verify_first_battle_help(host)
	await retire_expedition(host)
	await verify_milestone()
	await verify_starfront_ending()
	# Drain any menu/expedition audio that was restarted during the real
	# return-to-title and Continue sequence. Let both servers finish normally.
	root.get_node("Music").play_track("", true)
	root.get_node("Sfx").stop_all()
	await create_timer(0.15).timeout
	if DisplayServer.get_name() != "headless":
		for frame in 3:
			await RenderingServer.frame_post_draw
			await process_frame
		RenderingServer.force_sync()
	print("Playtest readiness II: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func verify_station(host: Node) -> void:
	var state: Resource = host.state
	state.hull = state.ship().hull_capacity - 10
	state.salvage = 6
	state.navigation_origin = state.SERVICE_INDEX
	host.map_destination = state.SERVICE_INDEX
	host.show_outpost()
	await create_timer(host.star_system_settings.camera_duration + 0.1).timeout
	var outpost = host.outpost_screen
	check(is_instance_valid(outpost), "Live map can open Trading Outpost")
	if not is_instance_valid(outpost): return
	outpost.select_service(0)
	await settle()
	check(not host._map_input_allowed() and not outpost.max_repair.disabled, "Repair confirmation owns map input and Max Repair is available")
	outpost.max_repair.pressed.emit()
	outpost.max_repair.pressed.emit()
	check(outpost.selector.value == 6 and state.salvage == 6 and state.hull == state.ship().hull_capacity - 10,
		"Max Repair selects the exact affordable amount without spending")
	check(outpost.note.text.contains("Cost 6") and not outpost.confirm_button.disabled, "Repair preview immediately shows the quoted price")
	var slider: Rect2 = outpost.selector.get_global_rect()
	var start := slider.position + Vector2(16, slider.size.y * 0.5)
	var outside := Vector2(72, 200)
	var map = host.star_map
	var camera_before: Transform3D = map.camera.transform
	var zoom_before: float = map.camera.zoom_target
	touch(0, start, true)
	mouse(start, true)
	drag(0, outside, outside - start)
	touch(1, outside + Vector2(180, 0), true)
	drag(1, outside + Vector2(260, 0), Vector2(80, 0))
	root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await create_timer(0.3).timeout
	check(not outpost.confirmation.shade.visible and host.view_kind == "poi", "Android Back closes repair confirmation before leaving the station")
	drag(0, outside + Vector2(60, 12), Vector2(60, 12))
	mouse(outside, false)
	touch(0, outside, false)
	touch(1, outside, false)
	check(map.camera.transform.is_equal_approx(camera_before) and is_equal_approx(map.camera.zoom_target, zoom_before)
		and state.travel_destination < 0 and state.salvage == 6, "UI drag and pinch cannot move the map or purchase, even after dismissal")
	outpost.select_service(0)
	state.salvage = 0
	await process_frame
	await process_frame
	check(outpost.max_repair.disabled and outpost.confirm_button.disabled, "Loss of affordability disables Max Repair and confirmation")
	state.hull = state.ship().hull_capacity
	state.salvage = 2
	await process_frame
	await process_frame
	check(outpost.max_repair.disabled and outpost.selector.max_value == 1, "Full Hull keeps existing plating without offering Max Repair")
	outpost.cancel_selection()
	host.show_system()
	await settle()


func verify_first_battle_help(host: Node) -> void:
	var target: int = host.state.defense.units[0].encounter
	host._inspect_marker(target)
	await settle()
	var help: Button = host.view.find_child("CombatBasics", true, false)
	check(is_instance_valid(help) and not help.disabled, "First enemy briefing offers optional combat guidance")
	if is_instance_valid(help):
		help.pressed.emit()
		var reference = help.get_parent()._overlay
		check(reference.shade.visible and reference.body.text.contains("Play Again") and reference.body.text.contains("Systems Failure"),
			"Combat basics explain turn exceptions and victory")
		root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
		await create_timer(0.3).timeout
		check(not reference.shade.visible and host.inspecting, "Back dismisses guidance without dismissing the enemy briefing")
	host._dismiss_inspection()
	host.state.battles_won = 1
	host._inspect_marker(target)
	check(host.view.find_child("CombatBasics", true, false) == null, "Later briefings keep only normal contextual help")
	host._dismiss_inspection()


func verify_milestone() -> void:
	var names := {}
	for seed in range(250):
		var name := State.WarzoneOperation.sector_name(seed, 2)
		names[name] = true
		check(name == State.WarzoneOperation.sector_name(seed, 2) and name != State.WarzoneOperation.sector_name(seed, 3),
			"Sector names are deterministic and adjacent stages differ")
	check(names.size() >= 40, "Warzone has a varied sector name pool")
	var state := State.new()
	state.start(0, Rules, 191)
	state.defense.complete = true
	check(state.generate_system() and state.is_warzone(), "Ordinary campaign reaches System 2")
	var codec := Save.new()
	codec.path = "user://playtest-ii-milestone.json"
	codec.clear_run()
	var stored := Save.encode(state)
	var resumed = codec.decode(stored, Rules)
	check(resumed != null and resumed.system_name == state.system_name, "Committed sector name survives save and resume")
	stored.system_name = "Vela Sector 2"
	var historical = codec.decode(stored, Rules)
	check(historical != null and historical.system_name == "Vela Sector 2", "Existing saves retain their old name")

	var operation = state.warzone
	# Commit interceptions directly, then exercise connected capture and the real consolidation timer.
	for fleet in operation.fleets:
		if fleet.side == "hostile" and operation.active(fleet):
			operation.player_victory(fleet.id)
	operation.reserve_launched[State.WarzoneOperation.Sector.HOSTILE_RESERVE] = true
	for round_index in operation.objectives.size():
		if operation.complete: break
		for index in operation.objectives.size():
			if operation.objectives[index].owner == "allied" or not operation._capture_connected(index, "allied"):
				continue
			var at: Vector3 = operation.objectives[index].position
			operation.advance(operation.player_capture_requirement(index, at) * 1000, at, at)
	if operation.final_command >= 0:
		var command: Vector3 = operation.objectives[operation.final_command].position
		operation.advance(operation.tuning.consolidation_seconds * 1000, command, command)
	check(operation.complete, "Connected captures and consolidation safely complete Warzone")
	state._sync_warzone()
	var balance: int = state.salvage
	var written := codec.save_run(state)
	var pending = codec.load_run().get("state")
	check(written and pending != null, "A completed Warzone can be saved before acknowledging the milestone")
	if pending == null: return
	var host = Expedition.instantiate()
	host.resume_data = {"state": pending, "battle": {}}
	host.save_store = codec
	host.star_system_settings = host.star_system_settings.duplicate()
	host.star_system_settings.introduction_duration = 0.05
	host.star_system_settings.camera_duration = 0.05
	host.star_system_settings.departure_duration = 0.05
	host.star_system_settings.departure_turn_duration = 0.05
	host.star_system_settings.white_fade_duration = 0.03
	root.add_child(host)
	await settle()
	check(host.playtest_milestone.shade.visible and pending.system_number == 2, "Resume presents the pending playtest milestone before FTL")
	check(host.star_map.visual_data.name == pending.system_name and Details.warzone_text(pending).contains(pending.system_name),
		"Map and status use the saved sector name")
	root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await settle()
	check(host.playtest_milestone.shade.visible and not pending.playtest_milestone_acknowledged, "Back cannot acknowledge the milestone")
	host.playtest_milestone.continue_button.pressed.emit()
	host.playtest_milestone.continue_button.pressed.emit()
	var committed = codec.load_run().get("state")
	check(committed != null and committed.system_number == 2 and committed.playtest_milestone_acknowledged
		and committed.salvage == balance, "Acknowledgement is saved before the FTL animation")
	await create_timer(0.85).timeout
	check(pending.playtest_milestone_acknowledged and not host.playtest_milestone.shade.visible and pending.system_number == 3,
		"Acknowledgement advances exactly once to System 3")
	var next = codec.load_run().get("state")
	var support: Dictionary = State.CampaignSupport.victory_package(pending.warzone_outcome, pending.rules.warzone_tuning)
	check(next != null and next.system_number == 3 and next.playtest_milestone_acknowledged
		and next.salvage == balance + support.salvage,
		"Milestone acknowledgement persists without changing Warzone rewards")
	await retire_expedition(host)
	codec.clear_run()


func verify_starfront_ending() -> void:
	var state := State.new()
	state.start(0, Rules, 191)
	state.defense.revealed = true
	for unit in state.defense.units:
		if not unit.mothership and state.defense.available(unit):
			state.defense.neutralize(unit.encounter)
	state.defense.neutralize(state.defense.mothership_index())
	for unit in state.defense.units:
		state.encounters[unit.encounter].completed = unit.status not in ["active", "reserve"]
	state._claim_evacuation()
	state._secure_defense()
	check(state.can_jump(), "Starfront ending requires the real secured objective")
	if not state.can_jump(): return
	var codec := Save.new()
	codec.path = "user://playtest-starfront-ending.json"
	codec.clear_run()
	Build.lock()
	var host = Expedition.instantiate()
	host.resume_data = {"state": state, "battle": {}}
	host.save_store = codec
	root.add_child(host)
	await settle()
	check(host._starfront_slice(), "Locked public build has the Starfront boundary")
	check(not host.playtest_milestone.shade.visible, "Secured system waits for the player's FTL action")
	var balance: int = state.salvage
	host._jump()
	host._jump()
	await create_timer(0.85).timeout
	check(state.system_number == 1 and state.starfront_playtest_complete, "Public FTL ends the slice without generating Warzone")
	check(host.playtest_milestone.shade.visible and host.playtest_milestone.body.text.contains("Thanks for testing Arcospace"),
		"FTL reveals the playtest ending")
	check(not host.playtest_milestone.continue_button.visible and not host._map_input_allowed(), "Ending has no campaign continuation or map input")
	check(state.salvage == balance, "Repeated FTL cannot grant duplicate rewards")
	var saved = codec.load_run().get("state")
	check(saved != null and saved.starfront_playtest_complete and saved.system_number == 1, "Ending survives the save codec")
	await retire_expedition(host)
	if saved != null:
		var restored = Expedition.instantiate()
		restored.resume_data = {"state": saved, "battle": {}}
		restored.save_store = codec
		root.add_child(restored)
		await settle()
		check(restored.playtest_milestone.shade.visible and restored.playtest_milestone.starfront_ending,
			"Continue restores the ending without replaying the warp")
		current_scene = restored
		await verify_ending_return(restored, balance)
	Build.unlock(Build.DEVELOPER_PIN)
	codec.clear_run()


func wait_for_switch(previous: int) -> bool:
	var deadline := Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < deadline:
		if not paused and is_instance_valid(current_scene) and current_scene.get_instance_id() != previous:
			return true
		await process_frame
	check(false, "Scene switch timed out at the public ending")
	return false


func verify_ending_return(ending, balance: int) -> void:
	var panel = ending.playtest_milestone
	check(panel.body.text.contains("Continue reopens") and panel.body.text.contains("New Game"),
		"Ending explains how to revisit results or play again")
	var previous: int = ending.get_instance_id()
	panel.save_quit_button.pressed.emit()
	panel.save_quit_button.pressed.emit()
	if not await wait_for_switch(previous): return
	var menu = current_scene
	menu.showcase.skip_cinematics = true
	menu.continue_fade_duration = 0.001
	menu.map_reveal_duration = 0.001
	menu.showcase._stop_tween()
	menu.showcase._finish_intro()
	menu._reveal_title_menu()
	await settle()
	check(menu.continue_button.text == "CONTINUE" and not menu.continue_button.disabled and menu.new_game_button.is_visible_in_tree(),
		"Return to Title preserves the save and offers a new expedition")
	previous = menu.get_instance_id()
	menu.continue_button.pressed.emit()
	menu.continue_button.pressed.emit()
	if not await wait_for_switch(previous): return
	var resumed = current_scene
	check(resumed.playtest_milestone.shade.visible and resumed.playtest_milestone.starfront_ending
		and resumed.state.starfront_playtest_complete and resumed.state.system_number == 1
		and resumed.state.salvage == balance and not resumed._map_input_allowed(),
		"Continue from title reopens the same summary without another reward")
	await retire_expedition(resumed)
