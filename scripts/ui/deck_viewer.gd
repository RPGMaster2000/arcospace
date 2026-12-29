extends CanvasLayer

const Holo = preload("res://scripts/ui/holographic/skin.gd")
const HoloMotion = preload("res://scripts/ui/holographic/motion.gd")

# RESPONSIBILITY: Present owned card identities, capacity and inspection without modifying the deck.
signal closed
const Focus = preload("res://scripts/ui/focus_presentation.gd")
const CardScene = preload("res://scenes/card.tscn")
const Motifs = preload("res://scripts/ui/card_motifs.gd")
const EFFECT_FILTERS := ["All", "Attack", "Defense", "Production", "Utility", "Trap"]
const EFFECT_COLORS := [Color("#c1cfdf"), Color("#ef8585"), Color("#81b9ef"), Color("#e5c777"), Color("#80d3b1"), Color("#c799ed")]
const SORT_LABELS := ["Name", "Cost: low to high", "Rarity", "Resource family", "Latest acquired", "Cost: high to low"]
var toolbar := HFlowContainer.new()
var effect_controls := HBoxContainer.new()
var effect_buttons: Array[Button] = []
var search_button: Button
var sort_button: Button
var search_surface := VBoxContainer.new()
var sort_surface := VBoxContainer.new()
var sort_choices := HFlowContainer.new()
var sort_buttons: Array[Button] = []
var results_label := Label.new()
var search_results := Label.new()
var search_done: Button
var search_clear: Button
var sort_done: Button
var scope_and_tools := HBoxContainer.new()
var workspace: Focus
var scope_controls := HBoxContainer.new()
var scope_buttons: Array[Button] = []
var equipped_only := true
var unequipped_only := false
var filter_surface := VBoxContainer.new()
var filter_actions := HBoxContainer.new()
var done_button: Button
var focus_mode_name := ""
var focus_origin := Rect2()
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
var upgradeable_filter := CheckButton.new()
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
var upgrade_returning := false
var upgrade_return_revision := 0
var upgrade_receipt: Label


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
	var filters := scope_and_tools
	management.add_child(filters)
	collection_filter = OptionButton.new()
	for caption in ["All Owned", "Equipped", "Upgradeable", "Unequipped"]:
		collection_filter.add_item(caption)
	filters.add_child(collection_filter)
	filters.add_child(scope_controls)
	for index in 3:
		var button := _management_button(["Equipped", "All Owned", "Unequipped"][index], scope_controls, _change_scope_index.bind(index))
		button.toggle_mode = true
		button.add_theme_color_override("font_pressed_color", Holo.DEFAULT.edge)
		scope_buttons.append(button)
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
	selection.reparent(dossier)
	browse.add_child(toolbar)
	toolbar.add_theme_constant_override("h_separation", Density.SECTION)
	toolbar.add_theme_constant_override("v_separation", Density.GAP)
	filters.reparent(toolbar)
	filters.add_theme_constant_override("separation", Density.GAP)
	search_button = _toolbar_button("Search cards", preload("res://assets/ui/archive/search.svg"), filters, _open_search)
	sort_button = _toolbar_button("Sort cards", preload("res://assets/ui/archive/sort.svg"), filters, _open_sort)
	filter_button = _toolbar_button("Advanced card filters", preload("res://assets/ui/archive/filter.svg"), filters, _toggle_filters)
	toolbar.add_child(effect_controls)
	effect_controls.add_theme_constant_override("separation", Density.GAP)
	var textures := [preload("res://assets/ui/archive/all.svg"), Motifs.texture_for_kind("attack"),
		Motifs.texture_for_kind("shield"), Motifs.texture_for_kind("production"),
		Motifs.texture_for_kind("resource_store"), preload("res://assets/ui/archive/trap.svg")]
	for i in EFFECT_FILTERS.size():
		var button := _toolbar_button(EFFECT_FILTERS[i], textures[i], effect_controls, _change_effect.bind(i))
		button.text = EFFECT_FILTERS[i]
		button.add_theme_color_override("icon_normal_color", EFFECT_COLORS[i])
		button.add_theme_color_override("icon_pressed_color", EFFECT_COLORS[i])
		button.add_theme_color_override("icon_hover_color", EFFECT_COLORS[i])
		button.add_theme_color_override("font_pressed_color", EFFECT_COLORS[i])
		effect_buttons.append(button)
	effect_buttons[0].set_pressed_no_signal(true)
	browse.add_child(advanced)
	for options in [[family_filter, ["All families", "Materials", "Energy", "Crew"]],
			[tier_filter, ["All tiers", "Tier I", "Tier II", "Tier III"]],
			[category_filter, ["All effects", "Attack", "Defense", "Production", "Utility", "Trap"]]]:
		var select: OptionButton = options[0]
		for option in options[1]: select.add_item(option)
		advanced.add_child(select)
		select.item_selected.connect(func(_i): _show_collection())
	category_filter.hide()
	upgradeable_filter.text = "Upgradeable only"
	advanced.add_child(upgradeable_filter)
	upgradeable_filter.toggled.connect(func(_value): _show_collection())
	gallery.sorting.reparent(advanced)
	gallery.sorting.hide()
	advanced.hide()
	split.add_child(dossier)
	dossier.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dossier.add_theme_constant_override("separation", Density.GAP)
	var close_row := HBoxContainer.new()
	dossier.add_child(close_row)
	dossier.move_child(close_row, 0)
	selection.reparent(close_row)
	done_button = _management_button("Done", close_row, _close_focus)
	done_button.hide()
	dossier.add_child(detail_scroll)
	detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	detail_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail_scroll.accessibility_name = "Card stage details"
	detail_scroll.gui_input.connect(_scroll_card_details)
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
	var summary_row := HBoxContainer.new()
	browse.add_child(summary_row)
	upgrade_receipt = Label.new()
	upgrade_receipt.add_theme_color_override("font_color", Holo.DEFAULT.reward)
	upgrade_receipt.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	upgrade_receipt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	upgrade_receipt.size_flags_stretch_ratio = 3.0
	summary_row.add_child(upgrade_receipt)
	upgrade_receipt.hide()
	summary_button = _management_button("Deck composition", summary_row, func(): composition.visible = not composition.visible)
	results_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	results_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	results_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	results_label.add_theme_color_override("font_color", Holo.DEFAULT.muted)
	summary_row.add_child(results_label)
	summary_button.toggle_mode = true
	summary_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	summary_button.tooltip_text = "Show deck composition · ◆ Equipped · ◇ Unequipped"
	summary_button.accessibility_name = summary_button.tooltip_text
	split.hide()
	inspector = Inspector.new()
	add_child(inspector)
	inspector.opened.connect(func(): gallery.set_interaction_enabled(false))
	inspector.closed.connect(func(): gallery.set_interaction_enabled(true))
	gallery.card_selected.connect(_select)
	workspace = Focus.new()
	add_child(workspace)
	workspace.layer = 126
	workspace.dismissed.connect(_workspace_dismissed)
	workspace.covered = func(): return inspector.shade.visible
	add_child(filter_surface)
	workspace.set_custom_surface(filter_surface)
	filter_surface.add_theme_constant_override("separation", 14)
	var filter_title := Label.new()
	filter_title.text = "Collection filters"
	filter_title.add_theme_font_override("font", Style.DISPLAY_FONT)
	filter_title.add_theme_font_size_override("font_size", 25)
	filter_surface.add_child(filter_title)
	filter_surface.add_child(filter_actions)
	filter_actions.add_theme_constant_override("separation", Density.SECTION)
	_management_button("Reset filters", filter_actions, _reset_filters)
	_management_button("Done", filter_actions, _close_focus)
	_build_search()
	_build_sort()
	workspace.set_custom_surface(null)
	get_window().size_changed.connect(_fit_archive)
	shade.hide()


func show_ship(ship: Resource) -> void:
	show_cards(
		ship.starting_cards if not ship.starting_cards.is_empty() else Library.CARDS,
		ship.ship_name + " · Starting Deck"
	)


func show_cards(values: Array, caption: String, capacity: int = 0, over_reward: bool = false) -> void:
	close_workspace()
	expedition = null
	_fit_surface()
	gallery.archive_layout = false
	gallery.inspection_enabled = true
	gallery.archive_compact = false
	gallery.sorting.custom_minimum_size = Vector2(140, 48)
	gallery.sorting.remove_theme_font_size_override("font_size")
	split.hide()
	var column := frame.get_child(0)
	if gallery.get_parent() != column: gallery.reparent(column)
	if gallery.sorting.get_parent() != gallery.filters: gallery.sorting.reparent(gallery.filters)
	gallery.sorting.show()
	while gallery.sorting.item_count > 4: gallery.sorting.remove_item(gallery.sorting.item_count - 1)
	if gallery.sort_mode > 3:
		gallery.sort_mode = 0
		gallery.sorting.select(0)
	if composition.get_parent() != column: composition.reparent(column)
	column.move_child(composition, 1)
	composition.show()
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
	HoloMotion.open_window(shade, true)
	_reveal_cards.call_deferred()
	return_button.grab_focus()


func show_expedition(state: Resource, over_offer := false) -> void:
	close_workspace()
	upgrade_receipt.hide()
	if not embedded: previous_focus = get_viewport().gui_get_focus_owner()
	expedition = state
	gallery.archive_layout = embedded
	gallery.inspection_enabled = true
	layer = 150 if over_offer else 110
	inspector.layer = 160 if over_offer else 125
	title.text = state.ship().ship_name + " · Tactical Archive"
	if gallery.get_parent() != browse: gallery.reparent(browse)
	browse.move_child(gallery, 2)
	if gallery.sorting.get_parent() != advanced: gallery.sorting.reparent(advanced)
	gallery.sorting.hide()
	while gallery.sorting.item_count < SORT_LABELS.size():
		gallery.sorting.add_item(SORT_LABELS[gallery.sorting.item_count])
	workspace.layer = 126 if embedded else layer + 16
	gallery.filters.hide()
	if composition.get_parent() != browse: composition.reparent(browse)
	composition.visible = summary_button.button_pressed
	equipped_only = true
	unequipped_only = false
	collection_filter.select(0)
	keyword.clear()
	for select in [family_filter, tier_filter, category_filter]: select.select(0)
	upgradeable_filter.set_pressed_no_signal(false)
	gallery.category = "All"
	split.show()
	_fit_surface()
	_fit_archive()
	management.show()
	HoloMotion.open_window(shade, true)
	_show_collection()
	if not embedded: return_button.grab_focus()


func _fit_surface() -> void:
	if embedded: Safe.apply(margin, 0, Vector4.ZERO)
	else: Safe.fit(margin, 20)
	frame.add_theme_stylebox_override("panel", embedded_frame if embedded else standalone_frame)
	var header := frame.get_child(0).get_child(0) if frame.get_child_count() > 0 else null
	if header != null: header.visible = not embedded
	if not is_instance_valid(workspace): return
	shade.color.a = 0.0 if embedded else 1.0
	gallery.set_archive_spacing(embedded)
	collection_filter.visible = not embedded
	scope_controls.visible = embedded
	upgradeable_filter.visible = embedded
	done_button.visible = embedded
	detail_scroll.focus_mode = Control.FOCUS_ALL if embedded else Control.FOCUS_NONE
	if advanced.get_parent() != filter_surface:
		advanced.reparent(filter_surface)
		filter_surface.move_child(advanced, 1)
	advanced.show()
	if embedded:
		if not workspace.active: workspace.set_custom_surface(dossier)
	else:
		if not workspace.active:
			workspace.set_custom_surface(null)
			if dossier.get_parent() != split: dossier.reparent(split)
			dossier.show()


func _fit_archive() -> void:
	if not split.visible: return
	var metrics = Metrics.measure(get_viewport().get_visible_rect().size, Vector2(get_window().size))
	gallery.archive_compact = embedded and metrics.mode == Metrics.Mode.COMPACT
	browse.size_flags_stretch_ratio = (1.75 if metrics.mode == Metrics.Mode.WIDE else 1.55) if embedded else 1.4
	split.add_theme_constant_override("separation", Density.SECTION if embedded else 20)
	collection_filter.fit_to_longest_item = not embedded
	browse.add_theme_constant_override("separation", Density.GAP)
	dossier.add_theme_constant_override("separation", Density.GAP)
	for item in [keyword, collection_filter, search_button, sort_button, filter_button, inspect_button, equip_button,
			swap_list, upgrade_button, summary_button, cancel_swap, done_button, family_filter, tier_filter, category_filter, gallery.sorting] + scope_buttons + effect_buttons:
		item.add_theme_font_size_override("font_size", Density.font(metrics, "navigation"))
		item.custom_minimum_size.y = Density.action(metrics)
	for button in [search_button, sort_button, filter_button] + effect_buttons:
		button.add_theme_constant_override("icon_max_width", roundi(Density.action(metrics) * 0.48))
		button.custom_minimum_size.x = Density.action(metrics)
	for item in [family_filter, tier_filter, category_filter, upgradeable_filter, gallery.sorting, search_done, search_clear, sort_done] + filter_actions.get_children() + sort_buttons:
		item.add_theme_font_size_override("font_size", Density.font(metrics, "navigation"))
		item.custom_minimum_size.y = metrics.action_height(62)
	selection.add_theme_font_size_override("font_size", Density.font(metrics, "heading"))
	feedback.add_theme_font_size_override("font_size", Density.font(metrics, "label"))
	upgrade_receipt.add_theme_font_size_override("font_size", Density.font(metrics, "label"))
	keyword.custom_minimum_size.x = 64
	results_label.add_theme_font_size_override("font_size", Density.font(metrics, "label"))
	search_results.add_theme_font_size_override("font_size", Density.font(metrics, "label"))
	effect_text.add_theme_font_size_override("normal_font_size", Density.font(metrics, "body"))
	effect_text.add_theme_font_size_override("bold_font_size", Density.font(metrics, "body"))
	composition.readout.add_theme_font_size_override("normal_font_size", Density.font(metrics, "label"))
	selection.autowrap_mode = TextServer.AUTOWRAP_OFF
	gallery._fit()


func inspect_owned(id: String) -> void:
	if expedition == null or (embedded and not expedition.owns_card(id)): return
	if embedded:
		if not expedition.card_equipped(id): equipped_only = false
		elif unequipped_only: equipped_only = false
		unequipped_only = false
	collection_filter.select(0)
	keyword.clear()
	for select in [family_filter, tier_filter, category_filter]: select.select(0)
	upgradeable_filter.set_pressed_no_signal(false)
	gallery.category = "All"
	_show_collection(id)
	if embedded and current_card != null: _open_card()


func _matches(card: Resource) -> bool:
	var words: String = (card.card_name + " " + card.description + " " + " ".join(card.mechanical_tags)).to_lower()
	var query := keyword.text.strip_edges().to_lower()
	return ((query.is_empty() or words.contains(query))
		and (family_filter.selected == 0 or card.family == family_filter.text.to_lower())
		and (tier_filter.selected == 0 or card.tier == tier_filter.selected)
		and (category_filter.selected == 0 or Gallery.matches(card, category_filter.text))
		and (not embedded or not upgradeable_filter.button_pressed
			or card.upgrade_level < mini(card.max_upgrades, card.upgrade_effects.size())))


func _preview() -> void:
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
	if embedded:
		effect_text.text = _upgrade_journey(current_card)
		return
	preview = Portrait.new()
	preview.card_data = current_card
	preview.inspection_enabled = false
	preview.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	preview_row.add_child(preview)
	preview_row.move_child(preview, 0)
	preview.set_card_scale(clampf(shade.size.x / 1040.0, 0.9, 1.22))
	preview.pressed.connect(_inspect)
	preview.accessibility_name = "Inspect " + current_card.card_name
	effect_text.text = current_card.description
	if current_card.upgrade_level < mini(current_card.max_upgrades, current_card.upgrade_effects.size()):
		var next: Resource = current_card.with_upgrade(current_card.upgrade_level + 1)
		var levels := ["Base", "I", "II"]
		var start: int = current_card.upgrade_level
		var break_line := "\n\n" if not effect_text.text.is_empty() else ""
		effect_text.text += "%s[b]%s → %s[/b]\n%s" % [break_line, levels[start], levels[start+1], comparison(current_card, next)]
	HoloMotion.reveal(preview, 0.12)


static func _upgrade_journey(card: Resource) -> String:
	var base: Resource = card.get_meta("inspection_base", card)
	var maximum: int = mini(base.max_upgrades, base.upgrade_effects.size())
	var sections := PackedStringArray(["[color=9adce9]%d %s[/color]\n%s" % [
		card.cost, card.family.capitalize(), card.description]])
	var previous := base
	for stage in maximum + 1:
		var variant: Resource = base if stage == 0 else base.with_upgrade(stage)
		var status := "CURRENT" if stage == card.upgrade_level else ("COMPLETED" if stage < card.upgrade_level else "FUTURE")
		var title := "Base" if stage == 0 else "›".repeat(stage) + "  +" + str(stage)
		sections.append("[b]%s   ·   %s[/b]%s" % [title, status,
			"\n" + comparison(previous, variant) if stage > 0 else ""])
		previous = variant
	return "\n\n".join(sections)


func _change_scope(equipped: bool) -> void:
	_change_scope_index(0 if equipped else 1)


func _scope_index() -> int:
	return 2 if unequipped_only else (0 if equipped_only else 1)


func _change_scope_index(index: int) -> void:
	if _scope_index() == index:
		scope_buttons[index].set_pressed_no_signal(true)
		return
	equipped_only = index == 0
	unequipped_only = index == 2
	_show_collection()


func _reset_filters() -> void:
	keyword.clear()
	for select in [family_filter, tier_filter, category_filter]: select.select(0)
	upgradeable_filter.set_pressed_no_signal(false)
	gallery.sort_mode = 0
	gallery.sorting.select(0)
	_show_collection()


func _toolbar_button(caption: String, artwork: Texture2D, parent: Control, handler: Callable) -> Button:
	var button := _management_button("", parent, handler)
	button.icon = artwork
	button.toggle_mode = true
	button.tooltip_text = caption
	button.accessibility_name = caption
	button.custom_minimum_size = Vector2(42, 42)
	button.add_theme_constant_override("icon_max_width", 26)
	return button


func _change_effect(index: int) -> void:
	category_filter.select(0 if category_filter.selected == index else index)
	_show_collection()


func _build_search() -> void:
	add_child(search_surface)
	search_surface.add_theme_constant_override("separation", Density.SECTION)
	var heading := Label.new()
	heading.text = "Search cards"
	heading.add_theme_font_override("font", Style.DISPLAY_FONT)
	heading.add_theme_font_size_override("font_size", 25)
	search_surface.add_child(heading)
	var row := HBoxContainer.new()
	search_surface.add_child(row)
	keyword.placeholder_text = "Name, effect or tag"
	keyword.tooltip_text = "Search card names, effects and tags"
	keyword.accessibility_name = keyword.tooltip_text
	keyword.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	keyword.clear_button_enabled = true
	row.add_child(keyword)
	keyword.text_changed.connect(func(_value): _show_collection())
	keyword.text_submitted.connect(func(_value): _close_focus())
	search_clear = _management_button("Clear", row, func():
		keyword.clear()
		_show_collection()
		keyword.grab_focus())
	search_done = _management_button("Done", row, _close_focus)
	search_surface.add_child(search_results)
	search_results.add_theme_color_override("font_color", Holo.DEFAULT.muted)
	search_surface.hide()


func _build_sort() -> void:
	add_child(sort_surface)
	sort_surface.add_theme_constant_override("separation", Density.SECTION)
	var heading := Label.new()
	heading.text = "Sort cards"
	heading.add_theme_font_override("font", Style.DISPLAY_FONT)
	heading.add_theme_font_size_override("font_size", 25)
	sort_surface.add_child(heading)
	sort_surface.add_child(sort_choices)
	sort_choices.add_theme_constant_override("h_separation", Density.GAP)
	sort_choices.add_theme_constant_override("v_separation", Density.GAP)
	for i in SORT_LABELS.size():
		var button := _management_button(SORT_LABELS[i], sort_choices, _choose_sort.bind(i))
		button.toggle_mode = true
		button.add_theme_color_override("font_pressed_color", Holo.DEFAULT.edge)
		sort_buttons.append(button)
	sort_done = _management_button("Done", sort_surface, _close_focus)
	sort_surface.hide()


func _show_tool(mode: String, surface: Control, height: float, initial: Control) -> void:
	if expedition == null: return
	if workspace.active:
		_close_focus()
		return
	focus_mode_name = mode
	gallery.set_interaction_enabled(false)
	workspace.set_custom_surface(surface)
	var options := {"policy": Focus.Policy.TACTICAL, "descriptor_height": height,
		"centered": true, "top_aligned": mode == "search"}
	if mode == "search":
		workspace.register_target(&"archive.search.field", keyword)
		options.native_directional = [&"archive.search.field"]
	workspace.present(options)
	initial.grab_focus()


func _open_search() -> void:
	search_button.set_pressed_no_signal(true)
	_show_tool("search", search_surface, 190.0, keyword)


func _open_sort() -> void:
	for i in sort_buttons.size(): sort_buttons[i].set_pressed_no_signal(i == gallery.sort_mode)
	sort_button.set_pressed_no_signal(true)
	_show_tool("sort", sort_surface, 390.0, sort_buttons[gallery.sort_mode])


func _choose_sort(index: int) -> void:
	gallery.sort_mode = index
	gallery.sorting.select(index)
	_show_collection()
	_close_focus()


func _toggle_filters() -> void:
	filter_button.set_pressed_no_signal(true)
	_show_tool("filters", filter_surface, 320.0, family_filter)


func _open_card(origin := Rect2()) -> void:
	if not embedded or current_card == null or upgrade_returning: return
	upgrade_receipt.hide()
	focus_mode_name = "card"
	gallery.set_interaction_enabled(false)
	gallery.scroll.follow_focus = false
	focus_origin = origin
	workspace.set_custom_surface(dossier)
	var visual := _focus_face(current_card, false)
	var next_face: Control
	if current_card.upgrade_level < mini(current_card.max_upgrades, current_card.upgrade_effects.size()):
		next_face = _focus_face(current_card.with_upgrade(current_card.upgrade_level + 1), true)
		next_face.accessibility_name = "Next upgrade"
	visual.accessibility_name = "Current card"
	workspace.register_target(&"archive.details", detail_scroll)
	workspace.present({"origin": origin, "policy": Focus.Policy.TACTICAL,
		"native_directional": [&"archive.details"]}, visual, Vector2(198, 294), next_face)
	if upgrade_button.is_visible_in_tree() and not upgrade_button.disabled: upgrade_button.grab_focus()
	else: done_button.grab_focus()


func _focus_face(card: Resource, next: bool) -> Control:
	var face = CardScene.instantiate()
	face.use_collection_face(32.0)
	face.card_data = card
	face.inspection_enabled = false
	face.focus_mode = Control.FOCUS_NONE
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in face.get_children():
		if child is Control: child.mouse_filter = Control.MOUSE_FILTER_IGNORE
	face.get_node("DiscardButton").hide()
	var stage := Label.new()
	stage.name = "UpgradeRole"
	stage.text = ("NEXT" if next else "CURRENT") + " · " + ["BASE", "+1", "+2"][clampi(card.upgrade_level, 0, 2)]
	stage.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stage.add_theme_color_override("font_color", Holo.DEFAULT.reward if next else Holo.DEFAULT.text)
	stage.add_theme_font_override("font", Style.DISPLAY_FONT)
	stage.add_theme_font_size_override("font_size", 17)
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.position = Vector2(8, 259)
	stage.size = Vector2(182, 26)
	face.add_child(stage)
	return face


func _scroll_card_details(event: InputEvent) -> void:
	if not embedded or not detail_scroll.has_focus(): return
	var step := 0
	if event.is_action_pressed("ui_down"): step = 50
	if event.is_action_pressed("ui_up"): step = -50
	if step == 0: return
	var bar := detail_scroll.get_v_scroll_bar()
	var target := clampf(bar.value + step, 0.0, maxf(0.0, bar.max_value - bar.page))
	if not is_equal_approx(target, bar.value):
		bar.value = target
		detail_scroll.accept_event()


func close_workspace() -> void:
	if is_instance_valid(workspace): workspace.dismiss(false, false)


func _close_focus() -> void:
	workspace.dismiss()


func _workspace_dismissed() -> void:
	upgrade_return_revision += 1
	var returned := upgrade_returning
	upgrade_returning = false
	gallery.set_interaction_enabled(true)
	var was_card := focus_mode_name == "card"
	done_button.disabled = false
	if returned and current_card != null and expedition != null: _refresh_management()
	var old_mode := focus_mode_name
	focus_mode_name = ""
	_sync_toolbar()
	if shade.is_visible_in_tree() and not get_tree().paused:
		match old_mode:
			"search": search_button.grab_focus()
			"sort": sort_button.grab_focus()
			"filters": filter_button.grab_focus()
	if was_card and shade.is_visible_in_tree() and not get_tree().paused:
		var target: Control = scope_buttons[_scope_index()]
		var selected: String = gallery.selected_identity
		for tile in gallery.grid.get_children():
			if tile.card_data.identity_key() == selected and gallery.scroll.get_global_rect().encloses(tile.get_global_rect()):
				target = tile
				break
		target.grab_focus()
	gallery.scroll.follow_focus = true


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
	if embedded:
		values = expedition.player_pool() if equipped_only else expedition.owned_cards()
		if unequipped_only:
			values = values.filter(func(card): return not expedition.card_equipped(card.identity_key()))
		for index in scope_buttons.size(): scope_buttons[index].set_pressed_no_signal(index == _scope_index())
	else:
		match collection_filter.selected:
			1: values = expedition.player_pool()
			2: values = expedition.owned_cards().filter(func(card): return card.upgrade_level < mini(card.max_upgrades, card.upgrade_effects.size()))
			3: values = expedition.owned_cards().filter(func(card): return not expedition.card_equipped(card.identity_key()))
			_: values = expedition.owned_cards()
	gallery.acquisition_order.clear()
	var acquired: Array[Resource] = expedition.acquired_cards
	for index in acquired.size(): gallery.acquisition_order[acquired[index].identity_key()] = index
	var scope_count := values.size()
	values = values.filter(_matches)
	composition.show_roles = true
	composition.display(expedition.player_pool(), expedition.deck_limit())
	gallery.ownership.clear()
	for card in values:
		var id: String = card.identity_key()
		gallery.ownership[id] = "Equipped" if expedition.card_equipped(id) else "Unequipped"
	gallery.set_cards(values, anchor, retain)
	results_label.text = "%d / %d cards" % [values.size(), scope_count]
	search_results.text = "%d matching cards" % values.size()
	_sync_toolbar()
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


func _sync_toolbar() -> void:
	for i in effect_buttons.size(): effect_buttons[i].set_pressed_no_signal(i == category_filter.selected)
	var active := int(family_filter.selected > 0) + int(tier_filter.selected > 0)
	if embedded and upgradeable_filter.button_pressed: active += 1
	filter_button.set_pressed_no_signal(active > 0 or focus_mode_name == "filters")
	filter_button.text = str(active) if active > 0 else ""
	filter_button.tooltip_text = "Advanced card filters · %d active" % active
	filter_button.accessibility_name = filter_button.tooltip_text
	search_button.set_pressed_no_signal(not keyword.text.strip_edges().is_empty() or focus_mode_name == "search")
	search_button.tooltip_text = "Search cards" if keyword.text.is_empty() else "Search: " + keyword.text
	search_button.accessibility_name = search_button.tooltip_text
	sort_button.set_pressed_no_signal(focus_mode_name == "sort")
	sort_button.tooltip_text = "Sort cards · " + SORT_LABELS[gallery.sort_mode]
	sort_button.accessibility_name = sort_button.tooltip_text


func _select(card: Resource) -> void:
	if upgrade_returning: return
	if expedition == null:
		inspector.present(card, null, true)
		return
	current_card = card
	swap_cancelled = false
	feedback.hide()
	gallery.select_identity(card.identity_key() if card else "")
	_refresh_management()
	if embedded and card != null:
		for tile in gallery.grid.get_children():
			if tile.card_data == card:
				_open_card(tile.get_global_rect())
				return
		_open_card()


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
	if not expedition.owns_card(id): return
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
	upgrade_button.text = "Fully upgraded" if current_card.upgrade_level >= maximum else "Upgrade to " + ["+1", "+2"][current_card.upgrade_level]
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
	if upgrade_returning or current_card == null or equip_button.disabled:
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
		if embedded and workspace.active: _open_card(focus_origin)
		Sound.play(&"ui_confirm", self)


func _upgrade() -> void:
	if embedded and (not workspace.active or focus_mode_name != "card"): return
	if upgrade_returning or current_card == null or upgrade_button.disabled:
		return
	var id: String = current_card.identity_key()
	var card_name: String = current_card.card_name
	var anchor: Dictionary = gallery.scroll_anchor()
	var level: int = current_card.upgrade_level + 1
	if expedition.spend_card_upgrade(id):
		Sound.play(&"upgrade_acquired", self)
		_show_collection(id, anchor)
		var message := "%s upgraded to %s · %d card upgrades available" % [card_name, ["+1", "+2"][level - 1], expedition.skills.upgrades]
		if embedded and workspace.active:
			upgrade_returning = true
			upgrade_return_revision += 1
			upgrade_button.disabled = true
			equip_button.disabled = true
			done_button.disabled = true
			upgrade_receipt.text = message
			upgrade_receipt.show()
			_return_upgraded_card(id, upgrade_return_revision)
		else:
			feedback.text = message
			feedback.show()


func _return_upgraded_card(id: String, revision: int) -> void:
	# The gallery owns scroll restoration and materialization. Wait for the
	# rebuilt tiles to settle before choosing the upgraded identity's destination.
	if HoloMotion.duration(0.20) > 0.0:
		for frame_index in 3: await get_tree().process_frame
	if revision != upgrade_return_revision or not upgrade_returning or not workspace.active or focus_mode_name != "card":
		return
	var destination := Rect2()
	for tile in gallery.grid.get_children():
		if tile.card_data.identity_key() == id and gallery.scroll.get_global_rect().encloses(tile.get_global_rect()):
			destination = tile.get_global_rect()
			break
	done_button.disabled = false
	if is_instance_valid(workspace._comparison):
		var role := workspace._comparison.get_node_or_null("UpgradeRole") as Label
		if role != null: role.text = role.text.replace("NEXT", "UPGRADED")
	workspace.accept_comparison(destination)
	HoloMotion.reveal(upgrade_receipt, 0.15)


func _swap_selected(index: int) -> void:
	if current_card == null: return
	equip_button.disabled = index <= 0 or not expedition.can_manage_progression()
	equip_button.text = "Swap Cards"
	if embedded and index > 0:
		_preview()
		var outgoing := str(swap_list.get_item_metadata(index))
		for card in expedition.player_pool():
			if card.identity_key() != outgoing: continue
			outgoing_face = Portrait.new()
			outgoing_face.card_data = card
			outgoing_face.collection_status = "Outgoing"
			outgoing_face.inspection_enabled = false
			preview_row.add_child(outgoing_face)
			outgoing_face.set_card_scale(0.82)
			outgoing_face.accessibility_name = "Inspect outgoing " + card.card_name
			outgoing_face.pressed.connect(func(): inspector.present(card, null, true))
			effect_text.text = ("[b]RECEIVE[/b]  " + current_card.card_name + "\n" + current_card.description
				+ "\n\n[b]REMOVE[/b]  " + card.card_name + "\n" + card.description)
			break
	feedback.text = "Equip %s · Replace %s" % [current_card.card_name, swap_list.get_item_text(index)] if index > 0 else "Choose an outgoing card."
	feedback.show()


func _reveal_cards() -> void:
	if shade.visible: gallery.reveal_visible()


func _request_dismiss() -> void:
	if embedded:
		closed.emit()
		return
	HoloMotion.close_window(shade, dismiss, true)


func dismiss() -> void:
	if not shade.visible: return
	close_workspace()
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
	if not shade.visible or inspector.shade.visible or workspace.active: return
	if HoloMotion.window_closing(shade):
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_cancel"):
		_request_dismiss()
		get_viewport().set_input_as_handled()
	elif not embedded and (event.is_action_pressed("ui_focus_next") or event.is_action_pressed("ui_focus_prev")):
		var controls: Array[Control] = [return_button]
		for control in [collection_filter, search_button, sort_button, filter_button, inspect_button, swap_list, equip_button, upgrade_button] + effect_buttons + gallery.filters.get_children() + gallery.grid.get_children():
			if control is Button and control.is_visible_in_tree() and not control.disabled: controls.append(control)
		var step := 1 if event.is_action_pressed("ui_focus_next") else -1
		controls[posmod(controls.find(get_viewport().gui_get_focus_owner()) + step, controls.size())].grab_focus()
		get_viewport().set_input_as_handled()
