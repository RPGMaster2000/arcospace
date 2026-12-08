extends SceneTree

const Grid = preload("res://scripts/ui/skill_grid_screen.gd")
const State = preload("res://scripts/expedition_state.gd")
const Rules = preload("res://encounters/expedition_rules.tres")
const Reward = preload("res://scripts/ui/skill_reward_model.gd")
const Save = preload("res://scripts/persistence/expedition_save.gd")

var failures := 0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	root.content_scale_size = Vector2i(686, 384)
	root.size = Vector2i(686, 384)
	var rules := Rules.duplicate()
	rules.game_mode = "exploration"
	rules.warzone_campaign_enabled = false
	var state := State.new()
	state.start(1, rules, 88115, {}, State.SkillProgress.GRID)
	var screen := Grid.new()
	root.add_child(screen)
	state.grant_skill_points(7)
	screen.present(state)
	for frame in 5: await process_frame
	var canvas := screen.canvas
	check(root.get_visible_rect().encloses(screen.sidebar.get_global_rect()), "Grid sidebar fits the compact viewport")
	await tap(canvas.position + canvas._overview_point("orion"), canvas, true)
	check(screen.region == "orion" and "orion" not in state.skills.disciplines, "Touch can inspect a locked discipline")
	screen._overview()
	await tap(canvas.position + canvas._overview_point("thunderbolt"), canvas, false)
	check(screen.region == "thunderbolt", "Mouse opens a detailed tree")
	var node: Dictionary = State.SkillGraph.nodes()["thunderbolt/energy"]
	await tap(canvas.position + canvas._point(node), canvas, true)
	check(screen.selected_id == node.id, "Touch selects a reachable node")
	screen._purchase("")
	check(state.skills.purchased.has(node.id) and state.skills.upgrades == 1, "Purchase updates the active viewport ledger")
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.position = canvas.size / 2.0
	wheel.pressed = true
	canvas._gui_input(wheel)
	check(canvas.zoom > 1.0, "Mouse wheel changes zoom")
	var before := canvas.zoom
	for index in 2:
		var contact := InputEventScreenTouch.new()
		contact.pressed = true
		contact.index = index
		contact.position = Vector2(90.0 + index * 75, 110)
		canvas._gui_input(contact)
	var pinch := InputEventScreenDrag.new()
	pinch.index = 1
	pinch.position = Vector2(200, 110)
	pinch.relative = Vector2(35, 0)
	canvas._gui_input(pinch)
	check(canvas.zoom > before, "Two touch points pinch-zoom")
	for index in 2:
		var contact := InputEventScreenTouch.new()
		contact.index = index
		canvas._gui_input(contact)
	var pan_before := canvas.pan
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_MIDDLE
	down.pressed = true
	down.position = Vector2(80, 90)
	canvas._gui_input(down)
	var drag := InputEventMouseMotion.new()
	drag.position = Vector2(110, 110)
	drag.relative = Vector2(30, 20)
	canvas._gui_input(drag)
	check(canvas.pan == pan_before + drag.relative, "Mouse drag pans without purchasing a node")
	await reward_showcase(screen, state)
	screen.queue_free()
	await process_frame
	print("Skill grid UI: %d failures" % failures)
	quit(1 if failures else 0)


func reward_showcase(screen: CanvasLayer, state: Resource) -> void:
	var graph := State.SkillGraph.nodes()
	# The entry node was purchased by the original navigation fixture.
	var snapshot := Save.encode(state)
	screen._select("thunderbolt/start")
	var summary := Reward.discipline(state, "thunderbolt")
	check(screen.reward_kind == "discipline" and summary.total == 19 and summary.purchased == 1
		and summary.bonuses.get("energy") == 2 and summary.card_total == 8, "Discipline progress and permanent bonuses reflect purchased nodes")
	screen._select("thunderbolt/energy")
	check(screen.reward_kind == "stat" and Reward.permanent_value(state,"energy") == state.ship().energy + 2
		and not screen.details.has_node("PurchaseNode"), "Purchased stat displays current value and no purchase action")
	state.pending_bonuses["energy"] = 20
	check(Reward.permanent_value(state,"energy") == state.ship().energy + 2, "Temporary battle preparation is excluded from permanent preview")
	state.pending_bonuses.erase("energy")
	screen._select("thunderbolt/tactical_assessment")
	for frame in 5: await process_frame
	var card: Resource = State.SkillGraph.cards()[graph[screen.selected_id].card]
	check(screen.reward_kind == "card" and is_instance_valid(screen.reward_portrait), "Card reward is directly rendered")
	if is_instance_valid(screen.reward_portrait):
		check(screen.reward_portrait.card_data == card and screen.reward_portrait.rendering != null, "Reward portrait uses the actual battle-card definition")
		check(screen.reward_portrait.custom_minimum_size.x <= screen.detail_scroll.size.x, "Portrait fits compact reward scroll width")
	check(screen.details.has_node("PurchaseNode") and root.get_visible_rect().encloses(screen.details.get_node("PurchaseNode").get_global_rect()), "Purchase footer remains accessible at compact resolution")
	check(Save.encode(state) == snapshot, "Reward inspection does not commit progression or alter RNG")
	screen._purchase("")
	var id: String = card.identity_key()
	check(state.owns_card(id) and state.spend_card_upgrade(id), "Card acquisition and existing upgrade transaction remain intact")
	screen._refresh()
	check(is_instance_valid(screen.reward_portrait) and screen.reward_portrait.card_data.upgrade_level == 1, "Purchased reward displays current owned upgrade")
	screen._select("thunderbolt/opening_volley")
	check(screen.reward_kind == "passive" and Reward.passive_readout(graph[screen.selected_id]).value == "+2", "Passive reward has authored numeric impact")
	check(not screen.details.has_node("PurchaseNode"), "Locked node cannot be purchased")
	screen._overview()
	screen._select("orion")
	screen._select("orion/precision_boarding")
	check(screen.reward_kind == "card" and is_instance_valid(screen.reward_portrait) and not screen.details.has_node("PurchaseNode"), "Locked discipline card remains inspectable without purchase")
	screen._overview()
	screen._select("universal")
	screen._select("universal/U08")
	check(screen.reward_kind == "expedition", "Victory repair has dedicated reward presentation")
	screen._select("universal/U14")
	check(screen.reward_kind == "production_choice" and not screen.details.has_node("PurchaseNode"), "Power Core shows production choices while preserving prerequisites")
	screen._overview()
	check(screen.reward_kind == "overview" and not is_instance_valid(screen.reward_portrait), "Overview clears previous card and shows development")


func tap(position: Vector2, canvas: Control, touch: bool) -> void:
	for pressed in [true, false]:
		var event: InputEvent
		if touch:
			event = InputEventScreenTouch.new()
		else:
			event = InputEventMouseButton.new()
			event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = position - canvas.position + canvas.get_global_rect().position
		root.push_input(event, true)
		await process_frame


func check(condition: bool, issue: String) -> void:
	if not condition:
		failures += 1
		push_error(issue)
