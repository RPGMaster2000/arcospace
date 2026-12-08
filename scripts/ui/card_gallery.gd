extends VBoxContainer

# RESPONSIBILITY: Display a filterable, scrollable card gallery and emit the selected identity.
signal card_selected(card: Resource)
const Motion = preload("res://scripts/ui/holographic/motion.gd")
const Accent = preload("res://scripts/ui/battle_signal.gd")
const Holo = preload("res://scripts/ui/holographic/skin.gd")
const Portrait = preload("res://scripts/ui/card_portrait.gd")
const Scroll = preload("res://scripts/ui/encounter_scroll.gd")
const Style = preload("res://scripts/ui/encounter_presentation.gd")
var cards: Array[Resource] = []
var visible_cards: Array[Resource] = []
var category: String = "All"
var archive_layout := false
var archive_compact := false
var offer_layout := false
var compact_offers := false
var ownership: Dictionary = {}
var acquisition_order := {}
var prices: Dictionary = {}
var balance := 0
var empty: Label
var show_toolbar: bool = true
var inspection_enabled: bool = true
var selected_identity: String = ""
var sort_mode: int = 0
var filters: HFlowContainer
var sorting: OptionButton
var scroll: ScrollContainer
var clearance: MarginContainer
var grid: GridContainer
var count: Label


func _ready() -> void:
	add_theme_constant_override("separation", 14)
	filters = HFlowContainer.new()
	filters.add_theme_constant_override("h_separation", 8)
	add_child(filters)
	filters.visible = show_toolbar
	for value in ["All", "Attack", "Defense", "Production", "Utility", "Trap"]:
		var button = Button.new()
		button.text = value
		button.toggle_mode = true
		button.button_pressed = value == category
		button.custom_minimum_size = Vector2(92, 48)
		Style.action(button)
		filters.add_child(button)
		button.pressed.connect(set_category.bind(value))
	sorting = OptionButton.new()
	sorting.custom_minimum_size = Vector2(140, 48)
	sorting.tooltip_text = "Sort cards"
	Style.action(sorting)
	for value in ["Name", "Cost", "Rarity", "Family"]:
		sorting.add_item(value)
	sorting.item_selected.connect(
		func(index):
			sort_mode = index
			scroll.scroll_vertical = 0
			rebuild()
	)
	filters.add_child(sorting)
	count = Label.new()
	count.add_theme_color_override("font_color", Holo.DEFAULT.muted)
	count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	count.add_theme_font_size_override("font_size", 18)
	filters.add_child(count)
	scroll = Scroll.new()
	scroll.explicit_touch_drag = true
	# Keep the scrollbar out of the card edges and selection accents.
	scroll.add_theme_constant_override("h_separation", 10)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(scroll)
	grid = GridContainer.new()
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 18)
	var centering = CenterContainer.new()
	centering.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	centering.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	scroll.add_child(centering)
	clearance = MarginContainer.new()
	clearance.add_theme_constant_override("margin_top", 6)
	clearance.add_theme_constant_override("margin_bottom", 6)
	centering.add_child(clearance)
	var content := VBoxContainer.new()
	clearance.add_child(content)
	content.add_child(grid)
	empty = Label.new()
	empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	empty.add_theme_font_size_override("font_size", 19)
	empty.add_theme_color_override("font_color", Holo.DEFAULT.muted)
	content.add_child(empty)
	scroll.resized.connect(_fit)
	scroll.get_v_scroll_bar().value_changed.connect(func(_value): _materialize_visible())
	visibility_changed.connect(func():
		if is_visible_in_tree() and archive_layout: _materialize_visible.call_deferred())
	rebuild()


static func matches(card: Resource, value: String) -> bool:
	return matches_effects(card.effects, value) or (value == "Utility" and card.play_again)


static func matches_effects(effects: Dictionary, value: String) -> bool:
	var conditional: Dictionary = effects.get("conditional", {})
	if (
		not conditional.is_empty()
		and (
			matches_effects(conditional.get("then", {}), value)
			or matches_effects(conditional.get("else", {}), value)
		)
	):
		return true
	var persistent: String = effects.get("persistent", {}).get("kind", "")
	var trap: Dictionary = effects.get("trap", {})
	var trap_kind: String = trap.get("kind", "")
	match value:
		"Trap":
			return not trap.is_empty()
		"Attack":
			return (
				effects.has("damage")
				or effects.has("break_shields")
				or effects.has("shield_collapse")
				or effects.has("shield_collapse_below")
				or effects.has("retaliation")
				or persistent in ["attack_bonus", "penetration", "scheduled_damage"]
				or int(trap.get("strike", 0)) > 0 or trap_kind in ["salvo", "pursuit", "reflect"]
			)
		"Defense":
			return (int(effects.get("hull", 0)) > 0 or int(effects.get("shields", 0)) > 0 or effects.has("swap_shields")
				or persistent in ["shield_bonus", "hull_guard", "production_guard", "scheduled_shields"]
				or trap_kind in ["screen", "plating", "counter", "agent"] or (trap_kind == "emergency" and trap.has("strike")))
		"Production":
			return (
				effects.has("production_other")
				or effects.has("synthesizer")
				or effects.has("reactor")
				or effects.has("quarters")
				or effects.has("enemy_production")
				or effects.has("sabotage") or effects.has("random_sabotage")
				or persistent in ["production_boost", "production_jam", "production_guard"]
				or (trap.has("strike") and trap_kind in ["salvage", "agent", "counter"])
			)
		"Utility":
			return (
				effects.has("drain")
				or effects.has("steal")
				or effects.has("sabotage")
				or effects.has("random_sabotage")
				or effects.has("random_gain")
				or effects.has("random_gain_other")
				or effects.has("random_gain_range_other")
				or effects.has("materials")
				or effects.has("energy")
				or effects.has("crew")
				or effects.has("swap_resource")
				or effects.has("hand_tactic") or effects.has("materials_from_shields") or effects.has("energy_on_shield_break")
				or persistent in ["tax", "discount", "repair_block", "shield_suppression", "scheduled_gain"]
				or trap_kind in ["reserve", "salvage", "reclaim", "absorb", "agent", "counter"]
				or (trap_kind == "emergency" and not trap.has("strike"))
				or effects.has("enemy_production")
			)
	return true


func set_cards(values: Array, anchor: Dictionary = {}, keep_visible: String = "") -> void:
	cards.assign(values)
	if is_node_ready():
		if anchor.is_empty(): scroll.scroll_vertical = 0
		rebuild()
		if not anchor.is_empty(): _restore_anchor(anchor, keep_visible, grid.get_child(0) if grid.get_child_count() > 0 else null)


func scroll_anchor() -> Dictionary:
	var top := scroll.get_global_rect().position.y
	for portrait in grid.get_children():
		var bounds: Rect2 = portrait.get_global_rect()
		if bounds.end.y > top:
			return {"card":portrait.card_data.identity_key(), "offset":bounds.position.y - top, "scroll":scroll.scroll_vertical}
	return {"scroll":scroll.scroll_vertical}


func _restore_anchor(anchor: Dictionary, keep_visible: String, first: Control) -> void:
	# Grid dimensions settle after the rebuilt portraits and scroll bars are laid out.
	await get_tree().process_frame
	if not is_instance_valid(first) or first.get_parent() != grid: return
	await get_tree().process_frame
	if not is_instance_valid(first) or first.get_parent() != grid: return
	var top := scroll.get_global_rect().position.y
	var restored: int = anchor.scroll
	var selected: Control
	for portrait in grid.get_children():
		var id: String = portrait.card_data.identity_key()
		if id == anchor.get("card", ""):
			restored = scroll.scroll_vertical + roundi(portrait.get_global_rect().position.y - top - anchor.offset)
		if id == keep_visible: selected = portrait
	if is_instance_valid(selected):
		var bounds: Rect2 = selected.get_global_rect()
		var relative := bounds.position.y - top + scroll.scroll_vertical
		restored = clampi(restored, ceili(relative + bounds.size.y - scroll.size.y), floori(relative))
	scroll.scroll_vertical = maxi(0, restored)


func set_category(value: String) -> void:
	category = value
	for child in filters.get_children():
		if child is Button and not child is OptionButton:
			child.button_pressed = child.text == value
	scroll.scroll_vertical = 0
	rebuild()


func rebuild() -> void:
	for child in grid.get_children():
		grid.remove_child(child)
		child.queue_free()
	visible_cards.clear()
	for card in cards:
		if matches(card, category):
			visible_cards.append(card)
	if not offer_layout: visible_cards.sort_custom(
		func(a, b):
			if sort_mode == 4:
				var a_index: int = acquisition_order.get(a.identity_key(), -1)
				var b_index: int = acquisition_order.get(b.identity_key(), -1)
				if a_index != b_index: return a_index > b_index
				return a.card_name < b.card_name
			var first = [a.card_name, a.cost, a.tier, a.family, 0, -a.cost][sort_mode]
			var second = [b.card_name, b.cost, b.tier, b.family, 0, -b.cost][sort_mode]
			return a.card_name < b.card_name if first == second else first < second
	)
	for card in visible_cards:
		var portrait = Portrait.new()
		portrait.deferred_face = archive_layout
		portrait.archive_markers = archive_layout
		portrait.card_data = card
		portrait.inspection_enabled = inspection_enabled
		if archive_layout:
			portrait.inspect_in_gallery = func():
				if not scroll.allows_activation(): return true
				card_selected.emit(card)
				return true
		portrait.collection_status = ownership.get(card.identity_key(), "")
		if prices.has(card.identity_key()):
			portrait.price = prices[card.identity_key()]
			portrait.unavailable_offer = portrait.price < 0
			portrait.purchase_balance = balance
		grid.add_child(portrait)
		portrait.pressed.connect(
			func():
				if scroll.allows_activation():
					card_selected.emit(card)
		)
	select_identity(selected_identity)
	count.text = "%d / %d cards" % [visible_cards.size(), cards.size()]
	empty.visible = visible_cards.is_empty()
	empty.text = "No cards in this collection" if cards.is_empty() else "No cards match this filter"
	_fit.call_deferred()


func set_archive_spacing(embedded: bool) -> void:
	var spacing := 10 if embedded else 18
	grid.add_theme_constant_override("h_separation", spacing)
	grid.add_theme_constant_override("v_separation", spacing)
	for side in ["top", "bottom"]:
		clearance.add_theme_constant_override("margin_" + side, 5 if embedded else 6)


func _fit() -> void:
	if not is_instance_valid(grid):
		return
	# Reserve the scrollbar gutter even when filtering makes it temporarily unnecessary.
	var gutter: float = scroll.get_v_scroll_bar().get_combined_minimum_size().x + scroll.get_theme_constant("h_separation")
	var width := maxf(1.0, scroll.size.x - maxf(16.0, gutter))
	var gap := float(grid.get_theme_constant("h_separation"))
	var columns := maxi(1, floori((width + gap) / (190.0 + gap)))

	if offer_layout:
		columns = mini(maxi(1, visible_cards.size()), maxi(1, floori((width + gap) / 157.0)))
	grid.columns = columns
	var ratio := minf(1.08 if offer_layout else 1.0, (width - gap * (columns - 1)) / (198.0 * columns))
	if archive_layout and archive_compact:
		ratio = minf(ratio, maxf(0.82, (scroll.size.y - 36) / 294.0))
	if offer_layout:
		var minimum := 0.56 if compact_offers else 0.70
		ratio = minf(ratio, maxf(minimum, (scroll.size.y - (39 if not prices.is_empty() else 12)) / 294.0))
	for portrait in grid.get_children():
		portrait.set_card_scale(clampf(ratio, 0.56 if compact_offers else 0.65, 1.5 if archive_compact else 1.08))
	if archive_layout: _materialize_visible.call_deferred()


func _materialize_visible() -> void:
	if not archive_layout or not is_visible_in_tree() or not is_instance_valid(grid): return
	if grid.get_child_count() == 0: return
	# Scrollbar signals precede the container's new global transforms. Address rows
	# in content coordinates so a restored scroll offset loads its faces immediately.
	var first_card: Control = grid.get_child(0)
	var row_height := maxf(1, first_card.get_combined_minimum_size().y + grid.get_theme_constant("v_separation"))
	var first_row := maxi(0, floori((scroll.scroll_vertical - 100.0) / row_height))
	var last_row := floori((scroll.scroll_vertical + scroll.size.y + 100.0) / row_height)
	for index in range(first_row * grid.columns, mini(grid.get_child_count(), (last_row + 1) * grid.columns)):
		grid.get_child(index).materialize()


func reveal_visible() -> void:
	var seconds := Motion.duration(0.27)
	if seconds <= 0.0 or not is_visible_in_tree(): return
	_fit()
	var cards_per_row := grid.columns
	var row_extent := maxf(1, grid.get_child(0).custom_minimum_size.y + grid.get_theme_constant("v_separation")) if grid.get_child_count() > 0 else 1.0
	var limit := mini(grid.get_child_count(), cards_per_row * maxi(1, ceili(scroll.size.y / row_extent)))
	for index in limit:
		var portrait: Control = grid.get_child(index)
		portrait.modulate.a = 0.0
		var animation := Motion.start(portrait, &"gallery_reveal")
		var delay := index * (0.052 if offer_layout else 0.020)
		animation.tween_property(portrait, "modulate:a", 1.0, seconds).set_delay(delay)
		if offer_layout:
			var card: Resource = portrait.card_data
			var ink := Holo.family(card.family)
			if card.tier == 2: ink = Holo.DEFAULT.rarity_two
			if card.tier == 3: ink = Holo.DEFAULT.rarity_three
			animation.parallel().tween_callback(Accent.sweep.bind(portrait.rendering, ink,
				Motion.duration(0.24, card.tier > 1))).set_delay(delay + 0.05)


func set_interaction_enabled(enabled: bool) -> void:
	scroll.set_process_input(enabled)
	scroll.touch_index = -1
	scroll.dragged = false


func select_identity(key: String) -> void:
	selected_identity = key
	for portrait in grid.get_children():
		portrait.set_selected(portrait.card_data.identity_key() == key)
