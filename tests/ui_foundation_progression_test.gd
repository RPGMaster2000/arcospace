extends SceneTree

const Host = preload("res://scenes/expedition.tscn")
const State = preload("res://scripts/expedition_state.gd")
const Save = preload("res://scripts/persistence/expedition_save.gd")
const Preferences = preload("res://scripts/ui/menu_preferences.gd")
const Graph = State.SkillGraph
var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	Preferences.set_ui_motion(0)
	Preferences.set_skip_cinematics(true)
	Preferences.set_battle_vfx(false)
	root.size = Vector2i(1280, 720)
	var host = Host.instantiate()
	host.persistence_enabled = false
	host.rules = host.rules.duplicate(true)
	host.rules.game_mode = "exploration"
	host.rules.warzone_campaign_enabled = false
	host.rules.debug_seed = 88115
	host.rules.log_rolls = false
	root.add_child(host)
	await settle()
	var state: Resource = host.state
	if not state.uses_skill_grid():
		host.start_expedition(State.SkillProgress.GRID)
		state = host.state
	state.grant_skill_points(4)
	state.skills.upgrades = 3
	host.show_system()
	host._refresh_progression_buttons()
	check(host.screen.skill_button.text.contains("4 SP") and host.screen.skill_button.text.contains("3 card upgrades") and not host.screen.deck_button.visible, "Strategic labels distinguish banked currencies")
	check(host.screen.skill_button.tooltip_text.contains("Equipped") and host.screen.skill_button.tooltip_text.contains("Owned"), "Deck capacity and collection size are separately named")
	await capture("strategic-progression")
	await skill_navigation(host, state)
	await archive(host, state)
	await shop(host, state)
	await receipt(host)
	await victory_counter()
	host.queue_free()
	await process_frame
	print("UI foundation progression: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func skill_navigation(host: Control, state: Resource) -> void:
	host.skill_grid.present(state)
	var grid = host.skill_grid
	var canvas = grid.canvas
	await settle()
	check(canvas.has_focus(), "Opening Skill Grid focuses the graph")
	key("ui_right")
	key("ui_accept")
	check(not grid.region.is_empty(), "Directional input and Accept open a discipline")
	if grid.region != "universal" and grid.region not in state.skills.disciplines:
		check(grid.selected_id.ends_with("/start"), "Digital inspection works on a locked discipline")
	key("ui_cancel")
	check(grid.region.is_empty() and canvas.has_focus(), "Back from the graph restores overview focus")
	canvas.digital_cursor = "universal"
	key("ui_accept")
	var start: Dictionary = Graph.nodes()["universal/start"]
	var neighbor: Dictionary = Graph.nodes()[start.links[0]]
	var delta: Vector2 = neighbor.position - start.position
	key(("ui_right" if delta.x > 0 else "ui_left") if absf(delta.x) > absf(delta.y) else ("ui_down" if delta.y > 0 else "ui_up"))
	check(grid.selected_id in start.links and canvas.has_focus(), "Directional movement follows a connected node")
	await capture("skill-digital-focus")
	key("ui_accept")
	var purchase := root.gui_get_focus_owner() as Button
	check(purchase != null and purchase.text == "Purchase Node", "Accept moves focus to the legal purchase")
	var before: int = state.skills.unspent
	key("ui_accept")
	check(state.skills.unspent == before - 1 and canvas.has_focus(), "Digital purchase updates the ledger and restores graph focus")
	key("ui_cancel")
	key("ui_cancel")
	await settle()
	check(not grid.shade.visible, "Back leaves the Skill Grid")


func archive(host: Control, state: Resource) -> void:
	for id in Graph.Catalog.MERCHANT:
		state._deck.grant(Graph.cards()[id], state.ship(), state.rules)
	var viewer = host.current_deck_viewer
	viewer.show_expedition(state)
	await settle()
	viewer.gallery.sort_mode = 1
	viewer.gallery.sorting.select(1)
	viewer.gallery.set_category("Attack")
	await settle()
	var first_portrait: Control = viewer.gallery.grid.get_child(0)
	viewer.gallery.scroll.scroll_vertical = roundi(first_portrait.size.y + viewer.gallery.grid.get_theme_constant("v_separation") - 12)
	await settle()
	var selected: Resource
	var window: Rect2 = viewer.gallery.scroll.get_global_rect()
	for portrait in viewer.gallery.grid.get_children():
		var bounds: Rect2 = portrait.get_global_rect()
		if bounds.position.y >= window.position.y and bounds.end.y <= window.end.y and portrait.card_data.max_upgrades >= 2 and portrait.card_data.upgrade_effects.size() >= 2:
			selected = portrait.card_data
			break
	check(selected != null and viewer.gallery.scroll.scroll_vertical > 0, "Fixture selects an upgradable card within a scrolled, filtered collection")
	if selected == null: return
	viewer._select(selected)
	await settle()
	await capture("archive-before")
	var anchor: Dictionary = viewer.gallery.scroll_anchor()
	viewer.upgrade_button.pressed.emit()
	await settle()
	check(viewer.current_card.identity_key() == selected.identity_key() and viewer.current_card.upgrade_level == 1, "Upgrade keeps stable identity and shows new level")
	check(viewer.gallery.sort_mode == 1 and viewer.collection_filter.selected == 0 and viewer.gallery.category == "Attack", "Archive restores sorting, filter and collection scope")
	var restored: Dictionary = viewer.gallery.scroll_anchor()
	check(restored.card == anchor.card and absf(restored.offset - anchor.offset) <= 1.0, "Scroll rebuild restores the first visible identity and its offset")
	check(viewer.feedback.visible and viewer.feedback.text.contains(selected.card_name), "Purchase reports the selected card and balance")
	await capture("archive-after")
	viewer.upgrade_button.pressed.emit()
	await settle()
	check(viewer.current_card.upgrade_level == 2, "Consecutive upgrade without reopening the Archive")
	if viewer.embedded:
		var before_close: Dictionary = viewer.gallery.scroll_anchor()
		viewer.close_workspace()
		await settle()
		check(viewer.gallery.scroll_anchor() == before_close and viewer.equipped_only
			and viewer.gallery.selected_identity == selected.identity_key(), "Closing focus preserves scope, exact scroll and selection")
		var first_visible: Control
		for tile in viewer.gallery.grid.get_children():
			var bounds: Rect2 = tile.get_global_rect()
			if bounds.position.y < window.position.y and bounds.end.y > window.position.y:
				first_visible = tile
				break
		check(first_visible != null, "Fixture includes a partially visible card")
		if first_visible != null:
			var offset: int = viewer.gallery.scroll.scroll_vertical
			viewer._select(first_visible.card_data)
			viewer.close_workspace()
			await settle()
			check(viewer.gallery.scroll.scroll_vertical == offset,
				"Closing inspection of a partially visible card leaves the gallery at the same offset")
	viewer.gallery.set_category("All")
	var incoming: Resource = state.owned_cards().filter(func(card): return not state.card_equipped(card.identity_key())).front()
	viewer._select(incoming)
	var previous: Array = state.player_pool()
	check(state.player_pool().size() == state.deck_limit() and viewer.swap_list.selected == 0 and viewer.equip_button.disabled, "Full deck defaults to choosing an outgoing card")
	viewer.equip_button.pressed.emit()
	check(state.player_pool() == previous, "An implicit replacement cannot commit")
	check(not state.ship().signature_card.identity_key() in _swap_ids(viewer.swap_list), "Protected signature is excluded")
	viewer.swap_list.select(1)
	viewer.swap_list.item_selected.emit(1)
	await capture("explicit-swap")
	var outgoing: String = viewer.swap_list.get_selected_metadata()
	viewer.equip_button.pressed.emit()
	check(state.card_equipped(incoming.identity_key()) and not state.card_equipped(outgoing) and state.player_pool().size() == previous.size(), "Deliberate swap preserves capacity")
	viewer.dismiss()


func _swap_ids(list: OptionButton) -> Array:
	var ids: Array = []
	for index in range(1, list.item_count): ids.append(list.get_item_metadata(index))
	return ids


func shop(host: Control, state: Resource) -> void:
	# Merchant test cards fill the archive; retain a fresh selection of station stock.
	state = State.new()
	state.start(1, host.rules, 88115, {}, State.SkillProgress.GRID)
	host.state = state
	state.service = {"kind":"service", "poi":state.rules.trading_outpost,
		"title":state.rules.trading_outpost.title, "completed":false}
	state.salvage = 300
	check(state.purchase_progression_service("shield", state.service_revision), "Shield purchase is available")
	host.show_outpost()
	await capture("station-duration")
	var before: int = state.salvage
	check(state.purchase_progression_service("random", state.service_revision) and state.salvage == before - state.rules.random_arsenal_price, "Random Arsenal charges once on offer creation")
	var restored: Resource = Save.new().decode(JSON.parse_string(JSON.stringify(Save.encode(state))), state.rules)
	check(restored != null and restored.arsenal.random_offers == state.arsenal.random_offers and restored.salvage == state.salvage, "Paid offer and balance survive save/resume")
	host._show_arsenal("random")
	var offer = host.card_management
	await settle()
	check(offer.context.text.contains("12 Salvage paid") and offer.purchase_prices.is_empty(), "Paid offer shows committed Salvage")
	check(offer.confirm_button.disabled and offer.selected_card == null, "Focus on first offer does not select it")
	for portrait in offer.gallery.grid.get_children(): check(portrait.collection_status == "Included", "Offer card says Included")
	offer.select_card(offer.gallery.cards[0])
	check(offer.context.text.contains("12 Salvage paid") and not offer.confirm_button.disabled, "Selection preserves paid status and enables acquire")
	await capture("random-arsenal")
	offer.dismiss(true)


func receipt(host: Control) -> void:
	var state: Resource = host.state
	var index := -1
	for i in state.encounters.size():
		if state.encounters[i].kind == "battle":
			index = i
			break
	check(index >= 0, "Fixture has a battle")
	if index < 0: return
	state.grant_skill_points(4)
	var original_salvage: int = state.salvage
	host.start_battle(index)
	var board: Control = host.battle
	check(is_instance_valid(board), "Expedition starts the selected battle")
	if not is_instance_valid(board): return
	var deadline := Time.get_ticks_msec() + 45000
	while not board.card_input_ready() and Time.get_ticks_msec() < deadline: await process_frame
	board.enemy_hull = 0
	board._check_winner()
	board.refresh_display()
	var result = board.get_node("MatchResult")
	deadline = Time.get_ticks_msec() + 45000
	while (not result.started or result.running) and Time.get_ticks_msec() < deadline: await process_frame
	check(result.started and not result.running, "Victory receipt finishes its presentation")
	check(result.summary.earned == state.salvage - original_salvage, "Receipt Salvage matches the committed increase")
	check(result.summary.skill_points == state.skills.unspent - 4 and result.summary.skills_available == state.skills.unspent, "Receipt separates newly earned and banked Skill Points")
	check(result.summary.skill_points > 0 and result.summary.details.contains("Skill Point") and result.summary.upgrades == 0, "Headline and Details agree on current progression")
	check(result.get_node("Panel/Continue").text == "Continue", "Continue remains the default")
	await capture("victory-receipt")
	check(is_instance_valid(result.develop_button) and not result.develop_button.disabled and result.develop_button.text == "Command Center",
		"A legally continued expedition offers Command Center (eligible=%s, choice=%s, boon=%s)" % [
			result.summary.can_develop, state.pending_choice, state.boons.pending])
	if is_instance_valid(result.develop_button):
		# Force a compact logical surface rather than just resizing the
		# window (canvas_items stretch preserves the nominal viewport).
		var panel_size: Vector2 = result.size
		result.size = Vector2(686, 386)
		await settle()
		var proceed: Button = result.get_node("Panel/Continue")
		check(result.size.is_equal_approx(Vector2(686, 386)), "Compact test runs at the requested logical size")
		check(result.get_global_rect().encloses(result.rewards.get_global_rect()), "Large victory stats fit compact landscape")
		check(result.get_global_rect().encloses(proceed.get_global_rect()) and result.get_global_rect().encloses(result.develop_button.get_global_rect()), "Both victory actions fit compact landscape")
		check(not result.rewards.get_global_rect().intersects(proceed.get_global_rect()) and not result.develop_button.get_global_rect().intersects(proceed.get_global_rect()), "Stats and Command Center leave Continue unobstructed")
		result.size = panel_size
		await settle()
		var earned: int = result.summary.skill_points
		result.develop_button.pressed.emit()
		await settle()
		check(host.battle == null and host.skill_grid.shade.visible and state.can_manage_progression(), "Command Center leaves battle and opens the legal Engineering tab")
		check(state.skills.unspent == 4 + earned, "Opening development spends no Skill Points")


func victory_counter() -> void:
	Preferences.set_ui_motion(2)
	Preferences.set_skip_cinematics(false)
	var result = preload("res://scenes/match_result.tscn").instantiate()
	root.add_child(result)
	result.show()
	result.set_summary({
		"winner": "player", "result_recorded": true, "result_cause": "hull",
		"starting_player_hull": 30, "result_hull": 21, "player": {"hull": 21},
		"salvage": 34, "salvage_earned": 12, "battles_won": 3,
		"escaped_by_ftl": false, "system_secured": false, "rewards_text": "",
	})
	result.play()
	result.animation.pause()
	var hull: Dictionary = result.values.back()
	check(int(hull.node.text) == 30, "Hull receipt starts at the battle-opening value")
	result.animation.custom_step(1.40)
	check(int(hull.node.text) < 30 and int(hull.node.text) > 21, "Hull receipt shows an intermediate value")
	result.skip()
	check(int(hull.node.text) == 21, "Skip lands on the committed remaining hull")
	result.queue_free()
	await process_frame


func key(action: StringName) -> void:
	for pressed in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = pressed
		root.push_input(event)


func settle() -> void:
	for frame in 7: await process_frame


func capture(name: String) -> void:
	if DisplayServer.get_name() == "headless": return
	await settle()
	await RenderingServer.frame_post_draw
	var dir := "res://.godot/testlogs/ui-foundation"
	DirAccess.make_dir_recursive_absolute(dir)
	root.get_texture().get_image().save_webp("%s/%s-%s.webp" % [dir, name, RenderingServer.get_current_rendering_method()], true, 0.88)


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
