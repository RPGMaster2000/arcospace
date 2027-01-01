extends SceneTree
## Real title, travel, briefing, six authored card actions, receipt and progression.
const PROFILE = preload("res://scripts/tutorial/tutorial_profile.gd")
const PREFS = preload("res://scripts/ui/menu_preferences.gd")
const COMBAT = preload("res://scripts/tutorial/guided_battle.gd")
const SAVE = preload("res://scripts/persistence/expedition_save.gd")
const MENU = preload("res://scenes/battle_setup.tscn")
const GUIDE = preload("res://scripts/tutorial/expedition_tutorial.gd")
const OUTPUTS := [Vector2i(686, 384), Vector2i(960, 540), Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1080)]

var checks := 0
var failures := 0
var interactions := 0
var started_at := 0
var store := SAVE.new()
var host: Control
var photos := false
var alternate_tactical := false


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	photos = "--captures" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless"
	PROFILE.initialize()
	check(not PROFILE.skipped() and not PROFILE.fleet_unlocked(), "Fresh profile enables tutorials and starts with Endeavour")
	check(PREFS.card_interaction() == PREFS.CardInteraction.DIRECT_PLAY, "Fresh installation defaults to Direct Play")
	PREFS.set_card_interaction(PREFS.CardInteraction.TACTICAL_SELECTION)
	PREFS._card_interaction = -1
	check(PREFS.card_interaction() == PREFS.CardInteraction.TACTICAL_SELECTION, "An explicitly saved Tactical Selection preference survives reload")
	alternate_tactical = "--tactical" in OS.get_cmdline_user_args()
	PREFS.set_card_interaction(PREFS.CardInteraction.TACTICAL_SELECTION if alternate_tactical else PREFS.CardInteraction.DIRECT_PLAY)
	PREFS.set_skip_cinematics(true)
	PREFS.set_ui_motion(0)
	PREFS.set_battle_vfx(false)
	root.size = Vector2i(1280, 720)
	var menu = await open_menu()
	check(not menu.start_button.disabled, "Endeavour is available")
	await click(menu.next_ship)
	check(menu.start_button.disabled and menu.get_node("Selection/Information/Margin/Scroll/Column/Identity/Name").text.contains("LOCKED"),
		"Other ships stay visible and identify their restriction")
	await capture("01-locked-fleet")
	menu.settings_button.menu.skip_tutorials.set_pressed(true)
	check(PROFILE.skipped() and not menu.start_button.disabled, "The Settings checkbox unlocks selection immediately")
	menu.settings_button.menu.skip_tutorials.set_pressed(false)
	await click(menu.previous_ship)
	started_at = Time.get_ticks_msec()
	var menu_id: int = menu.get_instance_id()
	await click(menu.start_button)
	# The real input must be accepted within the ordinary interaction budget.
	# Once the loading cover appears, measure cold construction separately:
	# software Mobile can spend over 25s preparing the first 3D viewport.
	if not await wait_for(func():
		var launch_menu = instance_from_id(menu_id)
		return (is_instance_valid(launch_menu) and launch_menu.has_node("SceneLoadingCover")) or (current_scene != null and current_scene.get_instance_id() != menu_id), "New expedition begins covered loading"):
		finish()
		return
	print("Guided launch accepted at %dms" % (Time.get_ticks_msec() - started_at))
	if not await wait_for(func(): return not get_tree_paused() and current_scene.get_instance_id() != menu_id, "New expedition launches", 60000 if DisplayServer.get_name() != "headless" else 25000):
		print("Guided launch still blocked after %dms (scene %s, paused %s)" % [Time.get_ticks_msec() - started_at, current_scene.name if current_scene != null else "none", paused])
		finish()
		return
	print("Guided destination ready at %dms" % (Time.get_ticks_msec() - started_at))
	host = current_scene
	if not await opening(): finish(); return
	if not await battle(): finish(); return
	if not await progression(): finish(); return
	check(PROFILE.opening_complete() and host.state.battles_won == 1, "Opening completion persists without an extra victory")
	check(not PROFILE.fleet_unlocked(), "Completing the opening lesson does not unlock the fleet early")
	PROFILE.unlock_fleet()
	check(SAVE.new().decode(SAVE.encode(host.state)).guided.step == "free", "Expedition codec retains independent tutorial progress")
	var saved := ConfigFile.new()
	check(saved.load(PROFILE.PATH) == OK and saved.get_value("profile", "fleet_unlocked", false), "Fleet availability persists across sessions")
	print("Guided journey input time %.1fs, %d deliberate interactions" % [(Time.get_ticks_msec() - started_at) / 1000.0, interactions])
	host.queue_free()
	await process_frame
	finish()


func open_menu() -> Control:
	var menu := MENU.instantiate()
	menu.save_store = store
	root.add_child(menu)
	current_scene = menu
	menu.showcase.skip_cinematics = true
	menu.continue_fade_duration = 0.001
	menu.map_reveal_duration = 0.001
	menu.white_fade_duration = 0.001
	menu.showcase._stop_tween()
	menu.showcase._finish_intro()
	menu.showcase.advance()
	await wait_for(func(): return menu.showcase.phase == menu.showcase.Phase.SHIP_SELECTION, "Title enters the drydock")
	check(not menu.showcase.prompt.visible and is_zero_approx(menu.showcase.logo.modulate.a), "Title clears before ship selection")
	for frame in 6: await process_frame
	return menu


func opening() -> bool:
	var guide = host.tutorial
	for step in ["welcome", "mission", "ship", "hostiles", "homeworld", "poi"]:
		if not await hint("opening." + step): return false
		if step == "mission":
			check(guide.focus.resolve("map.mission") == host.screen.overview_hud.objective_panel, "Mission highlights the current Starfront objective panel")
			check(guide.focus._content.get_child(0).text.contains("mothership") and guide.focus._content.get_child(0).text.contains("remaining threats"), "The mission explains the visible mothership and remaining threats together")
		await capture("map-" + step)
		if step == "ship":
			for output in OUTPUTS:
				root.size = output
				for frame in 3: await process_frame
				check(root.get_visible_rect().encloses(guide.focus._panel.get_global_rect()), "Guide fits shipping output %s" % output)
				await capture("ship-%d" % output.x)
			root.size = Vector2i(1280, 720)
		if step in ["welcome", "ship"]:
			guide.focus._actions.get_child(0).grab_focus()
			await accept()
		else: await click(guide.focus._actions.get_child(0))
	if not await hint("opening.intercept"): return false
	var target: int = host.state.guided.encounter
	check(target >= 0 and not guide.permits_travel(-3), "Only the intended opening route is permitted")
	await capture("first-contact")
	var marker: Control = guide.focus.resolve(&"map.intercept")
	interactions += 2
	for pressed in [true, false, true, false]:
		var contact := InputEventScreenTouch.new()
		contact.position = marker.get_global_rect().get_center()
		contact.pressed = pressed
		root.push_input(contact, true)
	if not await hint("opening.briefing"): return false
	check(host.state.defense.contact == target, "Real travel establishes contact")
	check(guide.focus.allowed.is_empty(), "Briefing lesson restricts interaction to its own actions")
	var briefing_copy: String = guide.focus._content.get_child(0).text
	check(briefing_copy.contains("enemy") and briefing_copy.contains("Hull") and briefing_copy.contains("Shields") and not briefing_copy.contains("Compare the two ships"),
		"Restricted briefing describes visible enemy information rather than asking for an unavailable comparison")
	for dimensions in [Vector2i(804, 360), Vector2i(1280, 720), Vector2i(2560, 1080)]:
		root.size = dimensions
		for frame in 3: await process_frame
		check(root.get_visible_rect().encloses(guide.focus._panel.get_global_rect()), "Briefing lesson fits output %s" % dimensions)
		await capture("briefing-%dx%d" % [dimensions.x, dimensions.y])
	root.size = Vector2i(1280, 720)
	await capture("tactical-briefing")
	await click(guide.focus._actions.get_child(0))
	if not await hint("opening.enter"): return false
	await click(guide.focus.resolve(&"map.enter"))
	return await wait_for(func(): return is_instance_valid(host.battle), "The ordinary combat entry action opens a real battle")


func battle() -> bool:
	var board: Control = host.battle
	var guide = host.tutorial
	for step in GUIDE.BATTLE_INTRO:
		if not await hint("opening." + step): return false
		await capture("combat-" + step)
		await click(guide.focus._actions.get_child(0))
	check(board.hand.cards == COMBAT.PLAYER_HAND, "Battle starts with the authored six cards")
	var initial_hull: int = board.player_hull
	var before: Dictionary
	for slot in 6:
		if not await hint("opening.card.%d" % slot): return false
		before = board.ship_snapshot("player")
		var card_rng: int = board.hand.rng.state
		if slot == 2: check(board.player_hull < initial_hull, "The enemy dealt real Hull damage before the repair lesson")
		if slot == 4: check(before.crew < COMBAT.PLAYER_HAND[4].cost, "Discard lesson presents an unaffordable card")
		await capture("lesson-%d" % slot)
		if alternate_tactical:
			await click(guide.focus.resolve(&"combat.card"))
			if not await wait_for(func(): return board.card_focus.selected_slot == slot, "Explicit Tactical Selection opens the normal descriptor"):
				return false
			check(board.ship_snapshot("player") == before and board.hand.rng.state == card_rng, "Selection neither pays nor draws")
			var action: Button = board.card_focus.focus._actions.get_child(0)
			check(not action.disabled, "The guided tactical action remains legal")
			await click(action)
		else:
			if slot == 0:
				# Normal hold is optional, uses the ordinary preview and inspection,
				# and must not spend resources or draw a replacement.
				var source: Control = guide.focus.resolve(&"combat.card")
				var point: Vector2 = source.get_global_rect().get_center()
				mouse_edge(point, true)
				await create_timer(source.presentation_settings.hold_duration + 0.1).timeout
				mouse_edge(point, false)
				check(board.hud.tactical.source == source and not board.card_focus.focus.active, "Optional hold uses the normal Direct Play preview, not a forced tactical descriptor")
				check(board.ship_snapshot("player") == before and board.hand.rng.state == card_rng, "Holding is read-only")
				if board.hud.tactical.source != source: return false
				await wait_for(func(): return not board.hud.tactical.inspect.disabled, "Native Inspect button is accessible")
				await click(board.hud.tactical.inspect)
				var inspector: Node = root.get_node_or_null("CardInspection")
				check(is_instance_valid(inspector) and inspector.is_open(), "The optional full inspection is accessible during the guided battle")
				if not is_instance_valid(inspector) or not inspector.is_open(): return false
				check(board.ship_snapshot("player") == before and board.hand.rng.state == card_rng, "Inspection is read-only")
				await click(inspector.close_button)
				await wait_for(func(): return not inspector.is_open(), "Inspection closes")
				# Native outside dismissal returns to the authored target.
				mouse_edge(Vector2(640, 200), true)
				mouse_edge(Vector2(640, 200), false)
				await create_timer(0.35).timeout
				if not await hint("opening.card.0"): return false
			elif slot == 4:
				var discard: Control = guide.focus.resolve(&"combat.discard")
				check(is_instance_valid(discard) and discard.is_visible_in_tree(), "Guidance points to the ordinary discard mode control")
				if not is_instance_valid(discard): return false
				await click(discard)
				if not await wait_for(func(): return board.discard_mode and guide.focus.allowed.has("combat.card"), "Discard mode exposes the actual guided card"): return false
			var card: Control = guide.focus.resolve(&"combat.card")
			check(is_instance_valid(card) and not card.disabled, "Guided card tap is legal in the active mode")
			await click(card)
			check(not board.card_focus.focus.active, "Direct Play does not open a confirmation descriptor")
		if not await wait_for(func(): return board.card_input_ready() and board.hand.cards[slot] == COMBAT.PLAYER_REFILLS[slot],
				"Resolved action refills the authored slot"): return false
		match slot:
			0:
				check(board.enemy_shields == 0 and board.enemy_hull == 4, "Laser Burst breaks enemy Shields and reaches Hull")
				print("First meaningful combat action %.1fs" % ((Time.get_ticks_msec() - started_at) / 1000.0))
				if not await resume_battle(): return false
				board = host.battle
				guide = host.tutorial
			2: check(board.player_hull > before.hull, "Repair restores real lost Hull")
			3: check(board.player_reactor == before.reactor + 1 and board.player_energy == before.energy - 8 + board.player_reactor,
				"Production change applies on the next normal income")
			4: check(board.player_crew == before.crew + 3 + board.player_quarters, "Ordinary discard gives its real refund")
			5: check(board.turn_number == 6 and board.player_energy == before.energy + 3,
				"Play Again adds no normal turn income")
	if not await hint("opening.finish"): return false
	await click(guide.focus._actions.get_child(0))
	await click(board.get_node(board.card_slots[1]))
	if alternate_tactical:
		if not await wait_for(func(): return board.card_focus.selected_slot == 1, "Tactical finishing decision remains available"): return false
		await click(board.card_focus.focus._actions.get_child(0))
	if not await hint("opening.rewards_salvage"): return false
	check(board.winner == "player" and board.result_cause == "hull" and host.state.battles_won == 1,
		"Ordinary card resolution commits one Hull victory")
	check(not host.state.card_equipped(COMBAT.PLAYER_REFILLS[1].identity_key()), "Temporary instructional cards never enter the equipped deck")
	print("First victory %.1fs" % ((Time.get_ticks_msec() - started_at) / 1000.0))
	await capture("victory-receipt")
	return true


func resume_battle() -> bool:
	var board: Control = host.battle
	var snapshot: Dictionary = board._both_states()
	var cards: Array = board.hand.cards.duplicate()
	var rng_state: int = board.hand.rng.state
	var old_host_id := host.get_instance_id()
	check(host._save_and_quit(), "Saving a settled tutorial turn uses ordinary Save & Quit")
	if not await wait_for(func(): return current_scene != null and current_scene.get_instance_id() != old_host_id,
			"Save & Quit returns to the title"):
		return false
	var menu: Control = current_scene
	menu.showcase.skip_cinematics = true
	menu.continue_fade_duration = 0.001
	menu.map_reveal_duration = 0.001
	menu.showcase._stop_tween()
	menu.showcase._finish_intro()
	menu.showcase.advance()
	await wait_for(func(): return menu.showcase.phase == menu.showcase.Phase.SHIP_SELECTION, "Title enters the drydock")
	check(not menu.showcase.prompt.visible and is_zero_approx(menu.showcase.logo.modulate.a), "Title clears before ship selection")
	var menu_id := menu.get_instance_id()
	await click(menu.start_button)
	if not await wait_for(func(): return not get_tree_paused() and current_scene.get_instance_id() != menu_id,
			"Continue resumes the saved opening battle"):
		return false
	host = current_scene
	if not await hint("opening.card.1"): return false
	board = host.battle
	check(board._both_states() == snapshot and board.hand.cards == cards and board.hand.rng.state == rng_state,
		"Resume preserves committed Hull, reserves, the curated replacement and the RNG checkpoint")
	return true


func progression() -> bool:
	var guide = host.tutorial
	for step in ["rewards_salvage", "rewards_skills", "rewards_hull"]:
		if not await hint("opening." + step): return false
		await click(guide.focus._actions.get_child(0))
	if not await hint("opening.develop"): return false
	var develop_action: Button = guide.focus.resolve(&"receipt.develop")
	check(is_instance_valid(develop_action) and guide.focus._content.get_child(0).text.contains(develop_action.text),
		"Development lesson names the actual highlighted action")
	await click(guide.focus.resolve(&"receipt.develop"))
	if not await hint("opening.skill_open"): return false
	await capture("skills-overview")
	await click(guide.focus._actions.get_child(0))
	if not await hint("opening.skill_region"): return false
	await click(guide.focus.resolve(&"skills.region"))
	if not await hint("opening.skill_node"): return false
	await click(guide.focus.resolve(&"skills.node"))
	if not await hint("opening.skill_buy"): return false
	await capture("skills-first-node")
	var sp: int = host.state.skills.unspent
	await click(guide.focus.resolve(&"skills.purchase"))
	if not await hint("opening.skill_done"): return false
	check(host.state.skills.unspent == sp - 1 and host.state.skills.upgrades == 1, "The normal purchase charges 1 SP and grants one card upgrade")
	print("First skill purchase %.1fs" % ((Time.get_ticks_msec() - started_at) / 1000.0))
	await click(guide.focus.resolve(&"command_center.archive"))
	if not await hint("opening.upgrade"): return false
	await click(guide.focus.resolve(&"archive.card"))
	if not await wait_for(func(): return guide.focus.allowed.has("archive.purchase"), "Laser Burst opens the upgrade action"):
		return false
	await capture("archive-upgrade")
	await click(guide.focus.resolve(&"archive.purchase"))
	if not await hint("opening.upgrade_done"): return false
	check(host.state.skills.upgrades == 0 and host.state.upgraded_cards[GUIDE.FIRST_CARD].upgrade_level == 1,
		"The normal Archive purchase commits just one upgrade")
	print("First card upgrade %.1fs" % ((Time.get_ticks_msec() - started_at) / 1000.0))
	if not await wait_for(func(): return not host.command_center.archive.workspace.active, "The committed upgrade automatically returns to the collection"): return false
	if not await wait_for(func(): return guide.focus.allowed.has("archive.return"), "The guide points back to the expedition"): return false
	await click(guide.focus.resolve(&"archive.return"))
	if not await hint("opening.ready"): return false
	await capture("independent-exploration")
	await click(guide.focus._actions.get_child(0))
	return await wait_for(func(): return guide.step() == "free", "The opening releases normal exploration")


func get_tree_paused() -> bool:
	return paused or current_scene == null


func click(control: Control) -> void:
	for frame in 3: await process_frame
	if not is_instance_valid(control):
		check(false, "Guided control exists before a native input")
		return
	interactions += 1
	var point := control.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	root.push_input(motion, true)
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.global_position = point
		event.position = point
		event.pressed = pressed
		root.push_input(event, true)
		await process_frame


func mouse_edge(point: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = point
	event.global_position = point
	event.pressed = down
	root.push_input(event, true)


func accept() -> void:
	interactions += 1
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = KEY_ENTER
		event.pressed = pressed
		root.push_input(event)
		await process_frame


func hint(id: String) -> bool:
	var ready := await wait_for(func(): return host.tutorial.focus.active and host.tutorial.lesson == id,
		"Lesson " + id)
	if not ready: return false
	var original := root.size
	var sizes := [original]
	if DisplayServer.get_name() == "headless" or id in ["opening.turns", "opening.protection", "opening.hand"]:
		sizes = [Vector2i(804, 360), Vector2i(1608, 720), original]
	for size in sizes:
		root.size = size
		for frame in 4: await process_frame
		var focus = host.tutorial.focus
		var panel: Rect2 = focus._panel.get_global_rect()
		var safe: Rect2 = root.get_visible_rect()
		check(safe.grow(0.5).encloses(panel), "%s tutorial fits viewport %s" % [id, size])
		var anchors: Array = focus.targets.duplicate()
		anchors.append_array(focus.allowed)
		for key in anchors:
			if key == "skills.canvas": continue # Whole interactive canvas, not a discrete control.
			var bounds: Rect2 = focus.bounds_for(key)
			if not bounds.has_area() or bounds.intersection(safe).get_area() > safe.get_area() * 0.6: continue
			check(not panel.intersects(bounds), "%s %s panel overlaps highlighted target %s: %s vs %s" % [id, size, key, panel, bounds])
		if id in ["opening.turns", "opening.protection", "opening.hand"]:
			check(not focus._scroll.get_v_scroll_bar().visible, "%s short instruction is fully readable at %s" % [id, size])
			for button in focus._actions.get_children():
				check(panel.grow(0.5).encloses(button.get_global_rect()), "%s action %s stays inside panel" % [id, button.text])
		if size == Vector2i(1608, 720) and id in ["opening.turns", "opening.protection", "opening.hand"]:
			await capture("ftue-" + id.trim_prefix("opening.") + "-ultrawide", true)
	root.size = original
	for frame in 3: await process_frame
	return true


func wait_for(predicate: Callable, message: String, timeout_ms := 25000) -> bool:
	var deadline := Time.get_ticks_msec() + timeout_ms
	while not predicate.call() and Time.get_ticks_msec() < deadline: await process_frame
	var ok: bool = predicate.call()
	if not ok and is_instance_valid(host):
		print("Blocked at step %s, view %s, focus %s" % [host.tutorial.step(), host.view_kind, host.tutorial.lesson])
	check(ok, message)
	return ok


func capture(name: String, force := false) -> void:
	if DisplayServer.get_name() == "headless" or not (photos or force): return
	await RenderingServer.frame_post_draw
	var path := "res://.godot/testlogs/guided-expedition"
	DirAccess.make_dir_recursive_absolute(path)
	root.get_texture().get_image().save_webp("%s/%s-%s.webp" % [path, name, RenderingServer.get_current_rendering_method()], true, 0.86)


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func finish() -> void:
	print("Guided expedition: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
