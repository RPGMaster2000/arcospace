extends CanvasLayer

const Holo = preload("res://scripts/ui/holographic/skin.gd")
const HoloMotion = preload("res://scripts/ui/holographic/motion.gd")

# RESPONSIBILITY: Present owned card identities, capacity and inspection without modifying the deck.
signal closed
var embedded := false
const Portrait = preload("res://scripts/ui/card_portrait.gd")
const Sound = preload("res://scripts/audio/sfx.gd")
const Density = preload("res://scripts/ui/command_center_density.gd")
const Metrics = preload("res://scripts/ui/responsive_metrics.gd")
var split := HBoxContainer.new()
var browse := VBoxContainer.new()
var dossier := VBoxContainer.new()
var detail_scroll := ScrollContainer.new()
var standalone_frame: StyleBox
var embedded_frame := StyleBoxEmpty.new()
var preview_row := HBoxContainer.new()
var preview: Button
var effect_text := RichTextLabel.new()
const EffectText = preload("res://scripts/ui/card_effect_text.gd")
var keyword := LineEdit.new()
var family_filter := OptionButton.new()
var tier_filter := OptionButton.new()
var category_filter := OptionButton.new()
var advanced := HFlowContainer.new()
var swap_cancelled := false
var outgoing_face: Button
var filter_button: Button
var cancel_swap: Button
var summary_button: Button
const Composition = preload("res://scripts/ui/deck_composition.gd")
const Safe = preload("res://scripts/ui/card_screen_margins.gd")
const Gallery = preload("res://scripts/ui/card_gallery.gd")
const Inspector = preload("res://scripts/ui/card_inspector.gd")
const Library = preload("res://scripts/cards/card_library.gd")
const Style = preload("res://scripts/ui/encounter_presentation.gd")
const Graph = preload("res://scripts/expedition/skill_graph.gd")
var shade: ColorRect
var gallery: VBoxContainer
var inspector: CanvasLayer
var title: Label
var return_button: Button
var previous_focus: Control
var composition: VBoxContainer
var margin: MarginContainer
var frame: PanelContainer
var expedition: Resource
var collection_filter: OptionButton
var selection: Label
var equip_button: Button
var upgrade_button: Button
var inspect_button: Button
var swap_list: OptionButton
var management: VBoxContainer
var current_card: Resource
var feedback: Label


func _ready() -> void:
	layer = 110
	shade = ColorRect.new()
	shade.color = Holo.DEFAULT.surface_depth
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	margin = MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.add_child(margin)
	frame = Safe.framed_content(margin, 18, 16)
	standalone_frame = frame.get_theme_stylebox("panel")
	embedded_frame.set_content_margin_all(4)
	shade.resized.connect(_fit_surface)
	_fit_surface()
	var column = VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	frame.add_child(column)
	var header = HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	column.add_child(header)
	title = Label.new()
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_font_override("font", Style.UI_FONT)
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.add_theme_color_override("font_color", Holo.DEFAULT.edge)
	header.add_child(title)
	return_button = Button.new()
	return_button.text = "Return"
	return_button.custom_minimum_size = Vector2(140, 52)
	Style.action(return_button)
	return_button.pressed.connect(_request_dismiss)
	header.add_child(return_button)
	composition = Composition.new()
	column.add_child(composition)
	management = VBoxContainer.new()
	management.add_theme_constant_override("separation", 4)
	column.add_child(management)
	var filters := HBoxContainer.new()
	management.add_child(filters)
	collection_filter = OptionButton.new()
	for caption in ["Owned Cards", "Skill Cards", "Merchant Pool", "Equipped", "Upgradeable"]:
		collection_filter.add_item(caption)
	filters.add_child(collection_filter)
	collection_filter.item_selected.connect(func(_index): _show_collection())
	selection = Label.new()
	selection.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	selection.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	filters.add_child(selection)
	var actions := HFlowContainer.new()
	management.add_child(actions)
	inspect_button = _management_button("Inspect", actions, _inspect)
	equip_button = _management_button("Equip", actions, _equip)
	swap_list = OptionButton.new()
	swap_list.custom_minimum_size.x = 130
	swap_list.fit_to_longest_item = false
	swap_list.item_selected.connect(_swap_selected)
	actions.add_child(swap_list)
	upgrade_button = _management_button("Upgrade", actions, _upgrade)
	feedback = Label.new()
	feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	feedback.hide()
	management.add_child(feedback)
	management.hide()
	gallery = Gallery.new()
	gallery.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(gallery)
	column.add_child(split)
	split.add_theme_constant_override("separation", 20)
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_child(browse)
	browse.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	browse.size_flags_stretch_ratio = 1.4
	filters.reparent(browse)
	selection.reparent(dossier)
	keyword.placeholder_text = "Search"
	keyword.tooltip_text = "Search card names, effects and tags"
	keyword.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	keyword.clear_button_enabled = true
	filters.add_child(keyword)
	keyword.text_changed.connect(func(_value): _show_collection())
	filter_button = _management_button("Filters", filters, func(): advanced.visible = filter_button.button_pressed)
	filter_button.toggle_mode = true
	filter_button.accessibility_name = "Advanced card filters"
	browse.add_child(advanced)
	for options in [[family_filter, ["All families", "Materials", "Energy", "Crew"]],
			[tier_filter, ["All tiers", "Tier I", "Tier II", "Tier III"]],
			[category_filter, ["All effects", "Attack", "Defense", "Production", "Utility", "Trap"]]]:
		var select: OptionButton = options[0]
		for option in options[1]: select.add_item(option)
		advanced.add_child(select)
		select.item_selected.connect(func(_i): _show_collection())
	gallery.sorting.reparent(advanced)
	advanced.hide()
	split.add_child(dossier)
	dossier.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dossier.add_child(detail_scroll)
	detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	detail_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail_scroll.add_child(preview_row)
	preview_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview_row.add_theme_constant_override("separation", 12)
	preview_row.add_child(effect_text)
	effect_text.bbcode_enabled = true
	effect_text.scroll_active = false
	effect_text.fit_content = true
	effect_text.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	effect_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	effect_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	management.reparent(dossier)
	cancel_swap = _management_button("Cancel swap", actions, func():
		swap_cancelled = true
		feedback.hide()
		_refresh_management())
	summary_button = _management_button("Deck composition", browse, func(): composition.visible = not composition.visible)
	summary_button.toggle_mode = true
	summary_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	summary_button.tooltip_text = "Show deck composition"
	summary_button.accessibility_name = summary_button.tooltip_text
	split.hide()
	inspector = Inspector.new()
	add_child(inspector)
	inspector.opened.connect(func(): gallery.set_interaction_enabled(false))
	inspector.closed.connect(func(): gallery.set_interaction_enabled(true))
	gallery.card_selected.connect(_select)
	get_window().size_changed.connect(_fit_archive)
	detail_scroll.resized.connect(_scale_preview)
	shade.hide()


func show_ship(ship: Resource) -> void:
	show_cards(
		ship.starting_cards if not ship.starting_cards.is_empty() else Library.CARDS,
		ship.ship_name + " · Starting Deck"
	)


func show_cards(values: Array, caption: String, capacity: int = 0, over_reward: bool = false) -> void:
	expedition = null
	_fit_surface()
	gallery.archive_layout = false
	gallery.archive_compact = false
	gallery.sorting.custom_minimum_size = Vector2(140, 48)
	gallery.sorting.remove_theme_font_size_override("font_size")
	split.hide()
	var column := frame.get_child(0)
	if gallery.get_parent() != column: gallery.reparent(column)
	if composition.get_parent() != column: composition.reparent(column)
	column.move_child(composition, 1)
	composition.show()
	if gallery.sorting.get_parent() != gallery.filters: gallery.sorting.reparent(gallery.filters)
	gallery.filters.show()
	management.hide()
	if not shade.visible:
		previous_focus = get_viewport().gui_get_focus_owner()
	inspector.dismiss()
	layer = 150 if over_reward else 110
	inspector.layer = layer + 10
	title.text = caption
	composition.show_roles = false
	composition.display(values, capacity)
	gallery.ownership.clear()
	gallery.set_cards(values)
	HoloMotion.open_window(shade)
	_reveal_cards.call_deferred()
	return_button.grab_focus()


func show_expedition(state: Resource, over_offer := false) -> void:
	if not embedded: previous_focus = get_viewport().gui_get_focus_owner()
	expedition = state
	gallery.archive_layout = embedded
	layer = 150 if over_offer else 110
	inspector.layer = 160 if over_offer else 125
	title.text = state.ship().ship_name + " · Tactical Archive"
	if gallery.get_parent() != browse: gallery.reparent(browse)
	browse.move_child(gallery, 2)
	if gallery.sorting.get_parent() != advanced: gallery.sorting.reparent(advanced)
	gallery.filters.hide()
	if composition.get_parent() != browse: composition.reparent(browse)
	composition.visible = summary_button.button_pressed
	collection_filter.select(0)
	keyword.clear()
	for select in [family_filter, tier_filter, category_filter]: select.select(0)
	gallery.category = "All"
	split.show()
	_fit_surface()
	_fit_archive()
	management.show()
	HoloMotion.open_window(shade)
	_show_collection()
	if not embedded: return_button.grab_focus()


func _fit_surface() -> void:
	if embedded: Safe.apply(margin, 0, Vector4.ZERO)
	else: Safe.fit(margin, 20)
	frame.add_theme_stylebox_override("panel", embedded_frame if embedded else standalone_frame)
	var header := frame.get_child(0).get_child(0) if frame.get_child_count() > 0 else null
	if header != null: header.visible = not embedded
	if is_instance_valid(gallery): gallery.set_archive_spacing(embedded)


func _fit_archive() -> void:
	if not split.visible: return
	var metrics = Metrics.measure(get_viewport().get_visible_rect().size, Vector2(get_window().size))
	gallery.archive_compact = embedded and metrics.mode == Metrics.Mode.COMPACT
	browse.size_flags_stretch_ratio = (1.75 if metrics.mode == Metrics.Mode.WIDE else 1.55) if embedded else 1.4
	split.add_theme_constant_override("separation", Density.SECTION if embedded else 20)
	collection_filter.fit_to_longest_item = not embedded
	if not embedded: return
	browse.add_theme_constant_override("separation", Density.GAP)
	dossier.add_theme_constant_override("separation", Density.GAP)
	for item in [keyword, collection_filter, filter_button, inspect_button, equip_button,
			swap_list, upgrade_button, summary_button, cancel_swap, family_filter, tier_filter, category_filter, gallery.sorting]:
		item.add_theme_font_size_override("font_size", Density.font(metrics, "navigation"))
		item.custom_minimum_size.y = Density.action(metrics)
	selection.add_theme_font_size_override("font_size", Density.font(metrics, "heading"))
	feedback.add_theme_font_size_override("font_size", Density.font(metrics, "label"))
	keyword.custom_minimum_size.x = 64
	effect_text.add_theme_font_size_override("normal_font_size", Density.font(metrics, "body"))
	effect_text.add_theme_font_size_override("bold_font_size", Density.font(metrics, "body"))
	composition.readout.add_theme_font_size_override("normal_font_size", Density.font(metrics, "label"))
	selection.autowrap_mode = TextServer.AUTOWRAP_OFF
	gallery._fit()
	_scale_preview()


func _scale_preview() -> void:
	if not embedded or not is_instance_valid(preview): return
	var width := detail_scroll.size.x
	var compare := is_instance_valid(outgoing_face)
	var ratio := clampf((width - 26) / (396.0 if compare else 330.0), 0.60, 1.07)
	preview.set_card_scale(ratio)
	if compare: outgoing_face.set_card_scale(ratio)


func inspect_owned(id: String) -> void:
	collection_filter.select(0)
	keyword.clear()
	for select in [family_filter, tier_filter, category_filter]: select.select(0)
	gallery.category = "All"
	_show_collection(id)


func _matches(card: Resource) -> bool:
	var words: String = (card.card_name + " " + card.description + " " + " ".join(card.mechanical_tags)).to_lower()
	var query := keyword.text.strip_edges().to_lower()
	return ((query.is_empty() or words.contains(query))
		and (family_filter.selected == 0 or card.family == family_filter.text.to_lower())
		and (tier_filter.selected == 0 or card.tier == tier_filter.selected)
		and (category_filter.selected == 0 or Gallery.matches(card, category_filter.text)))


func _preview(swap := false) -> void:
	if is_instance_valid(outgoing_face):
		preview_row.remove_child(outgoing_face)
		outgoing_face.queue_free()
		outgoing_face = null
	effect_text.show()
	if is_instance_valid(preview):
		preview_row.remove_child(preview)
		preview.queue_free()
		preview = null
	if current_card == null:
		effect_text.text = ""
		return
	preview = Portrait.new()
	preview.card_data = current_card
	if swap: preview.collection_status = "Incoming"
	preview.inspection_enabled = false
	preview.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	preview_row.add_child(preview)
	preview_row.move_child(preview, 0)
	preview.set_card_scale(clampf(shade.size.x / 1040.0, 0.9, 1.22))
	preview.pressed.connect(_inspect)
	preview.accessibility_name = "Inspect " + current_card.card_name
	_scale_preview()
	var metrics = Metrics.measure(get_viewport().get_visible_rect().size, Vector2(get_window().size))
	effect_text.text = current_card.description if not embedded or preview.card_scale * metrics.scale * 20 < 13.5 else ""
	if current_card.upgrade_level < mini(current_card.max_upgrades, current_card.upgrade_effects.size()):
		var next: Resource = current_card.with_upgrade(current_card.upgrade_level + 1)
		var levels := ["Base", "I", "II"]
		var start: int = current_card.upgrade_level
		var break_line := "\n\n" if not effect_text.text.is_empty() else ""
		effect_text.text += "%s[b]%s → %s[/b]\n%s" % [break_line, levels[start], levels[start+1], comparison(current_card, next)]
	HoloMotion.reveal(preview, 0.12)


static func comparison(card: Resource, next: Resource) -> String:
	var changed := {}
	var old_values := {}
	for key in card.effects:
		if not next.effects.has(key): return next.description
	for key in next.effects:
		if next.effects[key] != card.effects.get(key):
			changed[key] = next.effects[key]
			old_values[key] = card.effects.get(key)
	var lines := PackedStringArray()
	if card.cost != next.cost: lines.append("Cost   %d → %d" % [card.cost, next.cost])
	if not changed.is_empty():
		lines.append(EffectText.compare_effects(changed, old_values, true))
	if card.play_again != next.play_again: lines.append(next.description)
	return "\n".join(lines) if not lines.is_empty() else next.description


func _management_button(value: String, parent: Control, handler: Callable) -> Button:
	var button := Button.new()
	button.text = value
	button.custom_minimum_size.y = 36
	Style.action(button)
	button.pressed.connect(handler)
	parent.add_child(button)
	return button


func _show_collection(retain: String = "", anchor: Dictionary = {}) -> void:
	if expedition == null: return
	if retain.is_empty(): swap_cancelled = false
	feedback.hide()
	var values: Array = []
	match collection_filter.selected:
		0:
			values = expedition.owned_cards()
		1:
			for node in Graph.nodes().values():
				if node.effect == "card":
					values.append(expedition.upgraded_cards.get(node.card, Graph.cards()[node.card]))
		2:
			for id in Graph.Catalog.MERCHANT:
				values.append(expedition.upgraded_cards.get(id, Graph.cards()[id]))
		3: values = expedition.player_pool()
		4: values = expedition.owned_cards().filter(func(card): return card.upgrade_level < mini(card.max_upgrades, card.upgrade_effects.size()))
	values = values.filter(_matches)
	composition.show_roles = true
	composition.display(expedition.player_pool(), expedition.deck_limit())
	gallery.ownership.clear()
	for card in values:
		var id: String = card.identity_key()
		var status: String = "Merchant pool" if id in Graph.Catalog.MERCHANT else "Skill unlock"
		if expedition.owns_card(id):
			status = "Equipped" if expedition.card_equipped(id) else "Unequipped"
		gallery.ownership[id] = status
	gallery.set_cards(values, anchor, retain)
	var active_filters := int(family_filter.selected > 0) + int(tier_filter.selected > 0) + int(category_filter.selected > 0)
	filter_button.text = "Filters · %d" % active_filters if active_filters > 0 else "Filters"
	current_card = null
	for card in values:
		if card.identity_key() == retain:
			current_card = card
			break
	if current_card == null and not retain.is_empty() and not anchor.is_empty():
		for owned in expedition.owned_cards():
			if owned.identity_key() == retain:
				current_card = owned
				break
	gallery.select_identity(retain)
	_refresh_management()


func _select(card: Resource) -> void:
	if expedition == null:
		inspector.present(card, null, true)
		return
	current_card = card
	swap_cancelled = false
	feedback.hide()
	gallery.select_identity(card.identity_key() if card else "")
	_refresh_management()


func _refresh_management() -> void:
	summary_button.text = "%d/%d equipped   ·   %d owned" % [expedition.player_pool().size(), expedition.deck_limit(), expedition.owned_cards().size()]
	selection.text = current_card.card_name if current_card else ""
	selection.visible = current_card != null
	inspect_button.visible = current_card != null and not embedded
	inspect_button.disabled = current_card == null
	cancel_swap.hide()
	_preview()
	swap_list.hide()
	equip_button.hide()
	upgrade_button.hide()
	if current_card == null:
		return
	var id: String = current_card.identity_key()
	if not expedition.owns_card(id):
		var acquisition: String = "Merchant pool" if id in Graph.Catalog.MERCHANT else "Locked by a skill node"
		selection.text += " · " + acquisition
		for node in Graph.nodes().values():
			if node.get("card") == id: effect_text.text += "\n\nUnlock in %s · %s." % [Graph.Catalog.REGIONS[node.region].name, node.name]
		return
	var equipped: bool = expedition.card_equipped(id)
	selection.text += " · " + ("Equipped" if equipped else "Unequipped")
	equip_button.show()
	equip_button.text = "Unequip" if equipped else "Equip"
	var at_minimum: bool = expedition.player_pool().size() <= expedition._deck.minimum_equipped(expedition.ship())
	equip_button.disabled = not expedition.can_manage_progression() or (equipped and (current_card.signature_ship >= 0 or at_minimum))
	equip_button.tooltip_text = "Equipped deck must retain %d cards" % expedition._deck.minimum_equipped(expedition.ship()) if equipped and at_minimum else ""
	if not swap_cancelled and not equipped and expedition.player_pool().size() >= expedition.deck_limit():
		swap_list.clear()
		swap_list.add_item("Choose outgoing card")
		for card in expedition.player_pool():
			if card.signature_ship < 0:
				swap_list.add_item(card.card_name)
				swap_list.set_item_metadata(swap_list.item_count - 1, card.identity_key())
		swap_list.show()
		cancel_swap.show()
		swap_list.select(0)
		_swap_selected(0)
	upgrade_button.show()
	var maximum: int = mini(current_card.max_upgrades, current_card.upgrade_effects.size())
	upgrade_button.text = "Fully upgraded" if current_card.upgrade_level >= maximum else "Upgrade to " + ["I", "II"][current_card.upgrade_level]
	upgrade_button.visible = current_card.upgrade_level < maximum
	if current_card.signature_ship >= 0 and equipped:
		selection.text += " · Protected signature"
		equip_button.hide()
	elif equipped and at_minimum:
		equip_button.hide()
		effect_text.text += "\n\nKeep at least %d cards equipped." % expedition._deck.minimum_equipped(expedition.ship())
	if upgrade_button.visible and expedition.skills.upgrades == 0:
		upgrade_button.tooltip_text = "Purchase a skill node to earn a card upgrade."
		if embedded: upgrade_button.hide()
		effect_text.text += "\n\nEarn an upgrade in Engineering."
	else: upgrade_button.tooltip_text = ""
	upgrade_button.disabled = current_card.upgrade_level >= maximum or expedition.skills.upgrades <= 0 or not expedition.can_manage_progression()


func _inspect() -> void:
	if current_card != null:
		inspector.present(current_card, null, true)


func _equip() -> void:
	if current_card == null or equip_button.disabled:
		return
	if swap_cancelled and not expedition.card_equipped(current_card.identity_key()) and expedition.player_pool().size() >= expedition.deck_limit():
		swap_cancelled = false
		_refresh_management()
		swap_list.grab_focus()
		return
	var id: String = current_card.identity_key()
	var replacement: String = swap_list.get_selected_metadata() if swap_list.visible and swap_list.selected > 0 else ""
	if expedition.set_card_equipped(id, not expedition.card_equipped(id), replacement):
		_show_collection(id, gallery.scroll_anchor())
		Sound.play(&"ui_confirm", self)


func _upgrade() -> void:
	if current_card == null or upgrade_button.disabled:
		return
	var id: String = current_card.identity_key()
	var card_name: String = current_card.card_name
	var anchor: Dictionary = gallery.scroll_anchor()
	var level: int = current_card.upgrade_level + 1
	if expedition.spend_card_upgrade(id):
		Sound.play(&"upgrade_acquired", self)
		_show_collection(id, anchor)
		feedback.text = "%s upgraded to %s · %d card upgrades available" % [card_name, ["I", "II"][level - 1], expedition.skills.upgrades]
		feedback.show()


func _swap_selected(index: int) -> void:
	if current_card == null: return
	equip_button.disabled = index <= 0 or not expedition.can_manage_progression()
	equip_button.text = "Swap Cards"
	if embedded and index > 0:
		_preview(true)
		var outgoing := str(swap_list.get_item_metadata(index))
		for card in expedition.player_pool():
			if card.identity_key() != outgoing: continue
			outgoing_face = Portrait.new()
			outgoing_face.card_data = card
			outgoing_face.collection_status = "Outgoing"
			outgoing_face.inspection_enabled = false
			preview_row.add_child(outgoing_face)
			_scale_preview()
			outgoing_face.accessibility_name = "Inspect outgoing " + card.card_name
			outgoing_face.pressed.connect(func(): inspector.present(card, null, true))
			effect_text.hide()
			break
	feedback.text = "Equip %s · Replace %s" % [current_card.card_name, swap_list.get_item_text(index)] if index > 0 else "Choose an outgoing card."
	feedback.show()


func _reveal_cards() -> void:
	if shade.visible: gallery.reveal_visible()


func _request_dismiss() -> void:
	if embedded:
		closed.emit()
		return
	HoloMotion.close_window(shade, dismiss)


func dismiss() -> void:
	if not shade.visible: return
	if embedded:
		closed.emit()
		return
	HoloMotion.reset_window(shade)
	inspector.dismiss()
	shade.hide()
	closed.emit()
	if is_instance_valid(previous_focus) and previous_focus.is_visible_in_tree():
		previous_focus.grab_focus()


func _input(event: InputEvent) -> void:
	var inspection: Node = get_node_or_null("/root/CardInspection")
	if inspection != null and inspection.is_open():
		return
	if not shade.visible or inspector.shade.visible: return
	if HoloMotion.window_closing(shade):
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_cancel"):
		_request_dismiss()
		get_viewport().set_input_as_handled()
	elif not embedded and (event.is_action_pressed("ui_focus_next") or event.is_action_pressed("ui_focus_prev")):
		var controls: Array[Control] = [return_button]
		for control in [collection_filter, inspect_button, swap_list, equip_button, upgrade_button] + gallery.filters.get_children() + gallery.grid.get_children():
			if control is Button and control.is_visible_in_tree() and not control.disabled: controls.append(control)
		var step := 1 if event.is_action_pressed("ui_focus_next") else -1
		controls[posmod(controls.find(get_viewport().gui_get_focus_owner()) + step, controls.size())].grab_focus()
		get_viewport().set_input_as_handled()
