extends SceneTree

const Grid = preload("res://scripts/ui/skill_grid_screen.gd")
const State = preload("res://scripts/expedition_state.gd")
const Rules = preload("res://encounters/expedition_rules.tres")
const Reward = preload("res://scripts/ui/skill_reward_model.gd")
const Save = preload("res://scripts/persistence/expedition_save.gd")
const Prefs = preload("res://scripts/ui/menu_preferences.gd")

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
	for frame in 5: await process_frame
	var progress: Label
	for label in screen.content.find_children("*", "Label", true, false):
		if label.text == "0 / 19" and label.get_meta("reward_font", "") == "value":
			progress = label
			break
	check(is_instance_valid(progress) and progress.get_line_count() == 1,
		"Discipline progress remains on one readable line")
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
	await verify_stationary_chrome(screen, state)
	await reward_showcase(screen, state)
	await aligned_layout_and_resume(screen, state)
	screen.queue_free()
	await process_frame
	print("Skill grid UI: %d failures" % failures)
	quit(1 if failures else 0)


func verify_stationary_chrome(screen: CanvasLayer, state: Resource) -> void:
	var canvas = screen.canvas
	var backdrop := canvas.get_node_or_null("GraphBackdrop") as Control
	var sweep := canvas.get_node_or_null("GraphScanlines") as Control
	check(backdrop != null and sweep != null, "Graph art and ambient sweep are separate presentation layers")
	if backdrop == null or sweep == null: return
	var old_motion := Prefs.ui_motion()
	var snapshot := Save.encode(state)
	var node: Dictionary = State.SkillGraph.nodes()["thunderbolt/energy"]
	var artwork: Rect2 = canvas._blueprint_rect(canvas.BLUEPRINTS.thunderbolt)
	var original_pos: Vector2 = canvas._point(node)
	var original_transform: Transform2D = backdrop.get_global_transform()
	var backdrop_bounds: Rect2 = backdrop.get_rect()
	canvas.magnify(1.2, Vector2(70, 100))
	canvas.pan += Vector2(28, -12)
	canvas.queue_redraw()
	check(canvas._point(node).distance_to(original_pos) > 2.0,
		"Pan and cursor-centered zoom move actual graph nodes")
	check(canvas._blueprint_rect(canvas.BLUEPRINTS.thunderbolt) == artwork
		and backdrop.get_rect() == backdrop_bounds and backdrop.get_global_transform() == original_transform,
		"Ship diagram stays fixed to the graph window while its nodes are panned and zoomed")
	canvas.focus_on(node.id)
	check(canvas._blueprint_rect(canvas.BLUEPRINTS.thunderbolt) == artwork,
		"Focusing a committed node does not move the ship diagram")
	check(sweep.mouse_filter == Control.MOUSE_FILTER_IGNORE and backdrop.mouse_filter == Control.MOUSE_FILTER_IGNORE
		and canvas.clip_contents and sweep.get_rect() == Rect2(Vector2.ZERO, canvas.size),
		"Scanlines remain clipped to the graph and cannot steal taps or pinches")
	Prefs.set_ui_motion(1)
	check(canvas.is_processing(), "Visible graph starts its decorative sweep")
	var phase: float = canvas._sweep_elapsed
	await create_timer(0.1).timeout
	check(canvas._sweep_elapsed > phase, "Sweep progresses across the stationary graph window")
	screen.shade.hide()
	check(not canvas.is_processing(), "Hidden Engineering view stops sweep processing")
	screen.shade.show()
	check(canvas.is_processing(), "Returning to the graph resumes the sweep")
	Prefs.set_ui_motion(0)
	check(not canvas.is_processing() and canvas.scan == 1.0,
		"Reduced Motion immediately stops the ambient sweep and any decorative registration")
	var stopped: float = canvas._sweep_elapsed
	await create_timer(0.1).timeout
	check(canvas._sweep_elapsed == stopped, "Disabled sweep performs no animation work")
	check(Save.encode(state) == snapshot, "Stationary graph art and ambient animation never modify progression")
	Prefs.set_ui_motion(old_motion)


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
	for frame in 5: await process_frame
	var stat_value: Label
	for label in screen.content.find_children("*", "Label", true, false):
		if label.text == "+2" and label.get_meta("reward_font", "") == "hero":
			stat_value = label
			break
	check(is_instance_valid(stat_value) and stat_value.get_line_count() == 1,
		"Stat reward amount remains on one readable line")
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

func aligned_layout_and_resume(screen: CanvasLayer, state: Resource) -> void:
	var canvas = screen.canvas
	var graph := State.SkillGraph.nodes()
	var saved := Save.encode(state)
	# Exercise the real responsive graph at compact and widescreen dimensions.
	for dimensions in [Vector2i(686, 384), Vector2i(1608, 720)]:
		root.content_scale_size = dimensions
		root.size = dimensions
		for frame in 5: await process_frame
		for region in State.SkillGraph.Catalog.REGIONS:
			canvas.display(region)
			var nodes: Array = graph.values().filter(func(node): return node.region == region)
			var edges := []
			for node in nodes:
				var at: Vector2 = canvas._point(node)
				var radius: float = canvas._radius(node)
				check(Rect2(Vector2(0, canvas.TOOL_CLEARANCE), Vector2(canvas.size.x, canvas.size.y - canvas.TOOL_CLEARANCE)).encloses(Rect2(at - Vector2.ONE * radius, Vector2.ONE * radius * 2)), "Fit within graph " + node.id)
				check(canvas._hit(at) == node.id, "Hit testing follows aligned coordinates " + node.id)
				for key in node.links:
					if node.id < key: edges.append([node.id, key])
			for edge in edges:
				var a: Vector2 = canvas._point(graph[edge[0]])
				var b: Vector2 = canvas._point(graph[edge[1]])
				for node in nodes:
					if node.id in edge: continue
					var at: Vector2 = canvas._point(node)
					check(at.distance_to(Geometry2D.get_closest_point_to_segment(at, a, b)) > canvas._radius(node), "No connection through unrelated node " + node.id)
			if region != "universal":
				for i in edges.size():
					for j in range(i+1, edges.size()):
						var first: Array = edges[i]
						var second: Array = edges[j]
						if first[0] in second or first[1] in second: continue
						check(Geometry2D.segment_intersects_segment(canvas._point(graph[first[0]]), canvas._point(graph[first[1]]), canvas._point(graph[second[0]]), canvas._point(graph[second[1]])) == null, "Ship connections do not cross " + region)
				check(nodes.size() == 20 and edges.size() == 23, "All original nodes and links retained " + region)
	check(Save.encode(state) == saved, "Layout and highlighting do not change progression")
	var last: String = state.skills.purchased.keys().back()
	screen.present(state)
	for frame in 5: await process_frame
	check(screen.selected_id == last and canvas.focus_anchor == last and canvas.zoom == canvas.RESUME_ZOOM, "Reopen focuses the last committed purchase")
	check(canvas._point(graph[last]).distance_to(canvas._graph_center()) < 1.0, "Resume anchor is centered after reflow")
	# Purchase order survives actual save decoding; no additional save key.
	var restored: Resource = Save.new().decode(JSON.parse_string(JSON.stringify(Save.encode(state))), state.rules)
	check(restored != null, "Progression save remains valid after UI inspection")
	if restored != null:
		check(restored.skills.purchased.keys().back() == last, "Saved purchase order preserves focus")
	# Unlock via real progression then return to overview for the one-shot flash.
	state.grant_skill_points(8)
	while state.skills.ship_nodes(graph) < 5:
		var progressed := false
		for node in graph.values():
			if node.region != "thunderbolt" or not state.skills.accessible(node, graph): continue
			if state.purchase_skill(node.id):
				progressed = true
				break
		if not progressed: break
	var old_motion := Prefs.ui_motion()
	Prefs.set_ui_motion(1)
	screen._overview()
	screen._select("orion")
	screen._unlock()
	check("orion" in state.skills.disciplines and "orion" in canvas.unlock_pending, "Committed unlock schedules discipline flash")
	screen._overview()
	check("orion" in canvas.flash_regions and canvas.flash > 0.0 and canvas.unlock_pending.is_empty(), "New discipline flashes once in overview")
	Prefs.set_ui_motion(0)
	canvas.display("orion")
	check(canvas.scan == 1.0 and canvas.modulate.a == 1.0, "Reduced Motion skips holographic flicker")
	canvas.activate("orion/start")
	check(canvas.pulse == 1.0, "Reduced Motion preserves purchased state without a pulse")
	Prefs.set_ui_motion(old_motion)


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
