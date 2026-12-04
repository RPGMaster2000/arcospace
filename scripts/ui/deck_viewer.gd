extends CanvasLayer

const Holo = preload("res://scripts/ui/holographic/skin.gd")
const HoloMotion = preload("res://scripts/ui/holographic/motion.gd")

# RESPONSIBILITY: Present owned card identities, capacity and inspection without modifying the deck.
signal closed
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
	shade.resized.connect(func(): Safe.fit(margin, 20))
	Safe.fit(margin, 20)
	frame = Safe.framed_content(margin, 18, 16)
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
	for caption in ["Owned Cards", "Skill Cards", "Merchant Pool"]:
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
	inspector = Inspector.new()
	add_child(inspector)
	inspector.opened.connect(func(): gallery.set_interaction_enabled(false))
	inspector.closed.connect(func(): gallery.set_interaction_enabled(true))
	gallery.card_selected.connect(_select)
	shade.hide()


func show_ship(ship: Resource) -> void:
	show_cards(
		ship.starting_cards if not ship.starting_cards.is_empty() else Library.CARDS,
		ship.ship_name + " · Starting Deck"
	)


func show_cards(values: Array, caption: String, capacity: int = 0, over_reward: bool = false) -> void:
	expedition = null
	management.hide()
	if not shade.visible:
		previous_focus = get_viewport().gui_get_focus_owner()
	inspector.dismiss()
	layer = 150 if over_reward else 110
	inspector.layer = layer + 10
	title.text = caption
	composition.display(values, capacity)
	gallery.ownership.clear()
	gallery.set_cards(values)
	HoloMotion.open_window(shade)
	_reveal_cards.call_deferred()
	return_button.grab_focus()


func show_expedition(state: Resource, over_offer := false) -> void:
	show_cards(state.owned_cards(), state.ship().ship_name + " · Tactical Archive", state.deck_limit(), over_offer)
	expedition = state
	management.show()
	collection_filter.select(0)
	_show_collection()


func _management_button(value: String, parent: Control, handler: Callable) -> Button:
	var button := Button.new()
	button.text = value
	button.custom_minimum_size.y = 36
	Style.action(button)
	button.pressed.connect(handler)
	parent.add_child(button)
	return button


func _show_collection(retain: String = "", anchor: Dictionary = {}) -> void:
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
	composition.display(expedition.player_pool(), expedition.deck_limit())
	gallery.ownership.clear()
	for card in values:
		var id: String = card.identity_key()
		var status: String = "Merchant pool" if id in Graph.Catalog.MERCHANT else "Skill unlock"
		if expedition.owns_card(id):
			status = "Equipped" if expedition.card_equipped(id) else "Unequipped"
		gallery.ownership[id] = status
	gallery.set_cards(values, anchor, retain)
	current_card = null
	for card in values:
		if card.identity_key() == retain:
			current_card = card
			break
	gallery.select_identity(retain)
	_refresh_management()


func _select(card: Resource) -> void:
	if expedition == null:
		inspector.present(card, null, true)
		return
	current_card = card
	feedback.hide()
	gallery.select_identity(card.identity_key())
	_refresh_management()


func _refresh_management() -> void:
	selection.text = "Card upgrades · %d available   •   Equipped · %d/%d   •   Owned · %d" % [
		expedition.skills.upgrades, expedition.player_pool().size(), expedition.deck_limit(), expedition.owned_cards().size()]
	inspect_button.disabled = current_card == null
	swap_list.hide()
	equip_button.hide()
	upgrade_button.hide()
	if current_card == null:
		return
	var id: String = current_card.identity_key()
	if not expedition.owns_card(id):
		var acquisition: String = "Merchant pool" if id in Graph.Catalog.MERCHANT else "Locked by a skill node"
		selection.text += " · " + acquisition
		return
	var equipped: bool = expedition.card_equipped(id)
	selection.text += " · " + ("Owned and equipped" if equipped else "Owned · unequipped")
	equip_button.show()
	equip_button.text = "Unequip" if equipped else "Equip"
	var at_minimum: bool = expedition.player_pool().size() <= expedition._deck.minimum_equipped(expedition.ship())
	equip_button.disabled = not expedition.can_manage_progression() or (equipped and (current_card.signature_ship >= 0 or at_minimum))
	equip_button.tooltip_text = "Equipped deck must retain %d cards" % expedition._deck.minimum_equipped(expedition.ship()) if equipped and at_minimum else ""
	if not equipped and expedition.player_pool().size() >= expedition.deck_limit():
		swap_list.clear()
		swap_list.add_item("Choose outgoing card")
		for card in expedition.player_pool():
			if card.signature_ship < 0:
				swap_list.add_item(card.card_name)
				swap_list.set_item_metadata(swap_list.item_count - 1, card.identity_key())
		swap_list.show()
		swap_list.select(0)
		_swap_selected(0)
	upgrade_button.show()
	var maximum: int = mini(current_card.max_upgrades, current_card.upgrade_effects.size())
	upgrade_button.text = current_card.card_name + (" · Fully upgraded" if current_card.upgrade_level >= maximum else " · Upgrade to " + ["I", "II"][current_card.upgrade_level])
	upgrade_button.disabled = current_card.upgrade_level >= maximum or expedition.skills.upgrades <= 0 or not expedition.can_manage_progression()


func _inspect() -> void:
	if current_card != null:
		inspector.present(current_card, null, true)


func _equip() -> void:
	if current_card == null or equip_button.disabled:
		return
	var id: String = current_card.identity_key()
	var replacement: String = swap_list.get_selected_metadata() if swap_list.visible and swap_list.selected > 0 else ""
	if expedition.set_card_equipped(id, not expedition.card_equipped(id), replacement):
		_show_collection(id)


func _upgrade() -> void:
	if current_card == null or upgrade_button.disabled:
		return
	var id: String = current_card.identity_key()
	var card_name: String = current_card.card_name
	var anchor: Dictionary = gallery.scroll_anchor()
	if expedition.spend_card_upgrade(id):
		_show_collection(id, anchor)
		feedback.text = "%s upgraded to %s · %d card upgrades available" % [card_name, ["I", "II"][current_card.upgrade_level - 1], expedition.skills.upgrades]
		feedback.show()


func _swap_selected(index: int) -> void:
	if current_card == null: return
	equip_button.disabled = index <= 0 or not expedition.can_manage_progression()
	equip_button.text = "Swap Cards"
	feedback.text = "Equip %s · %s · Resulting deck %d/%d" % [
		current_card.card_name,
		"Replace " + swap_list.get_item_text(index) if index > 0 else "Choose a card to replace",
		expedition.player_pool().size(), expedition.deck_limit()]
	feedback.show()


func _reveal_cards() -> void:
	if shade.visible: gallery.reveal_visible()


func _request_dismiss() -> void:
	HoloMotion.close_window(shade, dismiss)


func dismiss() -> void:
	if not shade.visible: return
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
	elif event.is_action_pressed("ui_focus_next") or event.is_action_pressed("ui_focus_prev"):
		var controls: Array[Control] = [return_button]
		for control in [collection_filter, inspect_button, swap_list, equip_button, upgrade_button] + gallery.filters.get_children() + gallery.grid.get_children():
			if control is Button and control.is_visible_in_tree() and not control.disabled: controls.append(control)
		var step := 1 if event.is_action_pressed("ui_focus_next") else -1
		controls[posmod(controls.find(get_viewport().gui_get_focus_owner()) + step, controls.size())].grab_focus()
		get_viewport().set_input_as_handled()
