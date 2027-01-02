extends SceneTree
const WindowWait = preload("window_transition_wait.gd")
# Exercise the shipped entry scene and its real Start transition, including packed exports.
const Build = preload("res://scripts/build_profile.gd")
const Ships = preload("res://scripts/ships/ship_library.gd")
const State = preload("res://scripts/expedition_state.gd")
const Rules = preload("res://encounters/expedition_rules.tres")
const Contact = preload("fixtures/expedition_contact.gd")
var failures: int = 0
var checks: int = 0


func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)


func _initialize() -> void:
	call_deferred("run")


func settle() -> void:
	for frame in range(8):
		await process_frame


func preview_has_ship(viewport: SubViewport) -> bool:
	if DisplayServer.get_name() == "headless":
		return true
	await RenderingServer.frame_post_draw
	var image: Image = viewport.get_texture().get_image()
	if image == null or image.is_empty():
		return false
	var bright: int = 0
	for y in range(0, image.get_height(), 4):
		for x in range(0, image.get_width(), 4):
			var color: Color = image.get_pixel(x, y)
			if maxf(color.r, maxf(color.g, color.b)) > 0.25:
				bright += 1
	return bright >= 20


# Real swept strategic movement can intercept a different hostile first. The
# startup smoke test needs an actual eligible battle, not a particular enemy.
# Keep the requested-target fixture strict for callers that require that unit.
func opening_contact(state: Resource, requested: int) -> int:
	if Contact.reach(state, requested): return requested
	if not state.is_defense(): return -1
	var actual: int = state.defense.contact
	if actual < 0 or actual >= state.encounters.size(): return -1
	if state.encounters[actual].kind != "battle" or not state.can_engage(actual): return -1
	return actual


func crossing_contact_regression() -> void:
	var state := State.new()
	state.start(2, Rules, 190244942142896, {}, State.SkillProgress.GRID)
	# Exported packs can generate a different exact opening layout. Arrange
	# two real active attackers on one swept path in either build profile.
	var attackers: Array = state.defense.units.filter(func(unit):
		return not unit.mothership and state.defense.available(unit))
	check(attackers.size() >= 2, "Opening crossing fixture has two active enemies")
	if attackers.size() < 2: return
	var target: Dictionary = attackers[0]
	var crossing: Dictionary = attackers[1]
	var player: Vector3 = State.Defense.point(state.navigation.position)
	var range_to_contact: float = state.defense.tuning.interception_radius
	var direction: Vector3 = (target.position - player).normalized()
	check(player.distance_to(target.position) > range_to_contact + 2.0,
		"Requested enemy starts beyond crossing contact")
	crossing.position = player + direction * (range_to_contact + 0.2)
	crossing.route_origin = crossing.position
	var requested: int = target.encounter
	var expected: int = crossing.encounter
	check(not state.can_engage(requested) and not state.can_engage(expected),
		"Both remote opening enemies remain ineligible")
	var actual := opening_contact(state, requested)
	check(actual == expected and state.defense.contact == actual and state.can_engage(actual),
		"Opening smoke test follows the real first swept battle contact")
	check(not state.can_engage(requested), "Blocked requested target remains ineligible after crossing")


func run() -> void:
	# This suite covers the ordinary expedition entry point for every ship.
	preload("res://scripts/tutorial/tutorial_profile.gd").skip(true)
	if "--verify-pack" in OS.get_cmdline_user_args():
		check(not FileAccess.file_exists("res://tests/startup_flow_test.gd.remap")
			and not FileAccess.file_exists("res://tools/capture_developer_workbench.gd.remap"),
			"Release packs exclude regression and capture scripts")
		check(FileAccess.file_exists("res://assets/fonts/ui/tactical/Exo_2/OFL.txt")
			and FileAccess.file_exists("res://third_party/fertile_soil_shield/ATTRIBUTION.md")
			and FileAccess.file_exists("res://third_party/combat_vfx/binbun/BeamFX/license.txt")
			and FileAccess.file_exists("res://third_party/lucide/LICENSE.txt"),
			"Release packs include current font and asset attribution")
	var verify_continue := "--verify-continue" in OS.get_cmdline_user_args()
	root.size = Vector2i(1280, 720)
	crossing_contact_regression()
	for index in range(Ships.PLAYERS.size()):
		var store = preload("res://scripts/persistence/expedition_save.gd").new()
		store.path = "user://test_startup_run.json"
		store.clear_run()
		var menu = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
		menu.save_store = store
		root.add_child(menu)
		current_scene = menu
		await settle()
		if "--playtest" in OS.get_cmdline_user_args():
			check(not Build.developer_tools() and not menu.settings_button.menu.main_menu_button.visible,
				"Playtest entry hides Developer Testing")
			check(menu.settings_button.menu.build_label.text == "Build " + Build.identification(),
				"Build identifier survives export")
		menu._select(index)
		await settle()
		menu.showcase.skip_cinematics = true
		menu.continue_fade_duration = 0.001
		menu.white_fade_duration = 0.001
		menu.map_reveal_duration = 0.001
		menu.showcase._stop_tween()
		menu.showcase._finish_intro()
		menu._reveal_title_menu()
		menu.new_game_button.pressed.emit()
		await menu.showcase.selection_ready
		await settle()
		var viewport: SubViewport = menu.get_node("World/Viewport")
		check(menu.showcase.models.size() == 6, "Preview contains camera, lighting and model")
		check(await preview_has_ship(viewport), "Preview has visible ship pixels: " + Ships.PLAYERS[index].ship_name)
		menu.start_button.pressed.emit()
		if not await WindowWait.scene_ready(self, "expedition.tscn"):
			check(false, "Start reaches the ready expedition")
			quit(1)
			return
		var expedition = current_scene
		check(expedition != menu and expedition.state != null, "Start reaches the expedition")
		if expedition == menu or expedition.state == null:
			quit(1)
			return
		check(expedition.state.player_ship == index, "Selection survives the real Start transition")
		check(expedition.state.hull == Ships.PLAYERS[index].hull_capacity, "Fresh expedition has full Hull")
		check(expedition.state.hull > 0 and expedition.view_kind != "defeat", "Fresh expedition is alive")
		var encounter: int = -1
		for slot in range(expedition.state.encounters.size()):
			if expedition.state.encounters[slot].kind == "battle":
				encounter = slot
				break
		check(encounter >= 0, "A battle is available in the generated system")
		if encounter >= 0:
			if expedition.state.is_defense():
				expedition.start_battle(encounter)
				check(not is_instance_valid(expedition.battle), "Remote defense battle is rejected before contact")
			var actual := opening_contact(expedition.state, encounter)
			check(actual >= 0 and expedition.state.can_engage(actual), "Movement establishes eligible battle contact (seed %d, ship %d)" % [expedition.state.seed_used, index])
			if actual >= 0: expedition.start_battle(actual)
			var board = expedition.battle
			check(is_instance_valid(board), "Actual expedition battle is instantiated")
			if is_instance_valid(board):
				board.enemy_timer.stop()
				check(board.player_hull > 0 and board.winner.is_empty(), "Battle starts alive with no terminal result")
				check(board.player_ship_data == Ships.PLAYERS[index], "Battle retains the selected profile")
				check(board.hand.cards.size() == 6, "Battle deals six cards")
				var model = board.get_node("BattleView/Viewport/Battlefield/PlayerShip")
				check(model.get_node("Body/Hull").mesh != null, "Battle player mesh exists")
		expedition.queue_free()
		await settle()
		if verify_continue and index == 0:
			var resume = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
			resume.save_store = store
			root.add_child(resume)
			current_scene = resume
			await settle()
			resume.showcase.skip_cinematics = true
			resume.continue_fade_duration = 0.001
			resume.map_reveal_duration = 0.001
			resume.showcase._stop_tween()
			resume.showcase._finish_intro()
			resume._reveal_title_menu()
			check(resume.continue_button.text == "CONTINUE" and not resume.continue_button.disabled and resume.continue_button.is_visible_in_tree(), "Packed export detects the saved expedition directly on the title")
			resume.continue_button.pressed.emit()
			if not await WindowWait.scene_ready(self, "expedition.tscn"):
				check(false, "Packed Continue reaches the ready expedition")
				quit(1)
				return
			var resumed = current_scene
			check(resumed != resume and resumed.state.player_ship == index, "Packed export continues the saved ship")
			resumed.queue_free()
			await settle()
	print("Startup flow: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
