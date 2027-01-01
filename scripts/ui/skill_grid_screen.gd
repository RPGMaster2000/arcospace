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
const Portrait = preload("res://scripts/ui/card_portrait.gd")
const Icons = preload("res://scripts/ui/skill_icons.gd")
const Reward = preload("res://scripts/ui/skill_reward_model.gd")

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
var reward_portrait: Button
var reward_kind := ""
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
	detail_scroll.resized.connect(_fit_reward_portrait)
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
		# The battle card is an independent renderer with its own typography.
		if is_instance_valid(reward_portrait) and (item == reward_portrait or reward_portrait.is_ancestor_of(item)): continue
		if item is Label or item is Button:
			var role: String = item.get_meta("reward_font", "")
			var font_size := detail_size
			if item is Label and item in heading_nodes: font_size = Density.font(metrics, "heading")
			match role:
				"hero": font_size = metrics.font_pixels(42, 28)
				"value": font_size = Density.font(metrics, "value")
				"caption": font_size = Density.font(metrics, "metadata")
			item.add_theme_font_size_override("font_size", font_size)
		if item is Button:
			item.custom_minimum_size.y = Density.action(metrics) if embedded else 36
	for button in tools.get_children():
		button.custom_minimum_size.x = Density.action(metrics) if embedded else 36
	title.add_theme_font_size_override("font_size", Density.font(metrics, "label") if embedded else 22)
	title.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING if embedded else TextServer.OVERRUN_TRIM_ELLIPSIS
	_place_tools()
	_fit_reward_portrait.call_deferred()


func _fit_reward_portrait() -> void:
	if not is_instance_valid(reward_portrait) or not reward_portrait.is_inside_tree(): return
	# Width determines readable scale; on short displays the reward body scrolls
	# instead of shrinking the actual battle-card text to a thumbnail.
	var width := minf(detail_scroll.size.x, sidebar.custom_minimum_size.x - 2.0 * Density.FRAME)
	if width <= 30.0: return
	var target := clampf((width - 18.0) / 198.0, 0.32, 1.24)
	var height_scale := maxf(0.66, (detail_scroll.size.y - 78.0) / 294.0)
	reward_portrait.set_card_scale(minf(target, height_scale))


func _place_tools() -> void:
	tools.position = Vector2(maxf(6, canvas.size.x - tools.size.x - 8), 8)


func _reset_view() -> void:
	canvas.display(region)
	canvas.choice = selected_id
	canvas.digital_cursor = selected_id


func present(expedition: Resource) -> void:
	previous_focus = get_viewport().gui_get_focus_owner()
	var new_expedition := state != expedition
	state = expedition
	canvas.state = state
	open_progression_view(new_expedition)
	Motion.open_window(shade)
	canvas.grab_focus()


# The progression ledger already stores purchase order in its saved array.
# Restore the most recent committed node without any extra save fields.
func open_progression_view(new_expedition := false) -> void:
	if new_expedition: canvas.clear_unlock_feedback()
	if state.skills.purchased.is_empty():
		_overview()
		return
	var last: String = state.skills.purchased.keys().back()
	var node: Dictionary = Graph.nodes().get(last, {})
	if node.is_empty():
		_overview()
		return
	region = node.region
	selected_id = last
	selecting_discipline = false
	feedback = ""
	canvas.display(region)
	canvas.focus_on(last)
	_refresh()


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
	reward_portrait = null
	reward_kind = ""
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
					_button(Graph.Catalog.REGIONS[id].ship, content, _select.bind(id))
			_button("Postpone", details, _overview)
		else:
			_show_development(purchased, next, limit)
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
		if not node.is_empty() and node.effect != "start": _show_node(node)
		else: _show_discipline(definition)
		_status("Unlock available" if opportunities > 0 else "Locked · Reach the next five-node ship milestone.", Holo.DEFAULT.reward if opportunities > 0 else Holo.DEFAULT.muted)
		if opportunities == 0 and purchased < limit: _milestone(purchased, next)
		if opportunities > 0:
			_button("Unlock Discipline", details, _unlock, true).disabled = not state.can_manage_progression()
	elif not node.is_empty():
		_show_node(node)
	if not feedback.is_empty():
		_status(feedback, Holo.DEFAULT.friendly)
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


# Reward-first presentation. No purchase/graph state is owned by this panel.
func _status(value: String, tint: Color) -> Label:
	var item := _label(value, detail_size, content)
	item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	item.add_theme_color_override("font_color", tint)
	return item


func _reward_label(value: String, role: String, parent: Control, tint: Color) -> Label:
	var item := _label(value, detail_size, parent)
	item.set_meta("reward_font", role)
	item.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	item.add_theme_color_override("font_color", tint)
	item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return item


func _hero(icon_key: String, value: String, descriptor: String, tint: Color) -> void:
	var panel := PanelContainer.new()
	var frame := Holo.frame("reward", tint)
	frame.set_content_margin_all(8)
	panel.add_theme_stylebox_override("panel", frame)
	content.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 2)
	panel.add_child(column)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	column.add_child(row)
	var icon := TextureRect.new()
	icon.texture = Icons.texture(icon_key)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(42, 42)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.modulate = tint
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(icon)
	var label := _reward_label(value, "value" if value.contains("/") else "hero", row, tint)
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_reward_label(descriptor, "value", column, Holo.DEFAULT.text)


func _comparison(before: int, after: int, key: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	content.add_child(row)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(left)
	_reward_label(str(before), "value", left, Holo.DEFAULT.muted)
	_reward_label("Current", "caption", left, Holo.DEFAULT.muted)
	var arrow := _reward_label("→", "value", row, Holo.DEFAULT.edge)
	arrow.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(right)
	_reward_label(str(after), "value", right, Holo.family(key))
	_reward_label("After purchase", "caption", right, Holo.DEFAULT.text)


func _progress_bar(value: int, total: int, tint: Color) -> void:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.max_value = maxi(1, total)
	bar.value = value
	bar.custom_minimum_size.y = 8
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var background := StyleBoxFlat.new()
	background.bg_color = Color("172735")
	var fill := StyleBoxFlat.new()
	fill.bg_color = tint
	bar.add_theme_stylebox_override("background", background)
	bar.add_theme_stylebox_override("fill", fill)
	content.add_child(bar)


func _milestone(purchased: int, next: int) -> void:
	_status("Next discipline · %d ship nodes remaining" % (next - purchased), Holo.DEFAULT.edge)
	var size: int = state.SkillProgress.MILESTONE
	_progress_bar(purchased - (next - size), size, Holo.DEFAULT.edge)


func _bonus_summary(bonuses: Dictionary) -> void:
	if bonuses.is_empty():
		_body("No permanent stat bonuses acquired yet.")
		return
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 5)
	grid.add_theme_constant_override("v_separation", 5)
	content.add_child(grid)
	for key in Graph.STAT_LABELS:
		if not bonuses.has(key): continue
		var cell := VBoxContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(cell)
		_reward_label("+%d" % bonuses[key], "value", cell, Holo.family(key))
		_reward_label(Graph.STAT_LABELS[key].replace("Starting ", ""), "caption", cell, Holo.DEFAULT.text)


func _show_development(purchased: int, next: int, limit: int) -> void:
	reward_kind = "overview"
	_heading("Development")
	_hero("card", str(state.skills.purchased.size()), "Nodes acquired", Holo.DEFAULT.edge)
	_body("Level %d · %d SP available" % [1 + state.skills.earned, state.skills.unspent])
	_status("Disciplines · %d / 7" % state.skills.disciplines.size(), Holo.DEFAULT.text)
	_progress_bar(state.skills.disciplines.size(), 7, Holo.DEFAULT.edge)
	if purchased < limit and state.skills.pending_disciplines == 0: _milestone(purchased, next)
	_heading("Permanent stat bonuses")
	_bonus_summary(state.skill_bonuses())


func _show_discipline(definition: Dictionary) -> void:
	reward_kind = "discipline"
	_heading(definition.ship)
	_body(definition.identity)
	var summary := Reward.discipline(state, region)
	var tint := Color(definition.color)
	_hero("card", "%d / %d" % [summary.purchased, summary.total], "Nodes acquired", tint)
	_progress_bar(summary.purchased, summary.total, tint)
	_status("%d / %d card rewards · %d passives acquired" % [summary.cards, summary.card_total, summary.passives], Holo.DEFAULT.text)
	if region in state.skills.disciplines:
		_heading("Discipline stat bonuses")
		_bonus_summary(summary.bonuses)


func _card_reward(node: Dictionary, activity: int) -> void:
	reward_kind = "card"
	var card: Resource = Graph.cards()[node.card]
	if activity == GridCanvas.NodeState.PURCHASED:
		for owned in state.owned_cards():
			if owned.identity_key() == node.card: card = owned
	var row := CenterContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_child(row)
	reward_portrait = Portrait.new()
	reward_portrait.name = "RewardCard"
	reward_portrait.card_data = card
	reward_portrait.card_scale = 0.55
	reward_portrait.inspection_enabled = false
	reward_portrait.pressed.connect(func(): inspector.present(card, null, true))
	reward_portrait.tooltip_text = "Inspect full card"
	row.add_child(reward_portrait)
	# The portrait itself is the preview. Activating it is optional magnification.
	if activity == GridCanvas.NodeState.PURCHASED:
		_status("Owned · " + ("Equipped" if state.card_equipped(node.card) else "In collection"), Holo.DEFAULT.friendly)
		if embedded: _button("View in Archive", details, archive_requested.emit.bind(node.card))
	else:
		_body("New card added to your collection.")
	_fit_reward_portrait.call_deferred()


func _show_node(node: Dictionary) -> void:
	var activity := GridCanvas.node_state(state, node, Graph.nodes())
	var status: String = ["Unavailable", "Reachable · Requires 1 SP", "Available", "Purchased", "Starting position"][activity]
	if node.effect == "start":
		_show_discipline(Graph.Catalog.REGIONS[region])
		return
	_heading(node.name)
	var tint := GridCanvas.state_ink(activity)
	_status(status, tint.lightened(0.35) if activity == GridCanvas.NodeState.DORMANT else tint)
	var owned: bool = activity == GridCanvas.NodeState.PURCHASED
	match String(node.effect):
		"card":
			_card_reward(node, activity)
		"stat":
			reward_kind = "stat"
			var key: String = node.stat
			var value := Reward.permanent_value(state, key)
			_hero(key, "+%d" % node.amount, Graph.STAT_LABELS[key], Holo.family(key))
			if owned: _status("Included in current total · %d" % value, Holo.DEFAULT.friendly)
			else: _comparison(value, value + int(node.amount), key)
			_body("Permanent Hull capacity." if key == "hull_capacity" else ("Additional production each turn." if key in state.PRODUCTION else "Permanent battle-start bonus."))
		"production_choice":
			reward_kind = "production_choice"
			_hero("reactor", "+%d" % node.amount, "Starting production", Holo.DEFAULT.edge)
			if owned:
				var chosen: String = state.skills.choices.get(node.id, "")
				_status("%s · Included in current total" % Graph.STAT_LABELS.get(chosen, chosen), Holo.DEFAULT.friendly)
			else:
				for key in state.PRODUCTION:
					var value := Reward.permanent_value(state, key)
					_body("%s    %d → %d" % [Graph.STAT_LABELS[key], value, value + int(node.amount)])
		"victory_salvage", "victory_repair":
			reward_kind = "expedition"
			_hero(node.icon, "+%d" % node.amount, "Salvage" if node.effect == "victory_salvage" else "Hull repair", Holo.family(node.icon))
			_body(node.description)
		_:
			reward_kind = "passive"
			var readout := Reward.passive_readout(node)
			_hero(node.icon, readout.value, readout.label, Holo.family(node.icon))
			_body(node.description)
	if owned or node.region not in state.skills.disciplines: return
	if activity == GridCanvas.NodeState.DORMANT:
		if not state.can_manage_progression():
			_body("Finish the current encounter or reward choice to develop the ship.")
			return
		var required: Array = node.get("requires", []).filter(func(id): return not state.skills.purchased.has(id))
		if not required.is_empty():
			for id in required: _status("Requires " + str(Graph.nodes()[id].name), Holo.DEFAULT.warning)
			return
		var route := connecting_route(node.id)
		if route.is_empty():
			_body("Requires a connected purchased node")
		else:
			var cost := route.size() - 1
			_status("Planned route · %d SP · %d available" % [cost, state.skills.unspent], Holo.DEFAULT.edge)
			_progress_bar(mini(cost, state.skills.unspent), cost, Holo.DEFAULT.edge)
			_body("Route requires %d more SP." % maxi(0, cost - state.skills.unspent) if state.skills.unspent < cost else "Enough SP for the traced route.")
			_button("Hide route" if not canvas.route.is_empty() else "Trace route", content, func():
				if canvas.route.is_empty(): canvas.route.assign(route)
				else: canvas.route.clear()
				canvas.queue_redraw()
				_refresh())
		return
	# Keep the bonus and purchase action outside the scroll area.
	_reward_label("+1 card upgrade on purchase", "caption", details, Holo.DEFAULT.reward)
	if activity != GridCanvas.NodeState.AVAILABLE: return
	if node.effect == "production_choice":
		var choices := HFlowContainer.new()
		choices.add_theme_constant_override("v_separation", 3)
		choices.add_theme_constant_override("h_separation", 4)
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
		canvas.discipline_unlocked(region)
		Sound.play(&"upgrade_acquired", self)
		_refresh()
		Motion.stop(title, &"unlocked")
		title.modulate = Color.WHITE
		var duration := Motion.duration(0.65, true)
		if duration > 0.0:
			title.modulate = Color(Graph.Catalog.REGIONS[region].color).lightened(0.4)
			var tween := Motion.start(title, &"unlocked")
			tween.tween_property(title, "modulate:a", 0.5, duration * 0.35)
			tween.tween_property(title, "modulate", Color.WHITE, duration * 0.65)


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
