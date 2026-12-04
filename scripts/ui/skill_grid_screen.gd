extends CanvasLayer
## Expedition overlay. State owns every purchase and saves before feedback plays.
signal closed
signal archive_requested(id: String)
var embedded := false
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
	var margin := MarginContainer.new()
	shade.add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["top", "bottom", "left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	var main := VBoxContainer.new()
	main.add_theme_constant_override("separation", 9)
	margin.add_child(main)
	var header := HBoxContainer.new()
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
	body.add_theme_constant_override("separation", 8)
	main.add_child(body)
	canvas = GridCanvas.new()
	canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(canvas)
	canvas.selected.connect(_select)
	canvas.details_requested.connect(_focus_detail)
	sidebar = PanelContainer.new()
	sidebar.add_theme_stylebox_override("panel", Holo.frame("panel"))
	body.add_child(sidebar)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sidebar.add_child(scroll)
	details = VBoxContainer.new()
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details.add_theme_constant_override("separation", 8)
	scroll.add_child(details)
	inspector = Inspector.new()
	add_child(inspector)
	inspector.layer = layer + 10
	shade.resized.connect(_fit)
	get_window().size_changed.connect(_fit)
	shade.hide()
	_fit()


func _fit() -> void:
	sidebar.custom_minimum_size.x = clampf(shade.size.x * 0.30, 190, 400)
	if embedded:
		var metrics = Metrics.measure(get_viewport().get_visible_rect().size, Vector2(get_window().size))
		detail_size = metrics.font_pixels(17)
		sidebar.custom_minimum_size.x = maxf(sidebar.custom_minimum_size.x, shade.size.x * 0.34)
		for item in details.find_children("*", "Control", true, false):
			if item is Label or item is Button: item.add_theme_font_size_override("font_size", detail_size)
			if item is Button: item.custom_minimum_size.y = metrics.action_height(36)
		title.add_theme_font_size_override("font_size", metrics.font_pixels(22))
		overview_button.add_theme_font_size_override("font_size", detail_size)
		overview_button.custom_minimum_size.y = metrics.action_height(36)
	else: detail_size = 15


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
		details.remove_child(child)
		child.queue_free()
	var opportunities: int = state.skills.pending_disciplines
	var purchased: int = state.skills.ship_nodes(Graph.nodes())
	var milestone: int = state.SkillProgress.MILESTONE
	var limit: int = (state.SkillProgress.SHIP_DISCIPLINES.size() - 1) * milestone
	var next := mini(limit, (purchased / milestone + 1) * milestone)
	counters.text = "Level %d   ·   %d SP available   ·   Card upgrades · %d available" % [
		1 + state.skills.earned, state.skills.unspent, state.skills.upgrades]
	if opportunities > 0:
		counters.text += "   ·   %d discipline%s ready" % [opportunities, "" if opportunities == 1 else "s"]
	title.text = "Expedition Skill Grid" if region.is_empty() else Graph.Catalog.REGIONS[region].name
	overview_button.visible = not region.is_empty() or selecting_discipline
	if region.is_empty():
		if selecting_discipline:
			_label("Discipline Unlock", 20, details)
			_body("Select a discipline to inspect its tree and unlock its starting position.")
			for id in GridCanvas.REGIONS:
				if id not in state.skills.disciplines:
					_button(Graph.Catalog.REGIONS[id].ship, details, _select.bind(id))
			_button("Postpone", details, _overview)
		else:
			_label("Ship Disciplines", 20, details)
			_body("Select a discipline to inspect its nodes.")
			if purchased < limit:
				_body("%d / %d ship nodes toward the next milestone" % [purchased, next])
			if opportunities > 0:
				_button("Unlock a New Discipline", details, _choose_discipline, true)
			elif state.skills.disciplines.size() == 7:
				_body("All disciplines unlocked.")
		return
	var definition: Dictionary = Graph.Catalog.REGIONS[region]
	var unlocked: bool = region in state.skills.disciplines
	_label(definition.ship, 20, details)
	_body(definition.identity)
	if not unlocked:
		_body("Unlock ready" if opportunities > 0 else "Locked · Reach the next five-node ship milestone to unlock a discipline.")
		if opportunities > 0:
			_button("Unlock %s" % definition.ship, details, _unlock, true)
	var node: Dictionary = Graph.nodes().get(selected_id, {})
	if not node.is_empty():
		_show_node(node, unlocked)
	if not feedback.is_empty():
		_body(feedback)
	var zoom_row := HBoxContainer.new()
	details.add_child(zoom_row)
	_button("−", zoom_row, func(): canvas.magnify(0.82, canvas.size / 2.0))
	_button("+", zoom_row, func(): canvas.magnify(1.22, canvas.size / 2.0))
	_button("Reset", zoom_row, func():
		canvas.display(region)
		canvas.choice = selected_id
		canvas.digital_cursor = selected_id)


func _focus_detail() -> void:
	for control in details.get_children():
		if control is Button and not control.disabled:
			control.grab_focus()
			return


func _show_node(node: Dictionary, unlocked: bool) -> void:
	var name_label := _label(node.name, 22, details)
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if node.description != node.name: _body(node.description)
	if node.effect == "start":
		_body("Starting position available" if unlocked else "Requires discipline unlock")
		return
	if node.effect == "card":
		var card: Resource = Graph.cards()[node.card]
		_body("Tier %d · %d %s" % [card.tier, card.cost, card.family.capitalize()])
		_button("Preview Card", details, func(): inspector.present(card, null, true))
	if state.skills.purchased.has(node.id):
		var choice: String = state.skills.choices.get(node.id, "")
		if embedded and node.effect == "card":
			_button("View in Tactical Archive", details, archive_requested.emit.bind(node.card))
		_body("Purchased" if choice.is_empty() else "Purchased · +1 " + choice.capitalize())
		return
	_body("1 SP · +1 card upgrade")
	if not unlocked:
		_body("Requires discipline unlock")
		return
	if not state.skills.accessible(node, Graph.nodes()):
		for id in node.get("requires", []):
			if not state.skills.purchased.has(id): _body("Requires " + str(Graph.nodes()[id].name))
		var route := connecting_route(node.id)
		if route.is_empty():
			_body("Requires a connected purchased node")
		else:
			_body("One connecting route · %d SP" % (route.size() - 1))
			_button("Hide route" if not canvas.route.is_empty() else "Trace route", details, func():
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
	if state.skills.unspent == 0: _body("Earn a Skill Point to purchase this node.")
	var allowed: bool = state.skills.unspent > 0 and state.can_manage_progression()
	if node.effect == "production_choice":
		for family in state.PRODUCTION:
			_button("+1 " + family.capitalize(), details, _purchase.bind(family), true).disabled = not allowed
	else:
		var purchase := _button("Purchase Node", details, _purchase.bind(""), true)
		purchase.name = "PurchaseNode"
		purchase.disabled = not allowed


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
	var label := _label(value, detail_size, details)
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
