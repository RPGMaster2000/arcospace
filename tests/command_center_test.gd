extends SceneTree
## Staged expedition fixture. Captures contain shipping controls, models and authored cards.
const Host = preload("res://scenes/expedition.tscn")
const Save = preload("res://scripts/persistence/expedition_save.gd")
const State = preload("res://scripts/expedition_state.gd")
const Prefs = preload("res://scripts/ui/menu_preferences.gd")
const Profile = preload("res://scripts/tutorial/tutorial_profile.gd")
const DIR := "res://.godot/testlogs/command-center/"
var photos := false
var movie := false
var failures := 0
var checks := 0
var host: Control


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func shot(id: String) -> void:
	for frame in (28 if movie else (10 if photos else 4)): await process_frame
	if photos:
		if id == "02-endeavour" or id.ends_with("-status"):
			var center = host.command_center
			print("Layout ",id," ",center.body.size," / ",center.status.size," bay ",center.status.bay.size," selector ",center.status.selector.get_global_rect())
		await RenderingServer.frame_post_draw
		var capture := root.get_texture().get_image()
		check(capture.save_webp(DIR + id + ".webp", true, 0.9) == OK, "Save " + id)


func run() -> void:
	photos = "--captures" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless"
	movie = "--tour" in OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	Prefs.set_skip_cinematics(true)
	Prefs.set_ui_motion(1 if movie or photos else 0)
	Profile.skip(true)
	root.size = Vector2i(1280,720)
	host = Host.instantiate()
	host.persistence_enabled = false
	host.rules = host.rules.duplicate(true)
	host.rules.game_mode = "exploration"
	host.rules.warzone_campaign_enabled = false
	host.rules.debug_seed = 88115
	host.rules.log_rolls = false
	host.selected_ship = 0
	root.add_child(host)
	host.start_expedition(State.SkillProgress.GRID)
	var state: Resource = host.state
	state.grant_skill_points(4)
	host.show_system()
	await shot("01-map")
	var center = host.command_center
	var initial := Save.encode(state)
	host.screen.skill_button.pressed.emit()
	check(center.shade.visible and center.active == 0, "One map entry opens Ship Status")
	if not center.shade.visible:
		finish()
		return
	var status = center.status
	var grid = center.grid
	var archive = center.archive
	check(status.bay.model.scene_file_path == state.ship().model_scene.resource_path, "Current model")
	check(status.data.setup.player_state.hull == state.hull and status.data.setup.player_state.hull_capacity == state.hull_capacity(), "Persistent hull and capacity")
	await shot("02-endeavour")
	var drag := InputEventScreenDrag.new()
	drag.relative = Vector2(49, 0)
	status.bay._gui_input(drag)
	check(not status.bay.spin, "Simulated touch rotates the preview")
	status.inspect("reactor")
	await shot("03-reactor")
	center.tabs[1].pressed.emit()
	check(status.bay.viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED, "Hidden preview stops rendering")
	await shot("04-disciplines")
	check(Save.encode(state) == initial, "Opening, inspecting and switching preserve the expedition snapshot")
	var resumed: Resource = Save.new().decode(JSON.parse_string(JSON.stringify(initial)), host.rules)
	check(resumed != null and resumed.skills.unspent == state.skills.unspent, "Resume preserves progression after inspecting the ship")
	grid._select("endeavour")
	grid._select("endeavour/materials")
	await shot("05-node")
	var before: int = state.skills.unspent
	grid.details.get_node("PurchaseNode").pressed.emit()
	grid._purchase("")
	check(state.skills.unspent == before - 1 and state.skills.upgrades == 1, "Single committed purchase")
	await shot("06-purchase")
	grid.canvas.magnify(1.2, grid.canvas.size/2)
	grid.canvas.pan += Vector2(12, -6)
	var pan: Vector2 = grid.canvas.pan
	var zoom: float = grid.canvas.zoom
	var target := ""
	for node in State.SkillGraph.nodes().values():
		if node.region != "endeavour" or node.effect == "start": continue
		var route: Array = grid.connecting_route(node.id)
		if route.size() >= 4:
			target = node.id
			grid._select(target)
			grid.canvas.route.assign(route)
			break
	check(not target.is_empty(), "Distant legal route")
	await shot("07-route")
	center.select_tab(0)
	status.inspect("synthesizer")
	check(status.data.setup.player_state.materials == state.ship().materials + state.skill_bonuses().get("materials",0), "Status reflects purchase")
	await shot("08-developed")
	center.select_tab(1)
	check(grid.selected_id == target and grid.canvas.pan == pan and grid.canvas.zoom == zoom, "Graph viewport retained")
	center.tabs[2].pressed.emit()
	await shot("09-collection")
	if movie:
		for index in 3:
			archive.gallery.grid.get_child(index).pressed.emit()
			await shot("browse-card")
	var card = state.owned_cards().filter(func(c): return c.identity_key().ends_with("12_laser_burst.tres")).front()
	archive.keyword.text = "laser"
	archive.family_filter.select(2)
	archive.collection_filter.select(3)
	archive._show_collection()
	check(not archive.gallery.cards.is_empty() and archive.gallery.cards.all(func(c): return c.family == "energy" and state.card_equipped(c.identity_key()) and "laser" in c.card_name.to_lower()), "Combined scope, name and family")
	archive.inspect_owned(card.identity_key())
	await shot("10-comparison")
	archive.upgrade_button.pressed.emit()
	check(archive.current_card.identity_key() == card.identity_key() and archive.current_card.upgrade_level == 1, "Upgrade keeps selection")
	await shot("11-upgraded")
	check(archive.gallery.grid.get_children().any(func(portrait):
		return portrait.card_data.identity_key() == card.identity_key() and portrait.rendering != null),
		"Restoring scroll after a purchase materializes the upgraded card")
	for id in State.SkillGraph.Catalog.MERCHANT:
		state._deck.grant(State.SkillGraph.cards()[id], state.ship(), state.rules)
	archive._show_collection()
	for item in state.owned_cards():
		if item.effects.has("conditional"):
			archive._select(item)
			await shot("12-conditional")
			break
	var incoming: Array = state.owned_cards().filter(func(c): return not state.card_equipped(c.identity_key()))
	if not incoming.is_empty():
		archive._select(incoming.front())
		check(archive.swap_list.selected == 0 and archive.equip_button.disabled, "Full deck requires an explicit identity")
		archive.swap_list.select(1)
		archive._swap_selected(1)
		check(archive.outgoing_face != null and archive.outgoing_face.card_data.signature_ship < 0, "Eligible outgoing face shown beside incoming")
		archive.cancel_swap.pressed.emit()
		check(archive.current_card == incoming.front() and not archive.swap_list.visible, "Cancellation keeps incoming selection")
		archive._equip()
		archive.swap_list.select(1)
		archive._swap_selected(1)
		await shot("13-replacement")
		archive._equip()
		check(state.card_equipped(incoming.front().identity_key()), "Explicit swap")
		await shot("14-swapped")
	var selected: String = archive.current_card.identity_key()
	var timings: Array[int] = []
	for i in 30:
		var start := Time.get_ticks_usec()
		center.select_tab(i % 3)
		timings.append(Time.get_ticks_usec() - start)
	timings.sort()
	print("30 tab dispatches (CPU usec) median=", timings[15], " maximum=", timings.back(),
		" renderer=", RenderingServer.get_current_rendering_method())
	check(archive.current_card.identity_key() == selected, "Rapid switching retains the selected card")
	center.select_tab(0)
	state.arsenal.shields = 7
	state.pending_penalties["crew"] = -2
	state.boons.award(1)
	state.boons.assign_resource(state.MajorBoons.OVERDRIVE,"energy")
	status.present(state)
	status.inspect("preparations")
	check(state.arsenal.shields == 7 and status.data.setup.player_state.shields == state.starting_value(state.ship(),"shields") + 7, "Preparation preview is read-only")
	await shot("15-preparations")
	status.inspect("boons")
	check(status.readout.text.contains("Energy") and status.readout.text.contains("45"), "Real boon link and authored cost")
	await shot("16-boon")
	var cloned: Resource = Save.new().decode(JSON.parse_string(JSON.stringify(Save.encode(state))), host.rules)
	if cloned == null:
		# Compare the live preview to a legal encounter in a fresh fixture with the same preparation.
		cloned = State.new()
		cloned.start(0, host.rules, 88115, {}, State.SkillProgress.GRID)
		cloned.grant_skill_points(4)
		check(cloned.purchase_skill("endeavour/materials"), "Detached fixture has the same committed skill")
		cloned.arsenal.shields = state.arsenal.shields
		cloned.pending_penalties = state.pending_penalties.duplicate()
	if cloned != null:
		var battles: Array = cloned.encounters.filter(func(encounter): return encounter.kind == "battle")
		var entry = cloned.prepare_battle(cloned.encounters.find(battles.front()))
		for key in state.RESOURCES + state.PRODUCTION + ["hull", "shields", "hull_capacity"]:
			check(entry.player_state.get(key) == status.data.setup.player_state.get(key), "Battle entry parity for " + key)

	center.return_button.pressed.emit()
	for i in (18 if movie else 2): await process_frame
	center.dismiss()
	check(not center.shade.visible and host.screen.skill_button.has_focus(), "Return restores map focus")
	await shot("17-return")
	if not movie:
		host.phase = host.Phase.TRAVELING
		host._open_command_center(2)
		check(not center.shade.visible, "Travel blocks opening")
		host.phase = host.Phase.OVERVIEW
		for i in State.Ships.PLAYERS.size():
			state.player_ship = i
			host._open_command_center(0)
			check(status.bay.profile == state.ship(), "Registered ship %d" % i)
			if i in [1,3]: await shot(state.ship().ship_name)
			center.dismiss()
		state.player_ship = 0
		host._open_command_center(0)
		for size in [Vector2i(686,384), Vector2i(960,540), Vector2i(1280,720), Vector2i(1920,1080), Vector2i(2560,1080)]:
			root.size = size
			for i in 3:
				center.select_tab(i)
				if i == 0: status.inspect("hull")
				if i == 1 and grid.region.is_empty(): grid._select("endeavour")
				if i == 2: archive.inspect_owned(card.identity_key())
				await shot("%dx%d-%s" % [size.x,size.y,["status","engineering","archive"][i]])
				check(center.body.get_global_rect().encloses(center.status.selector.get_global_rect()) if i == 0 else center.return_button.is_visible_in_tree(), "Reachable controls at %s" % size)
		center.dismiss()
	finish()


func finish() -> void:
	host.queue_free()
	print("Command Center: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
