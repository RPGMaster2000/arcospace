extends VBoxContainer
# RESPONSIBILITY: Own service tiles, selection and the outpost purchase confirmation.
# DOES NOT: Spend Salvage, change Hull or resolve rewards; emit intent to Expedition.
signal card_purchase_requested(slot: int, revision: int)
signal purchase_requested(slot: int, amount: int, revision: int, card_index: int)
signal selection_changed(slot: int)
signal progression_service_requested(id: String, revision: int)
signal turret_purchase_requested(revision: int)
signal pulse_purchase_requested(kind: String, revision: int)
const Presentation = preload("res://scripts/ui/encounter_presentation.gd")
const Text = preload("res://scripts/ui/expedition_text.gd")
const Tile = preload("res://scripts/ui/encounter_tile.gd")
const Repairs = preload("res://scripts/repair_rules.gd")
var compact := false
var contextual := false
var cinematic := false
var active_section := 0
var _sections: Array[Control] = []
var _section_buttons: Array[Button] = []
const Holo = preload("res://scripts/ui/holographic/skin.gd")
var options: GridContainer
var buttons: Array[Button] = []
var confirmation: CanvasLayer
var footer: HBoxContainer
var note: Label
var preview: VBoxContainer
var selector: HSlider
var max_repair: Button
var _repair_values := Vector3i(-1, -1, -1)
var confirm_button: Button
var selected_slot: int = -1
var turret_offer: Button
var selecting_turret := false
var selecting_pulse := ""
var pulse_offers: Dictionary = {}
var revision: int = -1
# Read-only access to authoritative price/availability queries; never mutate this model.
var _state: Resource
var _allows_activation: Callable
var action_scroll: ScrollContainer


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	options = GridContainer.new()
	options.columns = 2
	options.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	options.add_theme_constant_override("h_separation", 10)
	options.add_theme_constant_override("v_separation", 10)
	add_child(options)
	confirmation = preload("res://scripts/ui/approach_confirmation.gd").new()
	add_child(confirmation)
	confirmation.cancelled.connect(cancel_selection)
	footer = HBoxContainer.new()
	footer.add_theme_constant_override("separation", 16)
	confirmation.column.add_child(footer)
	confirmation.column.move_child(footer, 1)
	preview = preload("res://scripts/ui/repair_preview.gd").new()
	confirmation.column.add_child(preview)
	confirmation.column.move_child(preview, 1)
	preview.hide()
	note = Label.new()
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_font_size_override("font_size", 20)
	note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(note)
	selector = HSlider.new()
	selector.custom_minimum_size = Vector2(140, 52)
	selector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	selector.step = 1
	selector.value_changed.connect(update_quantity)
	footer.add_child(selector)
	selector.hide()
	max_repair = Button.new()
	max_repair.text = "Max Repair"
	max_repair.custom_minimum_size.y = 48
	Presentation.action(max_repair)
	max_repair.pressed.connect(_select_max_repair)
	footer.add_child(max_repair)
	max_repair.hide()
	set_process(false)
	confirm_button = confirmation.initiate
	confirm_button.text = "Confirm"
	confirm_button.disabled = true
	confirm_button.pressed.connect(confirm_purchase)
	footer.hide()


func configure(state: Resource, allows_activation: Callable) -> void:
	_state = state
	contextual = compact and state.is_defense()
	if contextual:
		add_theme_constant_override("separation", 4)
		options.add_theme_constant_override("v_separation", 4)
	_allows_activation = allows_activation
	revision = state.service_revision
	# Active invasion charges no strategic time for services; do not imply otherwise.
	var time := "" if state.is_defense() and state.defense.invasion != null else Text.activity_time(state)
	var terms := PackedStringArray()
	if compact or state.uses_skill_grid(): terms.append("%d Salvage available" % state.salvage)
	if not time.is_empty() and not cinematic:
		terms.append(("Ship repair and supplies take " if state.uses_skill_grid() else "Each purchase takes ") + time)
	if not terms.is_empty():
		var readout := Label.new()
		readout.text = " · ".join(terms)
		readout.add_theme_font_override("font", Presentation.UI_FONT)
		readout.add_theme_font_size_override("font_size", 16 if contextual else 18)
		readout.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		readout.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if cinematic:
			var margin := MarginContainer.new()
			margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
			for edge in ["left", "right"]: margin.add_theme_constant_override("margin_" + edge, 12)
			margin.add_theme_constant_override("margin_bottom", 4)
			readout.add_theme_color_override("font_color", Color("bfd2e3"))
			add_child(margin)
			move_child(margin, 0)
			margin.add_child(readout)
		else:
			add_child(readout)
			move_child(readout, 0)
	note.text = ""
	if state.uses_skill_grid() and not contextual:
		_section("Ship Services")
		move_child(get_child(get_child_count() - 1), options.get_index())
	for slot in range(state.service.poi.approaches.size()):
		var approach: Resource = state.service.poi.approaches[slot]
		if state.uses_skill_grid() and (approach.success.card_reward or approach.success.production_choice > 0):
			continue
		var details: String
		var price := "%d Salvage" % state.service_cost(slot)
		if approach.success.hull > 0:
			price = "%d Salvage / %s" % [state.station_hull_unit_cost(), "plating" if state.station_plating_mode() else "Hull"]
			details = (
				"%d Salvage per %s · Immediate\nHull %d/%d · Plating %d/%d"
				% [
					state.station_hull_unit_cost(),
					"plating" if state.station_plating_mode() else "Hull",
					mini(state.hull, state.hull_capacity()),
					state.hull_capacity(),
					maxi(0, state.hull - state.hull_capacity()),
					Repairs.STATION_PLATING_LIMIT
				]
			)
		else:
			details = (
				"%d Salvage · %s"
				% [state.service_cost(slot), state.describe_outcome(approach.success)]
			)
		var reason: String = state.service_locked_reason(slot)
		if not reason.is_empty():
			details += "\nLOCKED — " + reason
		var button = Tile.new()
		button.configure(
			state.station_hull_title() if state.service_is_repair(slot) else approach.title,
			details,
			Presentation.COLORS.special
		)
		button.disabled = not reason.is_empty()
		button.refresh_style()
		if not cinematic: button.set_rich_details(Text.highlight_outcome(details))
		if contextual: button.set_contextual()
		elif compact: button.set_compact(true)
		button.pressed.connect(
			func():
				if is_inside_tree() and not button.disabled and _can_activate():
					select_service(slot)
		)
		if cinematic:
			var outcome: String = details.get_slice("\n", 1) if approach.success.hull > 0 else state.describe_outcome(approach.success)
			var lock := reason
			if reason.begins_with("Requires %d Salvage (" % int(state.service_cost(slot))):
				lock = Text.salvage_shortfall(state.service_cost(slot), state.salvage)
			if approach.success.card_reward:
				var offer_prices: Array = state.service_card_offers(slot).map(func(card): return state.service_card_cost(slot, card))
				price = "From %d Salvage" % int(offer_prices.min()) if not offer_prices.is_empty() else ""
				if not offer_prices.is_empty() and reason.begins_with("Requires"):
					lock = Text.salvage_shortfall(int(offer_prices.min()), state.salvage)
			button.set_dossier_readout(price, outcome, "Immediate" if approach.success.hull > 0 and time.is_empty() else "", lock, time, price.ends_with(" Salvage"))
		options.add_child(button)
		buttons.append(button)
	if state.is_defense():
		_add_turret_offer()
		if state.defense.invasion != null:
			for kind in state.Pulses.KINDS: _add_pulse_offer(kind)
	if state.uses_skill_grid():
		_add_progression_services()
	if contextual:
		_set_action_scroll()


func _set_action_scroll() -> void:
	# Keep the balance and section tabs stationary while services scroll.
	var first_index := options.get_index()
	action_scroll = preload("res://scripts/ui/encounter_scroll.gd").new()
	action_scroll.name = "ServiceScroll"
	action_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	action_scroll.custom_minimum_size.y = 96
	add_child(action_scroll)
	# Reserve the scrollbar gutter so wrapping cannot alternate the nested scroll width.
	action_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE
	move_child(action_scroll, first_index)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 4)
	action_scroll.add_child(list)
	var groups: Array = _sections if not _sections.is_empty() else [options]
	for group in groups:
		group.reparent(list, false)
	size_flags_vertical = Control.SIZE_EXPAND_FILL


func _can_activate() -> bool:
	return _allows_activation.call() and (not is_instance_valid(action_scroll) or action_scroll.allows_activation())


func _add_turret_offer() -> void:
	var cost: int = _state.defense.tuning.turret_salvage_cost
	var reason: String = _state.turret_purchase_locked_reason()
	var body := "Store for later deployment · %d stored" % _state.turret_inventory
	var price := "%d Salvage" % cost
	var tile := Tile.new()
	tile.name = "KineticTurretOffer"
	tile.configure("Kinetic Turret", price + " · " + body + ("\n" + reason if not reason.is_empty() else ""), Color("64d7ad"))
	tile.disabled = not reason.is_empty()
	tile.refresh_style()
	if contextual: tile.set_contextual()
	elif compact: tile.set_compact(true)
	if cinematic: tile.set_dossier_readout(price, body, "", reason, "", price.ends_with(" Salvage"))
	tile.pressed.connect(func():
		if not tile.disabled and is_inside_tree() and _can_activate(): select_turret())
	options.add_child(tile)
	turret_offer = tile


func select_turret() -> void:
	if _state == null or not _state.can_purchase_turret() or not is_instance_valid(turret_offer) or turret_offer.disabled: return
	selecting_turret = true
	selecting_pulse = ""
	selected_slot = -1
	for button in buttons:
		button.selected = false
		button.refresh_style()
	footer.show()
	preview.hide()
	note.show()
	selector.hide()
	max_repair.hide()
	set_process(false)
	var cost: int = _state.defense.tuning.turret_salvage_cost
	note.text = "Store one turret for %d Salvage · Balance after purchase: %d" % [cost, _state.salvage - cost]
	confirm_button.disabled = revision != _state.service_revision
	confirmation.present("Kinetic Turret")


func _add_pulse_offer(kind: String) -> void:
	var reason: String = _state.pulse_purchase_locked_reason(kind)
	var title: String = _state.Pulses.TITLES[kind]
	var price := "%d Salvage" % int(_state.Pulses.PRICE[kind])
	var body := "Slow hostile ships 40% · 12s" if kind == _state.Pulses.DISRUPTION else "Stop one hostile ship · 10s"
	body += " · %d/%d stored" % [_state.pulse_count(kind), _state.Pulses.CAPACITY]
	var tile := Tile.new()
	tile.name = title.replace(" ", "") + "Offer"
	tile.configure(title, price + " · " + body + ("\n" + reason if not reason.is_empty() else ""), Color("89b5ff"))
	tile.disabled = not reason.is_empty()
	tile.refresh_style()
	if contextual: tile.set_contextual()
	elif compact: tile.set_compact(true)
	if cinematic: tile.set_dossier_readout(price, body, "", reason, "", price.ends_with(" Salvage"))
	tile.pressed.connect(func():
		if not tile.disabled and is_inside_tree() and _can_activate(): select_pulse(kind))
	options.add_child(tile)
	pulse_offers[kind] = tile

func select_pulse(kind: String) -> void:
	if _state == null or not _state.pulse_purchase_locked_reason(kind).is_empty() or not pulse_offers.has(kind) or pulse_offers[kind].disabled: return
	selecting_turret = false
	selecting_pulse = kind
	selected_slot = -1
	for button in buttons:
		button.selected = false
		button.refresh_style()
	footer.show()
	preview.hide()
	note.show()
	selector.hide()
	max_repair.hide()
	set_process(false)
	var cost: int = _state.Pulses.PRICE[kind]
	note.text = "Store one pulse for %d Salvage · Balance after purchase: %d" % [cost, _state.salvage - cost]
	confirm_button.disabled = revision != _state.service_revision
	confirmation.present(_state.Pulses.TITLES[kind])


func _add_progression_services() -> void:
	options.columns = 1 if compact else 3
	var shields: int = _state.arsenal.shields
	_progression_tile("shield", "Shield Preparation", "Next space battle · Shields +%d → +%d · Max +%d" % [
		shields, mini(shields + _state.Arsenal.SHIELD_STEP, _state.Arsenal.SHIELD_LIMIT), _state.Arsenal.SHIELD_LIMIT], options)
	if not contextual: _section("Research & Engineering")
	var research := _service_grid()
	_progression_tile("research", "Research", "+1 Skill Point now · Once per system", research)
	_progression_tile("upgrade", "Card Upgrade", "Bank 1 upgrade · %d → %d available" % [_state.skills.upgrades, _state.skills.upgrades + 1], research)
	if not contextual: _section("Arsenal")
	var shops := _service_grid()
	_progression_tile("random", "Random Arsenal", "Choose one of three cards · Once per system", shops)
	var available := 0
	for id in _state.arsenal.inventory:
		available += int(not _state.owns_card(id))
	_progression_tile("merchant", "Black Market", "%d of %d offers available" % [available, _state.arsenal.inventory.size()], shops)
	if contextual:
		_sections.assign([options, research, shops])
		_build_tabs()


func _build_tabs() -> void:
	var tabs := HBoxContainer.new()
	tabs.name = "ServiceTabs"
	tabs.add_theme_constant_override("separation", 4)
	add_child(tabs)
	move_child(tabs, options.get_index())
	var group := ButtonGroup.new()
	for i in range(3):
		var button := Button.new()
		button.text = ["Services", "Research", "Arsenal"][i]
		button.toggle_mode = true
		button.button_group = group
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		Holo.tactical_action(button, false, Holo.DEFAULT.friendly, true)
		button.set_meta("inspection_action", true)
		button.pressed.connect(func():
			if _can_activate(): select_section(i)
			else: _section_buttons[active_section].set_pressed_no_signal(true))
		tabs.add_child(button)
		_section_buttons.append(button)
	select_section(active_section)


func select_section(index: int) -> void:
	if index < 0 or index >= _sections.size(): return
	active_section = index
	for i in range(_sections.size()):
		_sections[i].visible = i == index
		_section_buttons[i].set_pressed_no_signal(i == index)


func _service_grid() -> GridContainer:
	var group := GridContainer.new()
	group.columns = 1 if compact else 2
	group.add_theme_constant_override("h_separation", 10)
	group.add_theme_constant_override("v_separation", 4 if contextual else 10)
	add_child(group)
	return group


func _section(caption: String) -> void:
	var label := Label.new()
	label.text = caption
	label.add_theme_font_override("font", Presentation.UI_FONT)
	label.add_theme_font_size_override("font_size", 18)
	label.add_theme_color_override("font_color", Presentation.COLORS.special)
	add_child(label)


func _progression_tile(id: String, caption: String, details: String, parent: Control) -> void:
	var pending: bool = not _state.arsenal.random_offers.is_empty()
	var cost: int = _state.station_progression_price(id)
	var tile := Tile.new()
	var outcome := details
	if id == "random" and pending:
		details = "%d Salvage paid · Choose your card" % _state.rules.random_arsenal_price
	elif id != "merchant":
		details += " · %d Salvage" % cost if cost >= 0 else " · Unavailable"
	tile.configure(caption, details, Presentation.COLORS.special)
	tile.disabled = pending if id == "merchant" else (not pending or id != "random") and (cost < 0 or cost > _state.salvage)
	tile.refresh_style()
	if contextual: tile.set_contextual()
	elif compact: tile.set_compact(true)
	tile.pressed.connect(func():
		if _state != null and _can_activate():
			progression_service_requested.emit(id, revision))
	if cinematic:
		var price := "%d Salvage" % cost if cost >= 0 else ""
		var lock := ""
		var terms := ""
		if id == "random" and pending:
			price = "%d Salvage paid" % _state.rules.random_arsenal_price
			terms = "Choose your card"
		elif tile.disabled:
			lock = "Choose your Random Arsenal card first" if id == "merchant" else (
				Text.salvage_shortfall(cost, _state.salvage) if cost >= 0 else "Unavailable")
		tile.set_dossier_readout(price, "" if id == "random" and pending else outcome, terms, lock, "", price.ends_with(" Salvage"))
	parent.add_child(tile)


func select_service(slot: int) -> void:
	if _state == null or not _state.can_visit(_state.SERVICE_INDEX):
		return
	if not _state.service_locked_reason(slot).is_empty():
		return
	if _state.service.poi.approaches[slot].success.card_reward:
		card_purchase_requested.emit(slot, revision)
		return
	selecting_turret = false
	selecting_pulse = ""
	selected_slot = slot
	selection_changed.emit(slot)
	footer.show()
	var repairing: bool = _state.service_is_repair(slot)
	preview.visible = repairing
	note.visible = not repairing
	selector.visible = repairing
	max_repair.visible = repairing
	set_process(repairing)
	for index in range(buttons.size()):
		buttons[index].selected = index == slot
		buttons[index].refresh_style()
	confirm_button.disabled = revision != _state.service_revision
	if repairing:
		selector.set_value_no_signal(0)
		_refresh_repair_limit()
	else:
		note.text = (
			"Cost %d Salvage · Balance after purchase: %d"
			% [_state.service_cost(slot), _state.salvage - _state.service_cost(slot)]
		)
	confirmation.present(
		_state.station_hull_title() if repairing else _state.service.poi.approaches[slot].title
	)


func _process(_delta: float) -> void:
	if _state == null or not confirmation.shade.visible:
		set_process(false)
		return
	if _repair_values != Vector3i(_state.hull, _state.salvage, _state.service_revision):
		_refresh_repair_limit()


func _refresh_repair_limit() -> void:
	_repair_values = Vector3i(_state.hull, _state.salvage, _state.service_revision)
	selector.set_block_signals(true)
	selector.max_value = _state.station_repair_limit()
	selector.set_block_signals(false)
	max_repair.disabled = selector.max_value < 1 or _state.station_plating_mode() or revision != _state.service_revision
	update_quantity(selector.value)


func _select_max_repair() -> void:
	if _state == null or not confirmation.shade.visible or not _state.service_is_repair(selected_slot):
		return
	_refresh_repair_limit()
	if max_repair.disabled: return
	selector.value = selector.max_value


func update_quantity(_value: float) -> void:
	if _state == null or not _state.service_is_repair(selected_slot):
		return
	var amount: int = int(selector.value)
	note.text = (
		"+%d %s → Hull %d/%d · Cost %d Salvage"
		% [
			amount,
			"plating" if _state.station_plating_mode() else "Hull",
			_state.hull + amount,
			_state.hull_capacity(),
			_state.service_cost(selected_slot, amount)
		]
	)
	preview.show_repair(
		_state.hull,
		_state.hull_capacity(),
		_state.salvage,
		amount,
		_state.station_hull_unit_cost(),
		_state.station_plating_mode()
	)
	confirm_button.disabled = (
		amount <= 0 or amount > _state.station_repair_limit() or revision != _state.service_revision
	)


func cancel_selection() -> void:
	confirmation.dismiss()
	selecting_turret = false
	selecting_pulse = ""
	selected_slot = -1
	selection_changed.emit(-1)
	confirm_button.disabled = true
	selector.hide()
	max_repair.hide()
	set_process(false)
	selector.set_value_no_signal(0)
	for button in buttons:
		button.selected = false
		button.refresh_style()


func confirm_purchase() -> void:
	if (
		_state == null
		or not is_inside_tree()
		or not confirmation.shade.visible
		or confirm_button.disabled
	):
		return
	confirm_button.disabled = true
	confirmation.dismiss()
	if selecting_turret:
		selecting_turret = false
		turret_purchase_requested.emit(revision)
	elif not selecting_pulse.is_empty():
		var kind := selecting_pulse
		selecting_pulse = ""
		pulse_purchase_requested.emit(kind, revision)
	else:
		purchase_requested.emit(selected_slot, int(selector.value), revision, -1)


func show_purchase_complete() -> void:
	note.text = "Purchase complete."


func clear() -> void:
	# Called before detaching: queued old controls must no longer emit valid actions.
	_state = null
	revision = -1
	cancel_selection()
