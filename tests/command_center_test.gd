extends SceneTree
## Staged expedition fixture. Captures contain shipping controls, models and authored cards.
const Host = preload("res://scenes/expedition.tscn")
const Save = preload("res://scripts/persistence/expedition_save.gd")
const State = preload("res://scripts/expedition_state.gd")
const Prefs = preload("res://scripts/ui/menu_preferences.gd")
const Motion = preload("res://scripts/ui/holographic/motion.gd")
const Grid = preload("res://scripts/ui/skill_grid_canvas.gd")
const Graph = preload("res://scripts/expedition/skill_graph.gd")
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
			print("Layout ",id," ",center.body.size," / ",center.status.size," bay ",center.status.bay.size," selector ",center.status.internal_tabs.get_global_rect())
		await RenderingServer.frame_post_draw
		var capture := root.get_texture().get_image()
		check(capture.save_webp(DIR + id + ".webp", false, 0.86) == OK, "Save " + id)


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
	var body_font := host.get_theme_default_font() as FontVariation
	check(body_font != null and body_font.base_font.get_font_name() == "Exo 2",
		"Ordinary controls inherit the bundled runtime font")
	check(center.tabs[0].get_theme_font("font") == preload("res://assets/fonts/ui/display_font.tres"),
		"Command Center tabs use their display typeface")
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
	status.inspect("resources")
	await shot("status-resources")
	status.inspect("effects")
	await shot("status-effects")
	status.inspect("overview")
	var drag := InputEventScreenDrag.new()
	drag.relative = Vector2(49, 0)
	status.bay._gui_input(drag)
	check(not status.bay.spin, "Simulated touch rotates the preview")
	check(status.producers.size() == 3 and status.values.reactor[0].text == str(status.data.setup.player_state.energy),
		"Combined resource table uses the battle-entry snapshot")
	status.producers.reactor.pressed.emit()
	check(status.readout.text == "Unmodified" and not status.source_table.visible, "No repeated base row for an unmodified Reactor")
	await shot("03-reactor")
	center.tabs[1].pressed.emit()
	check(status.bay.viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED, "Hidden preview stops rendering")
	await shot("04-disciplines")
	check(Save.encode(state) == initial, "Opening, inspecting and switching preserve the expedition snapshot")
	var resumed: Resource = Save.new().decode(JSON.parse_string(JSON.stringify(initial)), host.rules)
	check(resumed != null and resumed.skills.unspent == state.skills.unspent, "Resume preserves progression after inspecting the ship")
	grid._select("endeavour")
	await shot("fresh-network")
	var graph := Graph.nodes()
	var first_node: Dictionary = graph["endeavour/materials"]
	check(Grid.node_state(state, graph["endeavour/start"], graph) == Grid.NodeState.START
		and Grid.node_state(state, first_node, graph) == Grid.NodeState.AVAILABLE, "Free start and available purchase have different states")
	check(Grid.node_state(state, graph["thunderbolt/start"], graph) == Grid.NodeState.DORMANT, "Locked discipline remains dormant")
	grid._select("endeavour/materials")
	await shot("05-node")
	if photos: await capture_lesson("skill_buy", "guided-purchase")
	var before: int = state.skills.unspent
	grid.details.get_node("PurchaseNode").pressed.emit()
	grid._purchase("")
	check(state.skills.unspent == before - 1 and state.skills.upgrades == 1, "Single committed purchase")
	check(Grid.node_state(state, first_node, graph) == Grid.NodeState.PURCHASED, "Purchase changes the selected node to energized")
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
	check(Grid.node_state(state, graph[target], graph) == Grid.NodeState.DORMANT
		and grid.canvas.choice == target and grid.canvas.route.size() >= 4, "Route and selection preserve unavailable state")
	await shot("07-route")
	center.select_tab(0)
	status.inspect("synthesizer")
	check(status.data.setup.player_state.materials == state.ship().materials + state.skill_bonuses().get("materials",0), "Status reflects purchase")
	await shot("08-developed")
	center.select_tab(1)
	check(grid.selected_id == target and grid.canvas.pan == pan and grid.canvas.zoom == zoom, "Graph viewport retained")
	center.tabs[2].pressed.emit()
	await shot("09-collection")
	check(archive.gallery.cards.size() == state.player_pool().size(), "Equipped scope starts with the active deck")
	var gallery_class = preload("res://scripts/ui/card_gallery.gd")
	check(archive.effect_buttons.size() == 6 and archive.effect_buttons.all(func(button): return button.is_visible_in_tree() and button.icon != null), "Effect categories always have visible icon controls")
	for index in range(1, archive.effect_buttons.size()):
		archive.effect_buttons[index].pressed.emit()
		var category: String = archive.EFFECT_FILTERS[index]
		var expected: Array = state.player_pool().filter(func(item): return gallery_class.matches(item, category))
		check(archive.gallery.cards.size() == expected.size() and archive.gallery.cards.all(func(item): return item in expected), "Quick filter " + category)
		check(archive.effect_buttons[index].button_pressed, "Selected category is highlighted")
		archive.effect_buttons[index].pressed.emit()
		check(archive.effect_buttons[0].button_pressed and archive.gallery.cards.size() == state.player_pool().size(), "Repeated category clears to All")
	check(gallery_class.matches(preload("res://cards/34_sabotage_commandos.tres"), "Attack")
		and gallery_class.matches(preload("res://cards/34_sabotage_commandos.tres"), "Production"), "Hybrid sabotage is both Attack and Production")
	check(gallery_class.matches(preload("res://cards/65_scientific_breakthrough.tres"), "Attack")
		and gallery_class.matches(preload("res://cards/65_scientific_breakthrough.tres"), "Utility"), "Filtered draws are Utility as well as Attack")
	archive.search_button.pressed.emit()
	check(archive.workspace.active and archive.focus_mode_name == "search" and archive.keyword.is_visible_in_tree()
		and archive.keyword.has_focus(), "Search opens a focused floating field")
	archive.keyword.text = "laser"
	archive.keyword.text_changed.emit("laser")
	check(not archive.gallery.cards.is_empty() and archive.gallery.cards.all(func(item): return ("laser" in (item.card_name + " " + item.description + " " + " ".join(item.mechanical_tags)).to_lower())), "Search updates gallery live")
	await shot("floating-search")
	archive.close_workspace()
	check(not archive.workspace.active and archive.keyword.text == "laser" and archive.search_button.button_pressed, "Dismissal preserves the active search")
	archive.search_button.pressed.emit()
	archive.search_clear.pressed.emit()
	check(archive.keyword.text.is_empty() and archive.gallery.cards.size() == state.player_pool().size(), "Clear restores the current scope")
	archive.close_workspace()
	archive.sort_button.pressed.emit()
	check(archive.workspace.active and archive.focus_mode_name == "sort" and archive.sort_buttons.size() == 6, "Dedicated sort menu opens")
	archive.sort_buttons[5].pressed.emit()
	check(archive.gallery.sort_mode == 5 and archive.gallery.visible_cards.front().cost >= archive.gallery.visible_cards.back().cost, "Descending cost sort")
	archive.close_workspace()
	archive.sort_button.pressed.emit()
	archive.sort_buttons[0].pressed.emit()
	archive.close_workspace()
	archive._toggle_filters()
	await shot("floating-filters")
	archive.close_workspace()
	if movie:
		for index in 3:
			archive.gallery.grid.get_child(index).pressed.emit()
			await shot("browse-card")
	var card = state.owned_cards().filter(func(c): return c.identity_key().ends_with("12_laser_burst.tres")).front()
	archive.keyword.text = "laser"
	archive.family_filter.select(2)
	archive.equipped_only = true
	archive._show_collection()
	check(not archive.gallery.cards.is_empty() and archive.gallery.cards.all(func(c): return c.family == "energy" and state.card_equipped(c.identity_key()) and "laser" in c.card_name.to_lower()), "Combined scope, name and family")
	archive.inspect_owned(card.identity_key())
	check(archive.effect_text.text.contains("6 → 8") and archive.effect_text.text.contains("3 → 4"),
		"Comparison shows both values and retains Shield conditions on the upgrade")
	if Motion.duration(0.20) > 0.0: await create_timer(0.25).timeout
	await shot("10-comparison")
	check(archive.workspace._foreground.card_data == card and archive.workspace._comparison.card_data.effects == card.with_upgrade(1).effects,
		"Current face and exact next upgrade are shown side by side before purchase")
	check(archive.workspace._comparison.position.x > archive.workspace._foreground.position.x
		and archive.workspace._comparison.scale.is_equal_approx(archive.workspace._foreground.scale),
		"Both card faces use the same presentation scale, upgraded face on the right")
	check(archive.workspace._comparison.get_node("DescriptionLabel").offset_bottom < archive.workspace._comparison.get_node("UpgradeRole").position.y,
		"Next-stage footer does not cover card effects")
	if photos: await capture_lesson("upgrade", "guided-upgrade")
	var previous_motion: int = Prefs.ui_motion()
	Prefs.set_ui_motion(1)
	var upgrades_before: int = state.skills.upgrades
	archive.upgrade_button.pressed.emit()
	archive.upgrade_button.pressed.emit()
	check(state.skills.upgrades == upgrades_before - 1, "Repeated confirmation cannot spend a second entitlement")
	check(archive.current_card.identity_key() == card.identity_key() and archive.current_card.upgrade_level == 1, "Upgrade keeps selection")
	check(archive.upgrade_returning and archive.workspace.active, "Reward motion keeps an input barrier over the archive")
	await shot("11-upgraded")
	await wait_archive_return(archive)
	check(not archive.workspace.active and archive.upgrade_receipt.visible and archive.upgrade_receipt.text.contains("upgraded to +1"),
		"Successful purchase returns automatically to the collection with a receipt")
	Prefs.set_ui_motion(previous_motion)
	check(archive.gallery.grid.get_children().any(func(portrait):
		return portrait.card_data.identity_key() == card.identity_key() and portrait.rendering != null),
		"Restoring scroll after a purchase materializes the upgraded card")
	for portrait in archive.gallery.grid.get_children():
		if portrait.rendering == null: continue
		var face: Control = portrait.rendering
		check(face._compact_finish and face.material == null and not face.get_node("DiscardButton").visible
			and face.get_node("DescriptionLabel").offset_bottom < portrait.badge.position.y,
			"Archive uses the flat tactical face with a reserved metadata footer")
		break
	for id in State.SkillGraph.Catalog.MERCHANT:
		state._deck.grant(State.SkillGraph.cards()[id], state.ship(), state.rules)
	archive.close_workspace()
	archive.keyword.clear()
	archive.family_filter.select(0)
	archive._change_scope(false)
	check(archive.gallery.cards.size() == state.owned_cards().size(), "All Owned includes only committed owned identities")
	archive.gallery.sort_mode = 4
	archive.gallery.sorting.select(4)
	archive.gallery.rebuild()
	check(archive.gallery.visible_cards.front().identity_key() == state.acquired_cards.back().identity_key(),
		"Latest Acquired uses the persistent order, newest first")
	await shot("all-owned")
	archive.scope_buttons[2].pressed.emit()
	var unequipped: Array = state.owned_cards().filter(func(c): return not state.card_equipped(c.identity_key()))
	check(archive.gallery.cards.size() == unequipped.size() and archive.gallery.cards.all(func(c): return not state.card_equipped(c.identity_key())), "Unequipped scope excludes every equipped identity")
	check(archive.scope_buttons[2].button_pressed and not archive.scope_buttons[0].button_pressed and not archive.scope_buttons[1].button_pressed, "Exactly one ownership scope is selected")
	archive._change_scope(false)
	check(archive.gallery.cards.size() == state.owned_cards().size(), "All Owned restores complete collection after Unequipped")
	var persisted: Resource = Save.new().decode(JSON.parse_string(JSON.stringify(Save.encode(state))), host.rules)
	check(persisted != null and persisted.acquired_cards == state.acquired_cards,
		"Acquisition chronology is preserved by the existing save format")
	var next_upgrade: String = ""
	for node in graph.values():
		if node.region == "endeavour" and state.skills.accessible(node, graph) and state.purchase_skill(node.id):
			next_upgrade = node.id
			break
	check(not next_upgrade.is_empty(), "A second legal Engineering purchase grants an upgrade")
	archive.inspect_owned(card.identity_key())
	archive.upgrade_button.pressed.emit()
	check(archive.current_card.upgrade_level == 2 and archive.effect_text.text.contains("››  +2   ·   CURRENT"),
		"The authored final stage is current after a second upgrade")
	await shot("archive-stage-two")
	await wait_archive_return(archive)
	check(not archive.workspace.active and archive.upgrade_receipt.text.contains("upgraded to +2"), "Final-stage purchase also returns to collection")
	check(archive.gallery.visible_cards.any(func(item): return item.identity_key() == card.identity_key()),
		"The upgraded identity stays in the owned collection")
	archive.close_workspace()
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
	check(status.data.stat("shields").adjustments.any(func(source): return source.temporary and source.amount == 7),
		"Shield Preparation is attributed to the next battle")
	status.inspect("effects")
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
				if i == 0: status.inspect("resources")
				if i == 1 and grid.region.is_empty(): grid._select("endeavour")
				if i == 2: archive.close_workspace()
				var caption := "%dx%d-%s" % [size.x,size.y,["status","engineering","archive"][i]]
				await shot(caption)
				var result := dimensions(center, caption)
				check(center.body.get_global_rect().encloses(center.status.internal_tabs.get_global_rect()) if i == 0 else center.return_button.is_visible_in_tree(), "Reachable controls at %s" % size)
				if size.x == 686:
					check(result.content_height >= 384.0 * 0.80 and result.back_height >= 39.9, "Compact content reclaims height and keeps the 40 px input target")
					if i == 0: check(center.body.get_global_rect().encloses(status.reserve_table.get_global_rect()), "Three resource rows without scrolling")
					if i == 2: check(result.complete_cards >= archive.gallery.grid.columns, "First complete card row fits on compact output")
		center.select_tab(2)
		var other: Resource = state.owned_cards().filter(func(item): return item.identity_key() != card.identity_key() and item.upgrade_level < mini(item.max_upgrades,item.upgrade_effects.size())).front()
		for node in graph.values():
			if node.region == "endeavour" and state.skills.accessible(node, graph) and state.purchase_skill(node.id): break
		var points_before: int = state.skills.upgrades
		check(points_before > 0, "A new entitlement is available for a different card")
		for output in [Vector2i(686, 384), Vector2i(1608, 720), Vector2i(2560, 1080)]:
			root.size = output
			archive.inspect_owned(other.identity_key())
			if Motion.duration(0.20) > 0.0: await create_timer(0.25).timeout
			await shot("comparison-%dx%d" % [output.x, output.y])
			var left: Rect2 = archive.workspace._foreground.get_global_rect()
			var right: Rect2 = archive.workspace._comparison.get_global_rect()
			var panel: Rect2 = archive.workspace._panel.get_global_rect()
			check(not left.intersects(right) and not right.intersects(panel) and archive.workspace._root.get_global_rect().encloses(left.merge(right).merge(panel)),
				"Comparison faces and controls remain separate and contained at %s" % output)
			check(archive.upgrade_button.is_visible_in_tree() and not archive.upgrade_button.disabled and panel.encloses(archive.upgrade_button.get_global_rect()),
				"Purchase action is available and contained at %s" % output)
			archive.close_workspace()
			check(state.skills.upgrades == points_before and not archive.workspace.active, "Dismissal does not spend an upgrade")
		# Use the actual gallery tap and preserve the filters when buying a different card.
		archive.keyword.text = other.card_name.to_lower()
		archive._show_collection()
		await shot("next-card-filtered")
		var tile: Control = archive.gallery.grid.get_children().filter(func(item): return item.card_data.identity_key() == other.identity_key()).front()
		tile.pressed.emit()
		check(archive.workspace.active and archive.workspace._comparison.card_data.identity_key() == other.identity_key(), "Another card needs only one gallery tap to compare")
		archive.upgrade_button.pressed.emit()
		await wait_archive_return(archive)
		check(not archive.workspace.active and state.skills.upgrades == points_before - 1
			and archive.keyword.text == other.card_name.to_lower() and archive.current_card.upgrade_level == other.upgrade_level + 1,
			"Upgrading a different card preserves the filter and returns without extra taps")
		await states_and_sources(center, state)
		if photos:
			Prefs.set_ui_motion(1)
			center.select_tab(2)
			archive._toggle_filters()
			await shot("686x384-filters")
			archive.close_workspace()
			archive.inspect_owned(card.identity_key())
			await shot("686x384-inspection")
		center.dismiss()
		await verify_command_motion(center)
	finish()


func verify_command_motion(center: CanvasLayer) -> void:
	Prefs.set_ui_motion(1)
	Prefs.set_skip_cinematics(false)
	var before := Save.encode(host.state)
	host._open_command_center(0)
	check(center.shade.visible and center.active == 0, "Motion test opens the actual Command Center")
	if not center.shade.visible: return
	var scan = center.shade.get_node_or_null(Motion.ScreenReveal.NODE_NAME)
	check(is_instance_valid(scan) and scan.visible, "Command Center owns a shared opening scan")
	if is_instance_valid(scan) and scan.visible:
		# Advance the real tween to the old completion time without depending
		# on wall-clock FPS. It must still be opening at half speed.
		scan.animation.custom_step(Motion.ScreenReveal.MAJOR_OPEN + 0.02)
		check(scan.visible and scan.progress < 1.0, "Command Center reveal is slower than the ordinary major opening")
		if is_instance_valid(scan.animation): scan.animation.custom_step(1.0)
		check(not scan.visible, "The slower opening completes")
	if is_instance_valid(center.activation_tween): center.activation_tween.custom_step(2.0)
	center.select_tab(1)
	var old: Tween = center.activation_tween
	var departing: Array = center.activation_parts.duplicate()
	check(old != null and old.is_valid() and departing.has(center.grid.canvas) and departing.has(center.grid.sidebar),
		"Engineering tab flickers the live grid and sidebar")
	check(center.grid.canvas.is_processing() and center.grid.canvas.get_node("GraphScanlines").visible,
		"Opening actual Engineering starts its independent decorative scan")
	center.archive_initialized = false
	center.select_tab(2)
	check(not old.is_valid() and departing.all(func(part): return part.modulate.a == 1.0),
		"Rapid tab switching cancels the previous flicker and restores its opacity")
	check(not center.grid.canvas.is_processing() and not center.grid.canvas.get_node("GraphScanlines").visible,
		"Switching to Tactical Archive stops Engineering's ambient processing")
	var archive_scan = center.archive.shade.get_node_or_null(Motion.ScreenReveal.NODE_NAME)
	check(archive_scan == null or not archive_scan.visible, "Embedded archive does not mount a second full-duration scan")
	check(center.activation_parts.has(center.archive.gallery) and center.activation_parts.has(center.archive.toolbar),
		"Archive flicker covers cards and filter tools")
	var animated: Array = center.activation_parts.duplicate()
	Prefs.set_ui_motion(0)
	check(center.activation_tween == null and animated.all(func(part): return part.modulate.a == 1.0),
		"Reduced Motion interrupts flicker and restores all visible groups")
	center.select_tab(1)
	check(not center.grid.canvas.is_processing() and not center.grid.canvas.get_node("GraphScanlines").visible,
		"Reduced Motion leaves the real Engineering window static")
	center.select_tab(0)
	check(center.activation_parts.is_empty() and center.status.modulate.a == 1.0,
		"Reduced Motion leaves the next page immediately readable")
	Prefs.set_ui_motion(1)
	center.request_close()
	var closing: Tween = center.shade.get_meta("holo_window", null)
	check(closing != null and Motion.window_closing(center.shade), "Slow closing retains modal input barrier")
	if closing != null:
		closing.custom_step(Motion.ScreenReveal.MAJOR_CLOSE + 0.02)
		check(center.shade.visible and Motion.window_closing(center.shade), "Close remains active beyond the ordinary major close duration")
		if closing.is_valid(): closing.custom_step(1.0)
	check(not center.shade.visible and not Motion.window_closing(center.shade),
		"Slower close settles to exactly one dismissal")
	check(Save.encode(host.state) == before, "Motion changes leave strategic and progression state intact")
	Prefs.set_skip_cinematics(true)
	Prefs.set_ui_motion(1 if photos else 0)
	await process_frame


func wait_archive_return(archive: CanvasLayer) -> void:
	var deadline := Time.get_ticks_msec() + 5000
	while archive.workspace.active and Time.get_ticks_msec() < deadline:
		await process_frame


func capture_lesson(step: String, filename: String) -> void:
	# Open the actual lesson over the staged expedition workspace. The separate
	# guided journey verifies arrival here through the title, battle and receipt.
	host.state.guided = {"step": step, "encounter": -1}
	Profile.skip(false)
	await shot(filename)
	check(host.tutorial.lesson == "opening." + step, "The native capture uses the live guide")
	Profile.skip(true)


func dimensions(center: CanvasLayer, caption: String) -> Dictionary:
	var scale: float = root.size.y / center.shade.size.y
	var count := 0
	var rows := {}
	var gallery = center.archive.gallery
	if center.active == 2:
		var visible: Rect2 = gallery.scroll.get_global_rect().grow(0.5)
		for tile in gallery.grid.get_children():
			var bounds: Rect2 = tile.get_global_rect()
			if visible.encloses(bounds):
				count += 1
				rows[roundi(bounds.position.y)] = true
	var result := {"top": center.body.global_position.y * scale, "content_width": center.body.size.x * scale,
		"content_height": center.body.size.y * scale, "back_height": center.return_button.size.y * scale,
		"nav_font": center.tabs[0].get_theme_font_size("font_size") * scale,
		"diagnostic_font": center.status.readout.get_theme_font_size("font_size") * scale,
		"reserve_font": center.status.values.reactor[0].get_theme_font_size("font_size") * scale,
		"gallery": str(gallery.scroll.size * scale), "complete_cards": count, "complete_rows": rows.size(),
		"graph": str(center.grid.canvas.size * scale), "inspector": str(center.grid.sidebar.size * scale)}
	if photos: print("Command Center geometry ", caption, " ", JSON.stringify(result))
	return result


func states_and_sources(center: CanvasLayer, state: Resource) -> void:
	root.size = Vector2i(686, 384)
	center.select_tab(0)
	var status = center.status
	state.production_upgrades["reactor"] = 1
	status.present(state)
	status.inspect("reactor")
	var reactor: Dictionary = status.data.stat("reactor")
	check(reactor.value == state.production("reactor") and reactor.adjustments.any(func(source): return not source.temporary and source.amount == 1),
		"Permanent production source matches the authoritative Reactor")
	await shot("developed-reactor")
	status.inspect("overview")
	await shot("resources-overview")
	center.select_tab(1)
	var grid = center.grid
	var graph := Graph.nodes()
	grid._overview()
	grid._select("orion")
	check(grid.details.has_node("PurchaseNode") == false, "No purchasable footer for a locked discipline")
	await shot("locked-discipline")
	grid._overview()
	grid._select("endeavour")
	var before_sp: int = state.skills.unspent
	var purchased := 0
	for i in before_sp:
		for node in graph.values():
			if node.region != "endeavour" or not state.skills.accessible(node, graph): continue
			if state.purchase_skill(node.id):
				purchased += 1
				break
	check(purchased == before_sp and state.skills.unspent == 0, "Spend the last SP through the game progression API")
	for node in graph.values():
		if node.region != "endeavour" or not state.skills.accessible(node, graph): continue
		check(Grid.node_state(state, node, graph) == Grid.NodeState.REACHABLE, "Connected node now needs SP")
		grid._select(node.id)
		check(not grid.details.has_node("PurchaseNode"), "Insufficient SP keeps the explanatory state without a disabled footer")
		break
	await shot("no-skill-points")
	state.grant_skill_points(20)
	for i in 12:
		for node in graph.values():
			if node.region == "endeavour" and state.skills.accessible(node, graph) and state.purchase_skill(node.id): break
	grid._overview()
	await shot("unlock-ready")
	check(state.skills.pending_disciplines > 0, "Normal progression unlocks a discipline opportunity")
	grid._select("endeavour")
	for node in graph.values():
		if node.region == "endeavour" and node.kind == "capstone":
			grid._select(node.id)
			break
	await shot("developed-capstone")
	grid.canvas.magnify(1.7, grid.canvas._point(graph[grid.selected_id]))
	await shot("zoomed-node")
	Prefs.set_ui_motion(0)
	grid.canvas.activate("endeavour/materials")
	check(grid.canvas.pulse == 1.0, "Minimal motion keeps purchased state without a pulse")
	await shot("reduced-motion")


func finish() -> void:
	host.queue_free()
	print("Command Center: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
