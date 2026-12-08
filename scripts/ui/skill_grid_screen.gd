extends CanvasLayer
## Expedition overlay. State owns every purchase and saves before feedback plays.
signal closed
signal archive_requested(id: String)
signal card_acquired(id: String)
var embedded := false
const Density = preload("res://scripts/ui/command_center_density.gd")
const Metrics = preload("res://scripts/ui/responsive_metrics.gd")
var detail_size := 15
const Graph = preload("res://scripts/expedition/skill_graph.gd")
const GridCanvas = preload("res://scripts/ui/skill_grid_canvas.gd")
const Holo = preload("res://scripts/ui/holographic/skin.gd")
const Motion = preload("res://scripts/ui/holographic/motion.gd")
const Style = preload("res://scripts/ui/encounter_presentation.gd")
const Sound = preload("res://scripts/audio/sfx.gd")
const Inspector = preload("res://scripts/ui/card_inspector.gd")

var shade: ColorRect
var canvas: GridCanvas
var title: Label
var counters: Label
var details: VBoxContainer
var content: VBoxContainer
var detail_scroll: ScrollContainer
var surface: MarginContainer
var main: VBoxContainer
var header: HBoxContainer
var graph_heading: HBoxContainer
var tools: HBoxContainer
var heading_nodes: Array[Label] = []
var sidebar: PanelContainer
var overview_button: Button
var return_button: Button
var inspector: CanvasLayer
var state: Resource
var region := ""
var selected_id := ""
var selecting_discipline := false
var feedback := ""
var previous_focus: Control


func _ready() -> void:
	layer = 115
	shade = ColorRect.new()
	shade.color = Color("050d17")
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	surface = MarginContainer.new()
	shade.add_child(surface)
	surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	main = VBoxContainer.new()
	main.add_theme_constant_override("separation", 9)
	surface.add_child(main)
	header = HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	main.add_child(header)
	title = _label("Skill Grid", 22, header)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	overview_button = _button("Overview", header, _overview)
	return_button = _button("Return", header, _close)
	counters = _label("", 16, main)
	counters.add_theme_color_override("font_color", Holo.DEFAULT.edge)
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", Density.FRAME)
	main.add_child(body)
	canvas = GridCanvas.new()
	canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(canvas)
	canvas.selected.connect(_select)
	canvas.details_requested.connect(_focus_detail)
	graph_heading = HBoxContainer.new()
	graph_heading.position = Vector2(8, 8)
	graph_heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(graph_heading)
	tools = HBoxContainer.new()
	tools.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(tools)
	var zoom_out := _button("−", tools, func(): canvas.magnify(0.82, canvas.size / 2.0))
	zoom_out.tooltip_text = "Zoom out"
	var zoom_in := _button("+", tools, func(): canvas.magnify(1.22, canvas.size / 2.0))
	zoom_in.tooltip_text = "Zoom in"
	var reset := _button("↺", tools, _reset_view)
	reset.tooltip_text = "Reset graph view"
	var legend := MenuButton.new()
	legend.text = "?"
	legend.flat = false
	legend.tooltip_text = "Skill node states"
	Style.action(legend)
	tools.add_child(legend)
	var key := legend.get_popup()
	key.add_theme_color_override("font_disabled_color", Holo.DEFAULT.text)
	for entry in ["✓  Purchased", "+  Available", "○  Requires SP", "–  Unavailable", "⋯  Planned route"]:
		key.add_item(entry)
		key.set_item_disabled(key.item_count - 1, true)
	for button in tools.get_children(): button.accessibility_name = button.tooltip_text
	canvas.resized.connect(_place_tools)
	tools.resized.connect(_place_tools)
	sidebar = PanelContainer.new()
	body.add_child(sidebar)
	details = VBoxContainer.new()
	details.add_theme_constant_override("separation", Density.ROW)
	sidebar.add_child(details)
	detail_scroll = ScrollContainer.new()
	detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	detail_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	details.add_child(detail_scroll)
	content = VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", Density.ROW)
	detail_scroll.add_child(content)
	inspector = Inspector.new()
	add_child(inspector)
	inspector.layer = layer + 10
	shade.resized.connect(_fit)
	get_window().size_changed.connect(_fit)
	shade.hide()
	_fit()


func _fit() -> void:
	var metrics = Metrics.measure(get_viewport().get_visible_rect().size, Vector2(get_window().size))
	for side in ["top", "bottom", "left", "right"]:
		surface.add_theme_constant_override("margin_" + side, 0 if embedded else 12)
	var frame := Holo.frame("panel")
	frame.set_content_margin_all(Density.FRAME if embedded else 14)
	sidebar.add_theme_stylebox_override("panel", frame)
	var rail: Control = graph_heading if embedded else header
	for control in [overview_button, title]:
		if control.get_parent() != rail: control.reparent(rail, false)
	if embedded:
		rail.move_child(overview_button, 0)
	else:
		rail.move_child(title, 0)
		rail.move_child(overview_button, 1)
	header.visible = not embedded
	graph_heading.visible = embedded
	canvas.embedded = embedded
	counters.visible = not embedded
	overview_button.text = "‹ Disciplines" if embedded else "Overview"
	sidebar.custom_minimum_size.x = clampf(shade.size.x * 0.30, 190, 480)
	detail_size = Density.font(metrics, "body") if embedded else 15
	for item in details.find_children("*", "Control", true, false) + tools.get_children() + [overview_button]:
		if item is Label or item is Button:
			item.add_theme_font_size_override("font_size", Density.font(metrics, "heading") if item is Label and item in heading_nodes else detail_size)
		if item is Button:
			item.custom_minimum_size.y = Density.action(metrics) if embedded else 36
	for button in tools.get_children():
		button.custom_minimum_size.x = Density.action(metrics) if embedded else 36
	title.add_theme_font_size_override("font_size", Density.font(metrics, "label") if embedded else 22)
	title.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING if embedded else TextServer.OVERRUN_TRIM_ELLIPSIS
	_place_tools()


func _place_tools() -> void:
	tools.position = Vector2(maxf(6, canvas.size.x - tools.size.x - 8), 8)


func _reset_view() -> void:
	canvas.display(region)
	canvas.choice = selected_id
	canvas.digital_cursor = selected_id


func present(expedition: Resource) -> void:
	previous_focus = get_viewport().gui_get_focus_owner()
	state = expedition
	canvas.state = state
	_overview()
	Motion.open_window(shade)
	canvas.grab_focus()


func _overview() -> void:
	region = ""
	selected_id = ""
	selecting_discipline = false
	feedback = ""
	canvas.display("")
	_refresh()
	if shade.visible: canvas.grab_focus()


func _select(id: String) -> void:
	feedback = ""
	canvas.route.clear()
	if region.is_empty():
		region = id
		selected_id = region + "/start"
		canvas.display(region)
		canvas.choice = selected_id
	else:
		selected_id = id
		canvas.choice = selected_id
		canvas.digital_cursor = selected_id
		canvas.queue_redraw()
	_refresh()


func _refresh() -> void:
	var active := get_viewport().gui_get_focus_owner()
	if active != null and details.is_ancestor_of(active): canvas.grab_focus()
	for child in details.get_children():
		if child == detail_scroll: continue
		details.remove_child(child)
		child.queue_free()
	for child in content.get_children():
		content.remove_child(child)
		child.queue_free()
	heading_nodes.clear()
	detail_scroll.scroll_vertical = 0
	var opportunities: int = state.skills.pending_disciplines
	var purchased: int = state.skills.ship_nodes(Graph.nodes())
	var milestone: int = state.SkillProgress.MILESTONE
	var limit: int = (state.SkillProgress.SHIP_DISCIPLINES.size() - 1) * milestone
	var next := mini(limit, (purchased / milestone + 1) * milestone)
	counters.text = "Level %d   ·   %d SP available   ·   Card upgrades · %d available" % [
		1 + state.skills.earned, state.skills.unspent, state.skills.upgrades]
	if opportunities > 0:
		counters.text += "   ·   %d discipline%s ready" % [opportunities, "" if opportunities == 1 else "s"]
	title.text = ("Disciplines" if embedded else "Expedition Skill Grid") if region.is_empty() else Graph.Catalog.REGIONS[region].name
	overview_button.visible = not region.is_empty() or selecting_discipline
	for i in 3: tools.get_child(i).visible = not region.is_empty()
	if region.is_empty():
		if selecting_discipline:
			_heading("Discipline Unlock")
			_body("Select a discipline to inspect its tree and unlock its starting position.")
			for id in GridCanvas.REGIONS:
				if id not in state.skills.disciplines:
					_button(Graph.Catalog.REGIONS[id].ship, details, _select.bind(id))
			_button("Postpone", details, _overview)
		else:
			_heading("Development")
			_body("Level %d · %d nodes purchased" % [1 + state.skills.earned, state.skills.purchased.size()])
			if purchased < limit:
				_body("%d / %d ship nodes toward the next milestone" % [purchased, next])
			if opportunities > 0:
				_button("Unlock a New Discipline", details, _choose_discipline, true)
			elif state.skills.disciplines.size() == 7:
				_body("All disciplines unlocked.")
		_fit()
		return
	var definition: Dictionary = Graph.Catalog.REGIONS[region]
	var unlocked: bool = region in state.skills.disciplines
	var node: Dictionary = Graph.nodes().get(selected_id, {})
	if not unlocked:
		_heading(definition.ship)
		_body(definition.identity)
		_body("Unlock available" if opportunities > 0 else "Locked · Reach the next five-node ship milestone.")
		if opportunities > 0:
			_button("Unlock Discipline", details, _unlock, true).disabled = not state.can_manage_progression()
	elif not node.is_empty():
		_show_node(node)
	if not feedback.is_empty():
		_body(feedback)
	_fit()


func _focus_detail() -> void:
	for control in details.find_children("*", "Button", true, false):
		if control.is_visible_in_tree() and not control.disabled:
			control.grab_focus()
			return


func _heading(value: String) -> void:
	var item := _label(value, 22, content)
	item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	heading_nodes.append(item)


func _show_node(node: Dictionary) -> void:
	var activity := GridCanvas.node_state(state, node, Graph.nodes())
	var status: String = ["Unavailable", "Reachable · Requires 1 SP", "Available", "Purchased", "Starting position"][activity]
	_heading(node.name)
	var badge := _label(status, 16, content)
	var tint := GridCanvas.state_ink(activity)
	badge.add_theme_color_override("font_color", tint.lightened(0.35) if activity == GridCanvas.NodeState.DORMANT else tint)
	if node.effect == "start":
		_body(Graph.Catalog.REGIONS[region].identity)
		return
	if node.description != node.name: _body(node.description)
	if node.effect == "card":
		var card: Resource = Graph.cards()[node.card]
		_button("Preview Card", content, func(): inspector.present(card, null, true))
		if embedded and activity == GridCanvas.NodeState.PURCHASED:
			_button("View in Archive", details, archive_requested.emit.bind(node.card))
	if activity == GridCanvas.NodeState.PURCHASED:
		var choice: String = state.skills.choices.get(node.id, "")
		if not choice.is_empty(): _body("+1 " + choice.capitalize())
		return
	if activity == GridCanvas.NodeState.DORMANT:
		if not state.can_manage_progression():
			_body("Finish the current encounter or reward choice to develop the ship.")
			return
		var required: Array = node.get("requires", []).filter(func(id): return not state.skills.purchased.has(id))
		if not required.is_empty():
			for id in required: _body("Requires " + str(Graph.nodes()[id].name))
			return
		var route := connecting_route(node.id)
		if route.is_empty():
			_body("Requires a connected purchased node")
		else:
			_body("Planned route · %d SP" % (route.size() - 1))
			_button("Hide route" if not canvas.route.is_empty() else "Trace route", content, func():
				if canvas.route.is_empty(): canvas.route.assign(route)
				else: canvas.route.clear()
				canvas.queue_redraw()
				_refresh())
		return
	if node.has("stat"):
		var key: String = node.stat
		var snapshot = state.BattleSetup.new()
		state.configure_player_start(snapshot)
		var value: int = snapshot.player_state.get(key)
		_body("%s    %d → %d" % [Graph.STAT_LABELS[key], value, value + node.amount])
	_body("+1 card upgrade on purchase")
	if activity != GridCanvas.NodeState.AVAILABLE: return
	if node.effect == "production_choice":
		var choices := HFlowContainer.new()
		details.add_child(choices)
		for family in state.PRODUCTION:
			_button("+1 " + family.capitalize() + " · 1 SP", choices, _purchase.bind(family), true)
	else:
		var purchase := _button("Acquire · 1 SP" if embedded else "Purchase Node", details, _purchase.bind(""), true)
		purchase.name = "PurchaseNode"


## Multi-source breadth-first search from the live purchased network.
## Only traverse nodes whose authored additional prerequisites are already satisfied.
func connecting_route(target: String) -> Array[String]:
	var graph := Graph.nodes()
	var queue: Array[String] = []
	var parent := {}
	for id in graph:
		if graph[id].region == region and canvas._owned(graph[id]):
			queue.append(id)
			parent[id] = ""
	var index := 0
	while index < queue.size():
		var id := queue[index]
		index += 1
		if id == target:
			var path: Array[String] = []
			while not id.is_empty():
				path.push_front(id)
				id = parent[id]
			return path
		for other in graph[id].links:
			if parent.has(other): continue
			if not graph[other].get("requires", []).all(func(req): return state.skills.purchased.has(req)): continue
			parent[other] = id
			queue.append(other)
	return []


func _choose_discipline() -> void:
	selecting_discipline = true
	Motion.reveal(canvas)
	_refresh()


func _unlock() -> void:
	if state.unlock_discipline(region):
		selecting_discipline = false
		feedback = "Discipline unlocked"
		canvas.activate(region + "/start")
		Sound.play(&"upgrade_acquired", self)
		_refresh()


func _purchase(choice: String) -> void:
	var reward_id: String = Graph.nodes().get(selected_id, {}).get("card", "")
	var already_owned: bool = not reward_id.is_empty() and state.owns_card(reward_id)
	var before: int = state.skills.upgrades
	var pending_before: int = state.skills.pending_disciplines
	if state.purchase_skill(selected_id, choice):
		feedback = "+1 Card Upgrade Available"
		var converted: int = state.skills.upgrades - before - 1
		if converted > 0:
			feedback += " · Grid complete · %d surplus SP converted" % converted
		canvas.activate(selected_id)
		Sound.play(&"upgrade_acquired", self)
		_refresh()
		if state.skills.pending_disciplines > pending_before:
			_button("Unlock a New Discipline", details, _overview_and_choose, true)
		if not reward_id.is_empty() and not already_owned and state.owns_card(reward_id):
			card_acquired.emit(reward_id)


func _overview_and_choose() -> void:
	_overview()
	_choose_discipline()


func _label(value: String, font_size: int, parent: Control) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_override("font", Style.UI_FONT)
	label.add_theme_font_size_override("font_size", maxi(font_size, detail_size))
	parent.add_child(label)
	return label


func _body(value: String) -> void:
	var label := _label(value, detail_size, content)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_color_override("font_color", Color("bfd2e2"))


func _button(value: String, parent: Control, handler: Callable, primary := false) -> Button:
	var button := Button.new()
	button.text = value
	button.custom_minimum_size.y = 36
	button.add_theme_font_size_override("font_size", detail_size)
	if embedded: button.custom_minimum_size.y = maxi(36, ceili(detail_size * 2.65))
	Style.action(button, primary)
	button.pressed.connect(handler)
	parent.add_child(button)
	return button


func dismiss() -> void:
	if is_instance_valid(shade) and shade.visible:
		if embedded:
			closed.emit()
			return
		Motion.reset_window(shade)
		inspector.dismiss()
		shade.hide()
		closed.emit()
		if is_instance_valid(previous_focus) and previous_focus.is_visible_in_tree():
			previous_focus.grab_focus()


func _close() -> void:
	Motion.close_window(shade, dismiss)


func _input(event: InputEvent) -> void:
	if shade.visible and not inspector.shade.visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		var active := get_viewport().gui_get_focus_owner()
		if active != null and details.is_ancestor_of(active):
			canvas.grab_focus()
		elif region.is_empty():
			if embedded: closed.emit()
			else: _close()
		else:
			_overview()
