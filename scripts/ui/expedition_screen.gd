extends Control

const TacticalType = preload("res://scripts/ui/holographic/typography.gd")
const Holo = preload("res://scripts/ui/holographic/skin.gd")
const HoloMotion = preload("res://scripts/ui/holographic/motion.gd")
# RESPONSIBILITY: Own exploration controls and query-only encounter presentation.
# State inputs are borrowed for display; callbacks emit intent without mutating gameplay.
const Presentation = preload("res://scripts/ui/encounter_presentation.gd")
const Tile = preload("res://scripts/ui/encounter_tile.gd")
const SystemDetails = preload("res://scripts/ui/system_details.gd")
const Text = preload("res://scripts/ui/expedition_text.gd")
const Effects = preload("res://scripts/visual/visual_effects.gd")
var kind: String = ""
var view_revision: int = 0
var grid: GridContainer
var selected_approach: int = -1
var approach_buttons: Array[Button] = []
var mission_header: Label
const Header = preload("res://scenes/poi_header.tscn")
const TouchScroll = preload("res://scripts/ui/encounter_scroll.gd")

signal deck_requested
signal main_menu_requested
signal hull_requested
signal return_requested
signal cancel_requested
signal confirm_requested
signal jump_requested

const EdgeHUD = preload("res://scripts/ui/star_system_hud.gd")
var overview_hud: Control
var system_details_overlay: CanvasLayer
var _system_tactics: Button
var _details_state: Resource
var _showing_tactics := false
var focus_layout_size := Vector2(-1,-1)
var _focus_safe_insets := Vector4(-1,-1,-1,-1)
var _focus_dock_bounds := Vector2(-1,-1)
var _return_styles: Dictionary = {}
var _layout_queued := false
var compact_focus := false
var focus_transition := false
var focus_motion: Tween
var focus_backing: Panel
var dossier_frame_reveal: Control
var dossier_veil: ColorRect
var contact_summary: VBoxContainer
var contact_intel: VBoxContainer
var focus_link: Node2D
var focus_anchor_index := -1
var contextual_focus := false
const FocusLine = preload("res://scripts/ui/holographic/callout_line.gd")
const Spatial = preload("res://scripts/ui/holographic/spatial_anchor.gd")
var returning_from_focus := false
var body: HBoxContainer
var sidebar: VBoxContainer
var model_space: Control
var map_layer: Control
var command_overlay: Control
var derelict_arrival: Control
var _derelict_departure: Control
var _encounter_backing: StyleBox
var _derelict_seen: Dictionary = {}
var port_visit: Control
var poi_miniature: Control
var poi_intro: VBoxContainer
var dossier_backdrop: TextureRect
var _dossier_blur: SubViewport
var _dossier_map_alpha := 1.0
var _dossier_map_marker: CanvasItem
var _dossier_marker_alpha := 1.0
var _dossier_direction: CanvasItem
var _dossier_direction_alpha := 1.0
var _port_departure: Control
var _last_port_key := ""
var poi_reward_mode := false
var poi_reward_receipt: Control

var hull_pulse_period: float = 1.45
var hull_pulse_scale: float = 1.03
var hull_pulse_intensity: float = 0.22
var ui: MarginContainer
var title: Label
var heading_row: HBoxContainer
var deck_button: Button
var skill_button: Button
var legend: Button
var settings_button: Button
var resource_bar: HFlowContainer
var header: PanelContainer
var return_button: Button
var scroll: ScrollContainer
var view: VBoxContainer
var more_hint: Control
var footer: HBoxContainer
var confirmation: CanvasLayer
var approach_note: Label
var confirm_button: Button
var jump_button: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_ui()
	system_details_overlay = preload("res://scripts/ui/info_overlay.gd").new()
	system_details_overlay.stable_report_layout = true
	add_child(system_details_overlay)
	system_details_overlay.shade.visibility_changed.connect(_sync_report_render)
	_system_tactics = Button.new()
	_system_tactics.custom_minimum_size.y = 48
	Presentation.action(_system_tactics)
	system_details_overlay.extra.add_child(_system_tactics)
	_system_tactics.pressed.connect(func():
		if _details_state != null:
			_showing_tactics = not _showing_tactics
			_show_defense_details())
	for key in ["normal_font_size","bold_font_size"]: system_details_overlay.body.add_theme_font_size_override(key,18)
	resized.connect(_request_layout)
	get_window().size_changed.connect(_request_layout)
	body.item_rect_changed.connect(_request_layout)
	model_space.item_rect_changed.connect(_request_layout)
	sidebar.item_rect_changed.connect(_request_layout)
	view.resized.connect(_request_layout)
	view.minimum_size_changed.connect(_request_layout)
	_request_layout()


func _build_ui() -> void:
	var backdrop = ColorRect.new()
	backdrop.color = Color("0e1a28")
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	ui = MarginContainer.new()
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.visibility_changed.connect(_sync_dossier_backdrop)
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for edge in ["left", "right", "top", "bottom"]:
		ui.add_theme_constant_override("margin_" + edge, 24)
	add_child(ui)
	var column = VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 4)
	ui.add_child(column)
	title = _label("", 24)
	title.autowrap_mode = TextServer.AUTOWRAP_OFF
	title.clip_text = true
	heading_row = HBoxContainer.new()
	heading_row.add_theme_constant_override("separation", 8)
	column.add_child(heading_row)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading_row.add_child(title)
	deck_button = Button.new()
	deck_button.text = "Deck"
	deck_button.custom_minimum_size = Vector2(64, 44)
	Presentation.action(deck_button, false, Holo.STRATEGIC)
	deck_button.pressed.connect(deck_requested.emit)
	heading_row.add_child(deck_button)
	skill_button = Button.new()
	skill_button.text = "Skills"
	skill_button.custom_minimum_size = Vector2(70, 44)
	Presentation.action(skill_button, false, Holo.STRATEGIC)
	heading_row.add_child(skill_button)
	skill_button.hide()
	legend = Button.new()
	legend.text = "Reference"
	legend.tooltip_text = "Game Reference"
	legend.custom_minimum_size = Vector2(100, 44)
	Presentation.action(legend, false, Holo.STRATEGIC)
	heading_row.add_child(legend)
	settings_button = preload("res://scripts/ui/settings_button.gd").new()
	settings_button.style = Holo.STRATEGIC
	heading_row.add_child(settings_button)
	settings_button.main_menu_requested.connect(main_menu_requested.emit)
	resource_bar = preload("res://scripts/ui/resource_bar.gd").new()
	resource_bar.pulse_period = hull_pulse_period
	resource_bar.pulse_scale = hull_pulse_scale
	resource_bar.pulse_intensity = hull_pulse_intensity
	column.add_child(resource_bar)
	resource_bar.hull_requested.connect(hull_requested.emit)
	legend.pressed.connect(func(): resource_bar.overlay.show_legend())
	body = HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(body)
	model_space = Control.new()
	model_space.mouse_filter = Control.MOUSE_FILTER_IGNORE
	model_space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	model_space.size_flags_stretch_ratio = 0.48
	body.add_child(model_space)
	model_space.hide()
	sidebar = VBoxContainer.new()
	sidebar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sidebar.size_flags_stretch_ratio = 0.52
	sidebar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(sidebar)
	header = Header.instantiate()
	sidebar.add_child(header)
	header.return_requested.connect(return_requested.emit)
	return_button = header.return_button
	scroll = TouchScroll.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sidebar.add_child(scroll)
	view = VBoxContainer.new()
	view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	view.add_theme_constant_override("separation", 10)
	scroll.add_child(view)
	more_hint = preload("res://scripts/ui/scroll_edge_fade.gd").new()
	more_hint.scroll = scroll
	more_hint.hide()
	add_child(more_hint)
	footer = HBoxContainer.new()
	footer.add_theme_constant_override("separation", 16)
	confirmation = preload("res://scripts/ui/approach_confirmation.gd").new()
	add_child(confirmation)
	confirmation.cancelled.connect(cancel_requested.emit)
	confirmation.column.add_child(footer)
	confirmation.column.move_child(footer, 1)
	var shared = _label("", 20)
	approach_note = shared
	shared.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(shared)
	confirm_button = confirmation.initiate
	confirm_button.pressed.connect(confirm_requested.emit)
	jump_button = Button.new()
	jump_button.custom_minimum_size = Vector2(210,44)
	jump_button.add_theme_font_size_override("font_size", 18)
	jump_button.add_theme_font_override("font", Presentation.UI_FONT)
	Presentation.action(jump_button, false, Holo.STRATEGIC)
	jump_button.pressed.connect(jump_requested.emit)
	# Reserve the compact slot while other views hide its action, keeping the HUD stable.
	var jump_slot := Control.new()
	jump_slot.custom_minimum_size = Vector2(230,50)
	jump_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heading_row.add_child(jump_slot)
	heading_row.move_child(jump_slot,1)
	jump_slot.add_child(jump_button)
	jump_button.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	jump_button.clip_text = true
	overview_hud = EdgeHUD.new()
	add_child(overview_hud)
	var utility_actions: Array[Button] = [deck_button, legend, settings_button]
	overview_hud.bind_controls(resource_bar, jump_button, utility_actions, skill_button)
	overview_hud.geometry_changed.connect(_request_layout)
	focus_backing = Panel.new()
	focus_backing.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var backing := Presentation.style(Presentation.COLORS.special)
	backing.bg_color = Color(0.035,0.075,0.12,0.88)
	backing.border_width_top = 1.0
	focus_backing.add_theme_stylebox_override("panel",backing)
	add_child(focus_backing)
	dossier_frame_reveal = preload("res://scripts/ui/dossier_frame_reveal.gd").new()
	focus_backing.add_child(dossier_frame_reveal)
	move_child(focus_backing,1)
	focus_backing.hide()
	focus_link = FocusLine.new()
	add_child(focus_link)
	focus_link.hide()
	set_process(false)


func set_system_name(value: String) -> void:
	title.text = value
	overview_hud.system_name = value
	overview_hud.refresh()

func _label(text: String, font_size: int = 20) -> Label:
	if contextual_focus: font_size = mini(font_size,18)
	elif compact_focus: font_size = mini(font_size,24)
	var label = Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func mount_map(map: Control) -> void:
	map_layer = map
	_sync_report_render()
	map.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	if poi_reward_mode: map.size = size
	add_child(map)
	move_child(map, 1)
	_sync_map_rect()
	_request_layout()

func _sync_report_render() -> void:
	if is_instance_valid(map_layer) and map_layer.has_method("set_report_suspended"):
		map_layer.set_report_suspended(system_details_overlay.shade.visible
			or (is_instance_valid(command_overlay) and command_overlay.visible)
			or (is_instance_valid(dossier_backdrop) and dossier_backdrop.visible))


func map_layout(enabled: bool, focused: bool, inspecting := false, destination_index := -1) -> void:
	overview_hud.persistent_focus = enabled and focused and (kind == "poi" or inspecting) and overview_hud.tactical
	focus_anchor_index = destination_index if overview_hud.persistent_focus else -1
	_set_compact_focus(enabled and focused)
	set_process(contextual_focus)
	overview_hud.set_mode(EdgeHUD.Mode.FOCUS if enabled and focused else (EdgeHUD.Mode.OVERVIEW if enabled and kind == "system" else EdgeHUD.Mode.HIDDEN))
	overview_hud._sync_strategic_controls()
	overview_hud.queue_layout()
	ui.visible = not (enabled and not focused and kind == "system")
	# Keep bright celestial bodies from washing out the existing PoI header.
	header.get_node("TextBacking").color.a = 0.0
	model_space.visible = enabled
	sidebar.visible = not enabled or focused
	if enabled:
		model_space.size_flags_stretch_ratio = (0.5 if kind in ["preview","chasedown"] else 0.60) if focused else 1.0
		sidebar.size_flags_stretch_ratio = (0.5 if kind in ["preview","chasedown"] else 0.40) if focused else 0.52
		if contextual_focus:
			# Retain a large map presence; clamp the command card to a readable width.
			_fit_contextual_width()
	if returning_from_focus and enabled and not focused and not overview_hud.tactical:
		_fade_focus(overview_hud)
	returning_from_focus = false
	_sync_map_rect()

# Static geometry changes are coalesced; animated map/VFX nodes keep their own processing.
func _request_layout() -> void:
	if _layout_queued or not is_inside_tree(): return
	_layout_queued = true
	_apply_geometry.call_deferred()


func _apply_geometry() -> void:
	_layout_queued = false
	if not is_inside_tree(): return
	if ui.visible and kind == "system" and is_instance_valid(grid):
		# Fit six tiles plus the separate service button in the existing scroll area.
		var available_height: float = scroll.size.y - 14
		for child in view.get_children():
			if child != grid:
				available_height -= child.size.y + view.get_theme_constant("separation")
		for tile in grid.get_children():
			tile.minimum_height = maxf(100, available_height / 2)
	if is_instance_valid(poi_miniature) and poi_miniature.get("_kind") == "occupied_planet":
		var metrics = preload("res://scripts/ui/responsive_metrics.gd").from_control(self)
		for info in view.find_children("*", "", true, false):
			if info is Label and info.has_meta("planetary_info_size"):
				var preferred: int = int(info.get_meta("planetary_info_size"))
				if metrics.output.y >= 600.0:
					preferred = int(info.get_meta("planetary_desktop_size", preferred))
				var pixels: int = metrics.font_pixels(preferred, 12)
				if info.get_theme_font_size("font_size") != pixels:
					info.add_theme_font_size_override("font_size", pixels)
			elif info is Button and info.has_meta("planetary_action"):
				var target_height: float = metrics.action_height(52.0)
				if not is_equal_approx(info.custom_minimum_size.y, target_height):
					info.custom_minimum_size.y = target_height
				var action_font: int = metrics.font_pixels(20, 12)
				if info.get_theme_font_size("font_size") != action_font:
					info.add_theme_font_size_override("font_size", action_font)
	if compact_focus:
		_fit_focus()
		var target_height := 0.0
		if _has_poi_tableau():
			sidebar.size_flags_vertical = Control.SIZE_FILL
		else:
			var content_height := sidebar.get_minimum_size().y + view.get_combined_minimum_size().y
			target_height = minf(body.size.y, content_height)
		if not is_equal_approx(sidebar.custom_minimum_size.y, target_height):
			sidebar.custom_minimum_size.y = target_height
		var pad := Vector2(6,5) if contextual_focus else Vector2(10,8)
		var frame_rect := Rect2(sidebar.global_position - global_position, sidebar.size)
		if _has_poi_tableau():
			frame_rect = frame_rect.merge(Rect2(model_space.global_position - global_position, model_space.size))
		elif kind == "poi" and not header.encounter_caption.is_empty():
			# Keep body text clear of the slanted edge on standalone dossiers.
			frame_rect = frame_rect.grow_individual(16, 0, 4, 6)
		focus_backing.position = frame_rect.position - pad
		focus_backing.size = frame_rect.size + pad * 2
		if is_instance_valid(dossier_veil) and dossier_veil.visible:
			dossier_veil.position = focus_backing.position
			dossier_veil.size = focus_backing.size
	if is_instance_valid(derelict_arrival):
		derelict_arrival.fit_wreck(Rect2(model_space.global_position - global_position, model_space.size))
	if is_instance_valid(port_visit):
		port_visit.fit_port(Rect2(model_space.global_position - global_position, model_space.size))
	if is_instance_valid(poi_miniature):
		poi_miniature._sync_render()
	_sync_map_rect()
	if is_instance_valid(contact_summary) and is_instance_valid(map_layer) and map_layer.camera.viewing == &"tactical":
		map_layer.fit_contact_assessment(Rect2(model_space.global_position - map_layer.global_position, model_space.size))

func present_derelict_arrival(map: Control, visit_key: String, marker_origin: Vector2) -> void:
	if is_instance_valid(_derelict_departure): _derelict_departure.dismiss(false)
	var frozen: Texture2D = map.viewport.get_texture()
	# Keep the map mounted without drawing or processing it. The texture is
	# already on the GPU; the vignette never reads pixels back to the CPU.
	map.set_active(false)
	derelict_arrival = preload("res://scripts/presentation/star_system/derelict_arrival.gd").new()
	add_child(derelict_arrival)
	move_child(derelict_arrival, map.get_index() + 1)
	var motion := HoloMotion.duration(1.0) > 0.0 and not preload("res://scripts/ui/menu_preferences.gd").skip_cinematics()
	derelict_arrival.present(frozen, motion, _derelict_seen.has(visit_key), marker_origin)
	focus_layout_size = Vector2(-1, -1)
	_derelict_seen[visit_key] = true
	_cancel_focus_motion()
	focus_link.hide()
	_request_layout()


# Only the two live cinematic visits use this treatment; map inspection does not.
func style_poi_frame(accent: Color) -> void:
	if _encounter_backing == null:
		_encounter_backing = focus_backing.get_theme_stylebox("panel")
	var plate := Holo.instrument_frame(accent, 0.88, 12.0)
	plate.bg_color = Color("101b26b8") if _has_poi_tableau() else Color("101b26f0")
	plate.border_color = Color("44dce8")
	plate.border_width_top = 1.5
	plate.details = 0
	focus_backing.add_theme_stylebox_override("panel", plate)
	var seconds := HoloMotion.duration(0.30 if _has_poi_tableau() else 0.20, true)
	if preload("res://scripts/ui/menu_preferences.gd").skip_cinematics(): seconds = 0.0
	dossier_frame_reveal.reveal(seconds)
	_reveal_dossier(accent)
	_request_layout()


func _reveal_dossier(accent: Color) -> void:
	if not HoloMotion.ScreenReveal.enabled(): return
	# Wait for the responsive frame's geometry instead of sweeping an old or
	# full-screen rectangle during the first layout pass.
	_apply_geometry()
	if not is_instance_valid(dossier_veil):
		dossier_veil = HoloMotion.ScreenReveal.mount(self)
	dossier_veil.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	dossier_veil.position = focus_backing.position
	dossier_veil.size = focus_backing.size
	dossier_veil.play(HoloMotion.ScreenReveal.DOSSIER_OPEN * 1.5, accent)


func style_encounter_panel(caption: String) -> void:
	style_poi_frame(Color("7cb6c9"))
	header.encounter_caption = caption
	header.image.hide()
	header.title.add_theme_font_override("font", TacticalType.face(TacticalType.Identity))
	header.title.add_theme_color_override("font_color", Color("edf7ff"))
	Holo.tactical_action(return_button, false, Color("9bb9cd"), true)
	return_button.text = "Leave"
	return_button.tooltip_text = "Leave " + header.title.text
	return_button.accessibility_name = return_button.tooltip_text
	return_button.custom_minimum_size = Vector2(76, 48)
	return_button.offset_left = -86
	return_button.offset_right = -8
	return_button.offset_top = 8
	return_button.offset_bottom = 56
	header._fit()
	view.add_theme_constant_override("separation", 8)
	_request_layout()


func _reset_encounter_panel() -> void:
	if is_instance_valid(dossier_veil): dossier_veil.cancel()
	if _encounter_backing == null: return
	dossier_frame_reveal.reveal(0.0)
	focus_backing.add_theme_stylebox_override("panel", _encounter_backing)
	_encounter_backing = null
	header.encounter_caption = ""
	header.title.remove_theme_font_override("font")
	header.image.show()
	header._fit()


func _end_derelict(restore_map := false) -> void:
	if not is_instance_valid(derelict_arrival):
		if not restore_map and is_instance_valid(_derelict_departure): _derelict_departure.dismiss(false)
		return
	derelict_arrival.dismiss(restore_map)
	_derelict_departure = derelict_arrival if restore_map else null
	derelict_arrival = null


func present_port_visit(map: Control, visit_key: String, marker: Vector2) -> void:
	if is_instance_valid(_port_departure): _port_departure.dismiss(false)
	var texture: Texture2D = map.viewport.get_texture()
	map.set_active(false)
	port_visit = preload("res://scripts/presentation/star_system/outpost_arrival.gd").new()
	add_child(port_visit)
	move_child(port_visit, map.get_index() + 1)
	var motion := HoloMotion.duration(1.0) > 0.0 and not preload("res://scripts/ui/menu_preferences.gd").skip_cinematics()
	port_visit.present(texture, marker, motion, _last_port_key == visit_key)
	focus_layout_size = Vector2(-1, -1)
	_last_port_key = visit_key
	set_port_visit_visible(true)
	_request_layout()


func set_port_visit_visible(active: bool) -> void:
	port_visit.set_port_visible(active)
	if active:
		_cancel_focus_motion()
		focus_link.hide()


func end_port_visit(restore_map: bool) -> void:
	if not is_instance_valid(port_visit):
		if not restore_map and is_instance_valid(_port_departure): _port_departure.dismiss(false)
		return
	port_visit.dismiss(restore_map)
	_port_departure = port_visit if restore_map else null
	port_visit = null


func _sync_map_rect() -> void:
	# A receipt reads the parked map texture; resizing it would discard the still.
	if poi_reward_mode: return
	if is_instance_valid(derelict_arrival) or (is_instance_valid(port_visit) and port_visit.visible): return
	if is_instance_valid(map_layer) and is_instance_valid(body):
		# Resizing the parked 3D viewport would discard the source of the still.
		if not is_instance_valid(dossier_backdrop) or not dossier_backdrop.visible:
			map_layer.position = Vector2.ZERO if overview_hud.active or compact_focus else body.global_position-global_position
			map_layer.size = size if overview_hud.active or compact_focus else body.size
		if overview_hud.active:
			map_layer.hud_regions = overview_hud.regions().duplicate()
			if compact_focus and return_button.visible: map_layer.hud_regions.append(return_button.get_global_rect())
			if contextual_focus: map_layer.hud_regions.append(focus_backing.get_global_rect())
		else: map_layer.hud_regions.clear()


func add_action(
	text: String, callback: Callable, disabled: bool = false, height: float = 64
) -> Button:
	var button = Button.new()
	button.text = text
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.custom_minimum_size.y = minf(height,52) if compact_focus else height
	button.add_theme_font_size_override("font_size", 20 if compact_focus else 22)
	button.disabled = disabled
	Presentation.action(button)
	var revision: int = view_revision
	button.pressed.connect(
		func():
			if revision == view_revision and button.is_inside_tree() and allows_activation():
				callback.call()
	)
	view.add_child(button)
	return button


func add_grid(columns: int) -> GridContainer:
	var result = GridContainer.new()
	result.columns = columns
	result.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	result.add_theme_constant_override("h_separation", 4 if contextual_focus else 10)
	result.add_theme_constant_override("v_separation", 4 if contextual_focus else 10)
	view.add_child(result)
	grid = result
	return result


func add_tile(
	parent: Node,
	heading: String,
	details: String,
	color: Color,
	callback: Callable,
	disabled: bool = false,
	centered: bool = false
) -> Button:
	var button = Tile.new()
	button.configure(heading, details, color, centered)
	if contextual_focus: button.set_contextual()
	elif compact_focus: button.set_compact(true)
	button.disabled = disabled
	button.refresh_style()
	var revision: int = view_revision
	button.pressed.connect(
		func():
			if revision == view_revision and button.is_inside_tree() and allows_activation() and not button.disabled:
				callback.call()
	)
	parent.add_child(button)
	return button


# Only one inexpensive blur pass is rendered; the map's GPU texture is
# retained without a CPU readback. The real map remains available for motion
# during a committed strategic-time sequence, and for outside-tap handling.
func _mount_dossier_backdrop() -> void:
	if not is_instance_valid(map_layer) or is_instance_valid(dossier_backdrop): return
	_dossier_map_alpha = map_layer.modulate.a
	_dossier_blur = SubViewport.new()
	_dossier_blur.size = Vector2i(384, 216)
	_dossier_blur.disable_3d = true
	_dossier_blur.world_2d = World2D.new()
	add_child(_dossier_blur)
	var source := TextureRect.new()
	source.texture = map_layer.viewport.get_texture()
	source.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	source.mouse_filter = Control.MOUSE_FILTER_IGNORE
	source.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/derelict_map_blur.gdshader")
	source.material = material
	_dossier_blur.add_child(source)
	# A Control must be attached before setting its full-rect layout. A
	# zero-sized input rendered the one-shot blur as an empty black image.
	source.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dossier_backdrop = TextureRect.new()
	dossier_backdrop.texture = _dossier_blur.get_texture()
	dossier_backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	dossier_backdrop.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	dossier_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dossier_backdrop)
	move_child(dossier_backdrop, map_layer.get_index() + 1)
	dossier_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sync_dossier_backdrop()


func _sync_dossier_backdrop() -> void:
	if not is_instance_valid(dossier_backdrop) or not is_instance_valid(ui): return
	dossier_backdrop.visible = ui.visible
	# Map markers have high relative z-indices. Inherit opacity from the map
	# root to suppress every chart overlay without disabling outside-tap input.
	# Strategic-time presentation restores the chart while the dossier is hidden.
	if is_instance_valid(map_layer):
		map_layer.modulate.a = 0.0 if dossier_backdrop.visible else _dossier_map_alpha
	_dossier_blur.render_target_update_mode = SubViewport.UPDATE_ONCE if ui.visible else SubViewport.UPDATE_DISABLED
	_sync_report_render()


func _clear_poi_miniature() -> void:
	if is_instance_valid(dossier_backdrop):
		if is_instance_valid(map_layer): map_layer.modulate.a = _dossier_map_alpha
		remove_child(dossier_backdrop)
		dossier_backdrop.queue_free()
		dossier_backdrop = null
	if is_instance_valid(_dossier_blur):
		_dossier_blur.render_target_update_mode = SubViewport.UPDATE_DISABLED
		remove_child(_dossier_blur)
		_dossier_blur.queue_free()
		_dossier_blur = null
	_sync_report_render()
	confirmation.set_dossier_anchor(null)
	if is_instance_valid(_dossier_map_marker):
		_dossier_map_marker.modulate.a = _dossier_marker_alpha
	_dossier_map_marker = null
	if is_instance_valid(_dossier_direction):
		_dossier_direction.modulate.a = _dossier_direction_alpha
	_dossier_direction = null
	if is_instance_valid(poi_miniature):
		poi_miniature.viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		poi_miniature.get_parent().remove_child(poi_miniature)
		poi_miniature.queue_free()
		poi_miniature = null
	if is_instance_valid(poi_intro):
		poi_intro.get_parent().remove_child(poi_intro)
		poi_intro.queue_free()
		poi_intro = null


# Query-only State input: the controller has already established field-repair eligibility.
func reset_view(kind: String, state: Resource, map_enabled: bool, icon: Callable, reward_mode := false) -> void:
	_dismiss_poi_receipt()
	poi_reward_mode = reward_mode
	_clear_poi_miniature()
	_reset_encounter_panel()
	if is_instance_valid(contact_summary):
		sidebar.remove_child(contact_summary)
		contact_summary.queue_free()
		contact_summary = null
	contact_intel = null
	var intel_button := sidebar.get_node_or_null("ContactIntel")
	if intel_button != null:
		sidebar.remove_child(intel_button)
		intel_button.queue_free()
	_end_derelict(kind == "system")
	var combat_entry = sidebar.get_node_or_null("CombatEntry")
	if combat_entry != null:
		sidebar.remove_child(combat_entry)
		combat_entry.queue_free()
	returning_from_focus = compact_focus and kind == "system"
	_set_compact_focus(false)
	if not (map_enabled and kind in ["system","poi","preview","chasedown","outcome"]): overview_hud.set_mode(EdgeHUD.Mode.HIDDEN)
	resource_bar.edge_compact = map_enabled and kind in ["system","poi","preview","chasedown","outcome"]
	view.alignment = BoxContainer.ALIGNMENT_END if kind == "poi" else BoxContainer.ALIGNMENT_BEGIN
	resource_bar.overlay.dismiss()
	system_details_overlay.dismiss()
	confirmation.dismiss()
	self.kind = kind
	mission_header = null
	view_revision += 1
	resource_bar.field_repairs_enabled = state.field_repairs_open
	selected_approach = -1
	approach_buttons = []
	grid = null
	for child in view.get_children():
		view.remove_child(child)
		child.queue_free()
	scroll.vertical_scroll_mode = (
		ScrollContainer.SCROLL_MODE_DISABLED
		if kind == "system" and map_enabled
		else ScrollContainer.SCROLL_MODE_AUTO
	)
	scroll.scroll_vertical = 0
	ui.show()
	header.visible = kind == "poi"
	return_button.visible = kind == "poi"
	return_button.text = "Leave PoI" if kind == "poi" else "Return"
	footer.hide()
	confirm_button.disabled = true
	heading_row.show()
	title.visible = true
	title.text = state.system_name
	overview_hud.set_tactical(state.is_defense())
	resource_bar.tactical_glyphs = state.is_defense() and resource_bar.edge_compact
	resource_bar.exploration(state)
	overview_hud.system_number = state.system_number
	overview_hud.hull_bar.update_hull(state.hull, state.hull_capacity())
	if overview_hud.active: overview_hud.refresh()
	if state.is_defense():
		set_defense_status(state)
	elif state.is_warzone():
		set_warzone_status(state)
	else:
		overview_hud.set_metagame(state.profile_name(), state.pressure, state.ftl_status())
	jump_button.text = "FTL JUMP" if state.is_defense() else (("FTL READY" if state.can_jump() else "FTL LOCKED") if state.is_warzone() else state.ftl_status().replace("FTL OBJECTIVE AVAILABLE", "FTL OBJECTIVE\nAVAILABLE"))
	if not state.arsenal.random_offers.is_empty():
		jump_button.tooltip_text = "Finish your Random Arsenal selection at the Trading Outpost."
	elif state.is_defense():
		jump_button.tooltip_text = SystemDetails.defense_objective(state)
	elif state.mandatory_boss_pending():
		jump_button.tooltip_text = "Defeat the mandatory Boss or escape by EMP Pulse before leaving this system."
	else:
		jump_button.tooltip_text = "Jump to the next system. FTL Access resets on arrival." if state.can_jump() else "Complete an FTL objective to acquire access."
	jump_button.modulate = Color("a3f3e5") if state.can_jump() and not state.is_defense() else Color.WHITE
	jump_button.disabled = not state.can_jump()
	jump_button.visible = kind == "system" and state.hull > 0 and (not state.is_defense() or state.can_jump())
	return_button.disabled = false
	return_button.tooltip_text = "Return to system overview"


func select_approach(slot: int, selected_title: String) -> void:
	selected_approach = slot
	footer.hide()
	for index in range(approach_buttons.size()):
		var button = approach_buttons[index]
		button.selected = index == slot or (slot == -2 and index == approach_buttons.size() - 1)
		button.refresh_style()
	confirm_button.disabled = false
	confirmation.present(selected_title)


func cancel_approach() -> void:
	confirmation.dismiss()
	selected_approach = -1
	confirm_button.disabled = true
	for button in approach_buttons:
		button.selected = false
		button.refresh_style()


func present_result(state: Resource, visual_settings: Resource, split_map: bool) -> void:
	if state.last_poi_success >= 0:
		mission_header = _label(
			"Action succeeded" if state.last_poi_success == 1 else "Action failed", 32
		)
		mission_header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		mission_header.add_theme_color_override(
			"font_color",
			(
				Color(visual_settings.poi_success_color, 1.0)
				if state.last_poi_success == 1
				else Color(visual_settings.poi_failure_color, 1.0)
			)
		)
		view.add_child(mission_header)
		Effects.reveal(mission_header, visual_settings)
	var result = PanelContainer.new()
	result.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var available_width: float = get_viewport().get_visible_rect().size.x - 48.0
	if compact_focus:
		available_width = (minf(size.x,1440)-32)*0.40
	elif split_map and model_space.visible:
		available_width *= 0.52
	result.custom_minimum_size.x = minf(900, available_width - 32)
	result.add_theme_stylebox_override("panel", Presentation.style(Presentation.COLORS.special))
	var picking_card: bool = state.pending_choice in ["card", "upgrade"]
	result.add_child(
		_label(
			(
				(
					"Acquire one card"
					if state.pending_choice == "card"
					else (
						"Upgrade different cards · %d remaining" % maxi(1, state.upgrades_remaining)
					)
				)
				if picking_card
				else Text.compact_text(state.last_outcome)
			),
			26 if picking_card else 22
		)
	)
	result.tooltip_text = state.last_outcome if picking_card else ""
	view.add_child(result)
	var reward_text: Label = result.get_child(0)
	reward_text.add_theme_color_override(
		"font_color",
		Color.WHITE.lerp(visual_settings.card_selection_color, visual_settings.reward_text_emphasis)
	)
	Effects.reveal(reward_text, visual_settings)


func allows_activation() -> bool:
	return is_inside_tree() and not focus_transition and scroll.allows_activation()


func hide_for_battle() -> void:
	_dismiss_poi_receipt()
	_clear_poi_miniature()
	_reset_encounter_panel()
	end_port_visit(false)
	_end_derelict()
	_set_compact_focus(false)
	overview_hud.set_mode(EdgeHUD.Mode.HIDDEN)
	resource_bar.set_heartbeat(false)
	resource_bar.overlay.dismiss()
	system_details_overlay.dismiss()
	ui.hide()
	kind = "battle"


# Presentation-only suspense. Cancellation wakes the controller without revealing a result.
signal suspense_finished
var suspense_motion: Tween
var suspense_revision: int = 0

func result_suspense(duration: float) -> bool:
	cancel_suspense()
	var revision: int = suspense_revision
	return_button.disabled = true
	for button in approach_buttons:
		button.disabled = true
	suspense_motion = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	suspense_motion.tween_interval(duration)
	suspense_motion.tween_callback(suspense_finished.emit)
	await suspense_finished
	if revision != suspense_revision or not is_inside_tree():
		return false
	return_button.disabled = false
	return true

func cancel_suspense() -> void:
	suspense_revision += 1
	if suspense_motion and suspense_motion.is_valid():
		suspense_motion.kill()
	suspense_finished.emit()

func cancel_pending() -> void:
	_cancel_focus_motion()
	overview_hud.cancel()
	view_revision += 1
	cancel_suspense()


func _exit_tree() -> void:
	cancel_pending()

# Focus borrows the existing Back control; all gameplay/choice ownership stays outside.
func _set_compact_focus(enabled: bool) -> void:
	if compact_focus == enabled: return
	_cancel_focus_motion()
	compact_focus = enabled
	contextual_focus = enabled and overview_hud.tactical and overview_hud.persistent_focus
	header.contextual = contextual_focus
	focus_link.hide()
	if not enabled: set_process(false)
	var backing: Holo.Frame = focus_backing.get_theme_stylebox("panel")
	backing.details = 0 if contextual_focus else 1
	backing.shadow_size = 0
	backing.border_color.a = 0.48 if contextual_focus else 0.85
	view.add_theme_constant_override("separation", 4 if contextual_focus else 10)
	sidebar.add_theme_constant_override("separation", 3 if contextual_focus else 4)
	sidebar.size_flags_vertical = Control.SIZE_SHRINK_BEGIN if enabled else Control.SIZE_FILL
	if not enabled: sidebar.custom_minimum_size.y = 0.0
	focus_backing.visible = enabled
	header.compact = enabled
	header._fit()
	heading_row.visible = not enabled
	if enabled:
		if kind == "poi":
			# Keep optional exits with the destination, above the scroll area.
			# The old floating Back could sit behind the strategic HUD.
			return_button.reparent(sidebar, false)
			sidebar.move_child(return_button, 0)
			return_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
			return_button.custom_minimum_size = Vector2(156, 48)
			return_button.size_flags_horizontal = Control.SIZE_SHRINK_END
			return_button.text = "Leave PoI"
			return_button.z_index = 110
			if overview_hud.tactical:
				_style_destination_close()
			if contextual_focus:
				return_button.reparent(header.get_node("Overlay"), false)
				return_button.set_anchors_and_offsets_preset(PRESET_TOP_RIGHT)
				return_button.offset_left = -50
				return_button.offset_top = 0
				return_button.offset_right = -2
				return_button.offset_bottom = 44
		else:
			return_button.reparent(self)
			return_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
			return_button.position = Vector2(16,74)
			return_button.size = Vector2(104,52)
			return_button.text = "Back"
			return_button.z_index = 80
		return_button.show()
		view.alignment = BoxContainer.ALIGNMENT_BEGIN
		view.add_theme_constant_override("separation",4)
		_fit_focus()
		_fade_focus(sidebar)
	else:
		focus_layout_size = Vector2(-1,-1)
		_focus_dock_bounds = Vector2(-1,-1)
		_restore_destination_close()
		return_button.reparent(header.get_node("Overlay"))
		return_button.custom_minimum_size = Vector2.ZERO
		return_button.size_flags_horizontal = Control.SIZE_FILL
		return_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		return_button.offset_left = -172
		return_button.offset_top = 12
		return_button.offset_right = -12
		return_button.offset_bottom = 68
		return_button.text = "Return"
		return_button.z_index = 0
		view.add_theme_constant_override("separation",10)
		for edge in ["left","right","top","bottom"]: ui.add_theme_constant_override("margin_"+edge,24)

func _style_destination_close() -> void:
	if not _return_styles.is_empty(): return
	_return_styles = {"font": return_button.get_theme_font("font"),
		"size": return_button.get_theme_font_size("font_size"), "boxes": {}, "colors": {}}
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		_return_styles.boxes[state] = return_button.get_theme_stylebox(state)
		var frame := Holo.instrument_frame(Color("ff646d"), 0.88, 8.0)
		frame.bg_color = Color("471b26") if state != "hover" else Color("753040")
		frame.border_color.a = 0.45 if state == "disabled" else 0.90
		frame.set_content_margin_all(4)
		return_button.add_theme_stylebox_override(state, frame)
	for color in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color", "font_disabled_color"]:
		_return_styles.colors[color] = return_button.get_theme_color(color)
		if color != "font_hover_pressed_color":
			return_button.add_theme_color_override(color, Color("ff9298") if color == "font_disabled_color" else Color("ffe4e5"))
	return_button.add_theme_font_override("font", ThemeDB.fallback_font)
	return_button.add_theme_font_size_override("font_size", 26)
	return_button.custom_minimum_size = Vector2(48,44)
	return_button.text = "×"
	return_button.tooltip_text = "Leave PoI"
	return_button.accessibility_name = "Leave destination"


func _restore_destination_close() -> void:
	if _return_styles.is_empty(): return
	for state in _return_styles.boxes: return_button.add_theme_stylebox_override(state, _return_styles.boxes[state])
	for color in _return_styles.colors: return_button.add_theme_color_override(color, _return_styles.colors[color])
	return_button.add_theme_font_override("font", _return_styles.font)
	return_button.add_theme_font_size_override("font_size", _return_styles.size)
	return_button.accessibility_name = ""
	_return_styles.clear()


func _fit_contextual_width() -> void:
	if not contextual_focus: return
	var preferred := 500.0 if kind == "preview" else (500.0 if _has_poi_tableau() else 400.0)
	sidebar.size_flags_stretch_ratio = clampf(preferred / maxf(1.0, size.x), 0.34 if _has_poi_tableau() else 0.28, 0.50 if _has_poi_tableau() else 0.46)
	model_space.size_flags_stretch_ratio = 1.0 - sidebar.size_flags_stretch_ratio


func _has_poi_tableau() -> bool:
	return kind == "poi" and (is_instance_valid(poi_miniature) or is_instance_valid(derelict_arrival) or is_instance_valid(port_visit))


func _fit_focus() -> void:
	_fit_contextual_width()
	var safe := preload("res://scripts/ui/battle_layout.gd").safe_insets(self)
	var dock_bounds := Vector2(-1,-1)
	if overview_hud._defense_overview_layout and overview_hud.persistent_focus:
		var objective: Rect2 = overview_hud.objective_panel.get_global_rect()
		var identity: Rect2 = overview_hud.panels[0].get_global_rect()
		var dock: Rect2 = overview_hud.panels[4].get_global_rect()
		dock_bounds = Vector2(maxf(objective.end.y, identity.end.y) - global_position.y + 12.0,
			global_position.y + size.y - dock.position.y + 12.0)
	if focus_layout_size == size and _focus_safe_insets == safe and _focus_dock_bounds.is_equal_approx(dock_bounds): return
	focus_layout_size = size
	_focus_safe_insets = safe
	_focus_dock_bounds = dock_bounds
	var edge: int = roundi(maxf(16,(size.x-1440)*0.5+16))
	if _has_poi_tableau(): edge = roundi(maxf(22, (size.x - minf(size.x * 0.90, 1440.0)) * 0.5))
	ui.add_theme_constant_override("margin_left",edge+roundi(safe.x))
	ui.add_theme_constant_override("margin_right",edge+roundi(safe.z))
	ui.add_theme_constant_override("margin_top",maxi(76+roundi(safe.y), ceili(dock_bounds.x)))
	ui.add_theme_constant_override("margin_bottom",maxi(16+roundi(safe.w), ceili(dock_bounds.y)))
	if return_button.get_parent() == self:
		return_button.position = Vector2(16+safe.x,74+safe.y)

func _fade_focus(target: Control) -> void:
	var duration := HoloMotion.duration(0.13 if contextual_focus else HoloMotion.ThemeSkin.DEFAULT.panel_seconds, true)
	if duration <= 0.0:
		_cancel_focus_motion()
		return
	focus_transition = true
	target.modulate.a = 0
	focus_motion = create_tween()
	focus_motion.tween_property(target,"modulate:a",1.0,duration)
	if target == sidebar:
		if kind == "poi": _reveal_dossier(HoloMotion.ScreenReveal.DEFAULT_ACCENT)
		focus_backing.modulate.a = 0
		focus_motion.parallel().tween_property(focus_backing,"modulate:a",1.0,duration)
	focus_motion.tween_callback(func(): focus_transition = false)

func _cancel_focus_motion() -> void:
	if focus_motion and focus_motion.is_valid(): focus_motion.kill()
	focus_transition = false
	if is_instance_valid(sidebar): sidebar.modulate.a = 1
	if is_instance_valid(focus_backing): focus_backing.modulate.a = 1
	if is_instance_valid(overview_hud): overview_hud.modulate.a = 1

func _input(event: InputEvent) -> void:
	if focus_transition and not event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()


# Keep the interface screen-readable, but attach its leader to the actual
# destination on every map frame. No camera-driven motion of the panel itself.
func _process(_delta: float) -> void:
	if is_instance_valid(poi_miniature) or is_instance_valid(port_visit) or is_instance_valid(derelict_arrival) or not contextual_focus or not is_instance_valid(map_layer) or not map_layer.objects.has(focus_anchor_index):
		focus_link.hide()
		return
	var model: Node3D = map_layer.objects[focus_anchor_index]
	var anchor := Spatial.project_world(map_layer.camera, model.global_position, Rect2(Vector2.ZERO, map_layer.size))
	if not anchor.is_finite() or not Rect2(Vector2.ZERO, size).has_point(anchor):
		focus_link.hide()
		return
	focus_link.trace(anchor + map_layer.position, Rect2(focus_backing.position, focus_backing.size),
		Holo.DEFAULT.friendly, 0.58 * sidebar.modulate.a, true, true, false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED and is_node_ready():
		overview_hud.queue_layout()
		_request_layout()


# Query-only encounter presentation. State is never retained or mutated here;
# actions use the existing guarded control factories and controller callbacks.
func present_system_grid(state: Resource, icon: Callable, travel: Callable) -> void:
	var cards = add_grid(3)
	for index in range(state.encounters.size()):
		var encounter: Dictionary = state.encounters[index]
		var category: String = Presentation.classification(encounter)
		var key: String = (
			"battle" if encounter.kind == "battle" else Presentation.poi_key(encounter.poi)
		)
		var descriptor: String = {
			"ordinary": "Ordinary PoI",
			"hazard": "Hazardous PoI",
			"battle": "Enemy",
			"special": "Anomalous PoI"
		}[category]
		if encounter.kind == "battle":
			var rank: int = state.enemy_profile(encounter).enemy_rank
			descriptor = (
				"Mandatory Boss"
				if encounter.get("mandatory_boss", false)
				else ["Enemy", "Elite enemy", "Boss enemy"][rank]
			)
			key = ["battle", "elite", "boss"][rank]
		var status: String = (
			"Completed"
			if encounter.completed
			else descriptor + (" · FTL Access" if state.encounters[index].get("objective_role", "") == "access" else "")
		)
		var modifier: int = state.preview_modifier(index) if encounter.kind == "battle" else 0
		if encounter.kind == "battle" and not encounter.completed and modifier != 0:
			status += (
				"\n"
				+ icon.call(Presentation.modifier_key(modifier))
				+ " "
				+ state.Modifiers.NAMES[modifier]
			)
		if encounter.get("chasedown", false):
			continue
		add_tile(
			cards,
			icon.call(key) + "\n" + encounter.title,
			status,
			Presentation.COLORS[category],
			travel.bind(index),
			encounter.completed,
			true
		)

	if not state.service.is_empty():
		add_action(
			"Trading Outpost · Repairs, supplies and cards",
			travel.bind(state.SERVICE_INDEX)
		)


static func map_entries(state: Resource, icon: Callable) -> Array:
	var entries: Array = []
	for index in range(state.encounters.size()):
		var encounter: Dictionary = state.encounters[index]
		if encounter.get("chasedown", false):
			continue
		var key: String = (
			"battle" if encounter.kind == "battle" else Presentation.poi_key(encounter.poi)
		)
		var detail: String = "FTL Access" if encounter.get("objective_role", "") == "access" else ("Objective prerequisite" if encounter.has("objective_role") else "Explore")
		if encounter.kind == "battle":
			key = ["battle", "elite", "boss"][state.enemy_profile(encounter).enemy_rank]
			if state.is_defense():
				detail = "Mothership · Stop launches" if state.defense.unit_for(index).get("mothership", false) else "Incoming · HOMEWORLD"
			elif encounter.get("mandatory_boss", false):
				detail = "Mandatory Boss · " + detail
		var post: Dictionary = state.planetary_post(index)
		if not post.is_empty(): detail = "Liberated" if post.liberated else "Occupied planet · Planetary Assault"
		var tooltip: String = detail
		var discovery: bool = state.is_warzone() and not state.warzone_discovery(index).is_empty()
		if state.is_warzone():
			var objective: Dictionary = state.warzone_objective(index)
			detail = "Capture objective" if not objective.is_empty() else ("Independent discovery" if encounter.kind == "poi" else "Hostile fleet")
			tooltip = detail
		var modifier: int = state.preview_modifier(index) if encounter.kind == "battle" else 0
		if encounter.kind == "battle" and modifier != 0:
			tooltip += "\n" + state.Modifiers.NAMES[modifier]
		entries.append(
			{
				"index": index,
				"mothership": state.is_defense() and state.defense.unit_for(index).get("mothership", false),
				"name": post.name if not post.is_empty() else encounter.title,
				"service_name": state.poi_display_name(index),
				"model_kind": key,
				"independent_discovery": discovery,
				"fleet": state.is_warzone() and encounter.kind == "battle",
				"profile": state.enemy_profile(encounter) if encounter.kind == "battle" else null,
				"world_position": state.Defense.wire(state.navigation_destination(index, Vector3.ZERO, Vector3.ZERO)) if state.is_warzone() else state.battle_location(index),
				"text":
				(
					("✓ " if encounter.completed else icon.call(key) + " ")
					+ (post.name if not post.is_empty() else encounter.title)
					+ "\n"
					+ ("Completed" if encounter.completed else detail)
				),
				"tooltip": tooltip,
				"color": (Color("44b7ff") if post.liberated else Color("ff4050")) if not post.is_empty() else (Color("d0d8df") if discovery else Presentation.COLORS[Presentation.classification(encounter)]),
				"completed": encounter.completed,
				"objective_marker": state.objective_marker(index)
			}
		)
	if not state.service.is_empty():
		var warzone: bool = state.is_warzone()
		entries.append(
			{
				"index": state.SERVICE_INDEX,
				"name": "Trading Outpost",
				"model_kind": "trading_outpost",
				"text": icon.call("trading_outpost") + " Trading Outpost\n" + ("Protected allied service" if warzone else "Repairs, supplies and cards"),
				"tooltip": "Protected allied service" if warzone else "Independent service station",
				"protected_service": warzone,
				"world_position": state.Defense.wire(state.warzone.outpost_position(state.layout_expansion)) if warzone else [],
				"color": Color("8fcab7"),
				"completed": false
			}
		)
	return entries


func style_combat_entry(button: Button) -> void:
	if overview_hud.tactical:
		Holo.tactical_action(button, true, Holo.DEFAULT.hostile)
		return
	for key in ["normal","hover","pressed"]:
		var style = Presentation.style(Color("ed7777"),key != "normal")
		style.bg_color = Color("893846") if key == "normal" else Color("ac4c5d")
		button.add_theme_stylebox_override(key,style)
	button.add_theme_color_override("font_color",Color("ffbaba"))


# Keep the action and context above the scrollable, optional intelligence.
func present_contact_assessment(enemy: Resource, reason: String, threat: String, enter: Callable) -> void:
	_cancel_focus_motion()
	contact_summary = VBoxContainer.new()
	contact_summary.name = "ContactAssessment"
	contact_summary.add_theme_constant_override("separation", 6)
	sidebar.add_child(contact_summary)
	sidebar.move_child(contact_summary, scroll.get_index())
	var context := _label(reason.to_upper() + "  ·  STRATEGIC TIME PAUSED", 17)
	context.name = "ContactContext"
	context.add_theme_font_override("font", TacticalType.face(TacticalType.Heading))
	context.add_theme_color_override("font_color", Holo.DEFAULT.hostile)
	contact_summary.add_child(context)
	var identity := _label(enemy.ship_name, 30)
	identity.add_theme_font_size_override("font_size", 30)
	identity.add_theme_font_override("font", TacticalType.face(TacticalType.Identity))
	contact_summary.add_child(identity)
	var details: String = enemy.subtitle
	if not threat.is_empty(): details += "\n" + threat
	details += "\nCombat required to clear contact."
	var status := _label(details, 18)
	status.add_theme_font_override("font", TacticalType.face(TacticalType.Body))
	contact_summary.add_child(status)
	var action := add_action("Enter Combat", enter, false, 52)
	action.name = "CombatEntry"
	action.reparent(sidebar, false)
	sidebar.move_child(action, scroll.get_index())
	style_combat_entry(action)
	_request_layout()


func attach_contact_intel() -> void:
	contact_intel = VBoxContainer.new()
	var sections := view.get_children()
	view.add_child(contact_intel)
	for section in sections: section.reparent(contact_intel, false)
	contact_intel.hide()
	var toggle := Button.new()
	toggle.name = "ContactIntel"
	toggle.text = "Enemy Intel"
	toggle.toggle_mode = true
	Holo.tactical_action(toggle)
	sidebar.add_child(toggle)
	sidebar.move_child(toggle, scroll.get_index())
	toggle.toggled.connect(func(open: bool):
		contact_intel.visible = open
		toggle.text = "Hide Enemy Intel" if open else "Enemy Intel"
		_request_layout())


func add_tactical_briefing(state: Resource, encounter: Dictionary, enemy: Resource, pursuit: bool, index: int = -1) -> void:
	var briefing = preload("res://scripts/ui/tactical_briefing.gd").new()
	briefing.tactical = state.is_defense()
	view.add_child(briefing)
	var development: Dictionary = encounter.get("enemy_development", {})
	var doctrine: Dictionary = state.Doctrines.DEFINITIONS.get(development.get("doctrine", ""), {})
	briefing.configure(enemy,state.difficulty_level(),state.preview_modifier(index) if index >= 0 else int(encounter.get("modifier", 0)),state.pending_description(),pursuit,encounter.get("mandatory_boss",false),state.Pressure.description(state.pressure),doctrine)
	if not state.developer_test.is_empty() and not development.is_empty() and state.BuildProfile.developer_tools():
		briefing.add_developer_deck(state.EnemyDevelopment.battle_cards(development))

	if state.is_defense() and state.system_number == 1 and state.battles_won == 0 and state.developer_test.is_empty():
		briefing.add_first_battle_help()

	if state.is_defense():
		var details := SystemDetails.contact_details(state, state.defense.unit_for(index))
		if not details.is_empty(): view.add_child(_label(details, 15))
		if index >= 0 and state.battle_environment(index).has("temporal_anomaly"):
			view.add_child(_label("Temporal Rift · Tier 2 draw chance ×2", 15))
	if state.is_defense() and state.defense.unit_for(index).get("mothership",false):
		if state.poi_effects.mothership == "penetration": view.add_child(_label("Research: player card attacks bypass mothership Shields",15))
		if state.poi_effects.mothership == "damage": view.add_child(_label("Research: player card attacks deal +50% damage",15))


func present_dossier_model(model_kind: String, seed_value: int, accent: Color, planet_surface: MeshInstance3D = null) -> void:
	poi_miniature = preload("res://scripts/presentation/star_system/poi_miniature.gd").new()
	model_space.add_child(poi_miniature)
	poi_miniature.present(model_kind, seed_value, null, planet_surface)
	_mount_dossier_backdrop()
	# Restore these exact marker alpha values on leaving the dossier.
	if is_instance_valid(map_layer) and is_instance_valid(map_layer.feedback) and is_instance_valid(map_layer.feedback.player_marker):
		_dossier_map_marker = map_layer.feedback.player_marker
		_dossier_marker_alpha = _dossier_map_marker.modulate.a
		_dossier_map_marker.modulate.a = 0.0
		if is_instance_valid(map_layer.feedback.direction_arrow):
			_dossier_direction = map_layer.feedback.direction_arrow
			_dossier_direction_alpha = _dossier_direction.modulate.a
			_dossier_direction.modulate.a = 0.0
	focus_layout_size = Vector2(-1, -1)
	style_poi_frame(accent)
	focus_link.hide()
	_request_layout()


# A missile uses the same parked chart, model and responsive dossier as a
# normal site. Contact eligibility and time/cost calculations remain in State.
func present_missile(state: Resource, index: int, inspecting: bool, resolve: Callable) -> void:
	var missile: Dictionary = state.defense.missiles.active[index]
	header.title.text = "Incoming Missile"
	header.image.hide()
	header.encounter_caption = ""
	header.title.add_theme_font_override("font", TacticalType.face(TacticalType.Identity))
	header.title.add_theme_color_override("font_color", Color("ff987d"))
	header._fit()
	present_dossier_model("incoming_missile", hash("%d:%d" % [state.system_number, index]), Color("ff987d"))
	var details := "Hull %d · Bound for the Homeworld" % missile.hull
	var speed: float = state.defense.missiles.speed(state.defense.tuning, state.defense.invasion)
	if speed > 0.0:
		details += "\nReaches Homeworld in %.1f strategic seconds" % (float(missile.remaining) / speed)
	view.add_child(_label(details, 17))
	return_button.hide()
	if inspecting: return
	var options := add_grid(1)
	var precision_locked: bool = int(state.production_upgrades.get("reactor", 0)) <= 0
	var emp_locked: bool = state.modifier_value("emp_pulse_charge") <= 0
	for spec in [
			["direct", "Direct Interception", "Destroy missile", "", Color("75dce9")],
			["precision", "Precision Targeting", "Destroy missile", "Requires a Reactor upgrade" if precision_locked else "", Color("d3b1fa")],
			["emp", "EMP Disruption", "Destroy missile · Spend 1 EMP Pulse charge", "Requires a saved EMP Pulse charge" if emp_locked else "", Color("87e5ad")]]:
		var lock: String = spec[3]
		var button = add_tile(options, spec[1], "", spec[4], resolve.bind(index, spec[0]), not lock.is_empty())
		button.set_dossier_readout("", spec[2], "", lock, "%s strategic seconds" % str(snappedf(state.interception_seconds(spec[0]), 0.001)))
		approach_buttons.append(button)


func present_poi(state: Resource, index: int, map_3d: bool, inspecting: bool,
		icon: Callable, select_approach: Callable) -> void:
	var poi: Resource = state.encounter_at(index).poi
	approach_note.text = ""
	confirm_button.text = "Confirm Action"
	header.configure(poi)
	if state.is_defense() and state.defense.invasion != null: header.title.text = state.poi_display_name(index)
	var wreck_visit := is_instance_valid(derelict_arrival)
	if state.is_defense() and map_3d and not wreck_visit:
		present_dossier_model(poi.resource_path.get_file().get_basename(), hash("%d:%d" % [state.system_number, index]),
			Presentation.COLORS[Presentation.classification(state.encounter_at(index))])
	if state.is_defense() and map_3d:
		if not inspecting:
			confirmation.set_dossier_anchor(sidebar)
		poi_intro = VBoxContainer.new()
		poi_intro.mouse_filter = Control.MOUSE_FILTER_IGNORE
		poi_intro.add_theme_constant_override("separation", 4)
		sidebar.add_child(poi_intro)
		sidebar.move_child(poi_intro, scroll.get_index())
	if state.is_defense(): header.title.add_theme_font_override("font", TacticalType.face(TacticalType.Identity))
	else: header.title.remove_theme_font_override("font")
	if wreck_visit: style_encounter_panel("DERELICT SIGNAL")
	if state.objective_locked(index):
		var prerequisite: int = state.encounters[index].objective_prerequisite
		add_tile(view, "Activate " + state.encounters[prerequisite].title + " first", "", Presentation.COLORS.special, Callable(), true)
		return
	var risk: String = state.pressure_risk_description(index)
	if not risk.is_empty(): _add_poi_note(risk, 16, wreck_visit)
	if map_3d: _add_poi_note(state.poi_description(index), 18, wreck_visit)
	if is_instance_valid(poi_intro) and not preload("res://scripts/ui/menu_preferences.gd").skip_cinematics():
		HoloMotion.reveal(poi_intro, 0.27)
	var options = add_grid(1 if map_3d else 2)
	var approaches: Array = state.poi_approaches(index)
	for slot in range(approaches.size()):
		var approach: Resource = approaches[slot]
		var key: String = Presentation.approach_key(poi, slot, approach)
		var requirement = state.approach_requirement(approach)
		var details := "" if wreck_visit else Text.approach_text(state, approach, map_3d, index)
		var accent: Color = Presentation.COLORS[Presentation.classification(state.encounter_at(index))]
		if wreck_visit: accent = Color("7cb6c9")
		var heading: String = approach.title if state.is_defense() and map_3d else icon.call(key) + "  " + approach.title
		var button = add_tile(
			options,
			heading,
			details,
			accent,
			select_approach.bind(slot),
			requirement.is_locked()
		)
		if state.is_defense():
			button.heading.add_theme_font_override("font", TacticalType.face(TacticalType.Command))
		if state.is_defense() and map_3d and (wreck_visit or not requirement.is_locked() or approach.has_meta("strategic_reward")):
			var parts := Text.approach_parts(state, approach, map_3d, index, true)
			var lock: String = Text.encounter_requirement(requirement, state.LABELS)
			var price := "%d Salvage" % approach.salvage_cost if approach.salvage_cost > 0 else ""
			var duration := ""
			for term in parts.terms.duplicate():
				if term.ends_with(" strategic seconds"):
					duration = term
					parts.terms.remove_at(parts.terms.find(term))
			var show_outcome := lock.is_empty() or (not wreck_visit and approach.has_meta("strategic_reward"))
			button.set_dossier_readout(price, "\n".join(parts.outcome) if show_outcome else "",
				" · ".join(parts.terms) if show_outcome else "", lock, duration if show_outcome else "")
		elif map_3d and requirement.is_locked() and not approach.has_meta("strategic_reward"):
			button.heading.text = approach.title
			button.collapse_requirement(Text.requirement_text(requirement, state.LABELS))
		else:
			button.set_rich_details(Text.highlight_outcome(details))
		approach_buttons.append(button)
	if state.can_survey(index):
		var survey = add_tile(
			options,
			icon.call("approach") + "  Navigation survey",
			"No loot · " + state.describe_modifiers(state.rules.survey_penalty),
			Presentation.COLORS.special,
			select_approach.bind(-2)
		)
		if state.is_defense() and map_3d: survey.set_dossier_readout("", survey.details.text, "", "", Text.activity_time(state))
		approach_buttons.append(survey)

	if inspecting:
		return_button.hide()
		for option in approach_buttons: option.disabled = true
		confirm_button.disabled = true


func _add_poi_note(value: String, font_size: int, cinematic: bool) -> void:
	var note := _label(value, font_size)
	if is_instance_valid(poi_intro):
		poi_intro.add_child(note)
		return
	if not cinematic:
		view.add_child(note)
		return
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for edge in ["left", "right"]: margin.add_theme_constant_override("margin_" + edge, 12)
	margin.add_theme_constant_override("margin_bottom", 4)
	view.add_child(margin)
	note.add_theme_font_override("font", TacticalType.face(TacticalType.Body))
	note.add_theme_color_override("font_color", Color("bfd2e3"))
	margin.add_child(note)


func present_rewards(state: Resource, visual_settings: Resource, map_3d: bool,
		attribute: Callable, continue_requested: Callable) -> void:
	if poi_reward_mode:
		_present_poi_receipt(state, attribute, continue_requested)
		return
	if compact_focus:
		return_button.disabled = not state.pending_choice.is_empty()
		return_button.tooltip_text = "Complete the reward selection first" if return_button.disabled else "Return to system overview"
	present_result(state, visual_settings, map_3d)
	match state.pending_choice:
		"resource", "production":
			var choices = add_grid(3)
			var keys: Array = (
				state.RESOURCES if state.pending_choice == "resource" else state.PRODUCTION
			)
			for key in keys:
				var detail: String = "+%d" % state.choice_amount
				if compact_focus:
					if state.pending_choice == "production":
						detail += " · Current: %d" % state.production(key)
					else:
						detail += " · Next-battle start: %d" % state.starting_value(state.ship(),key)
				add_tile(
					choices,
					state.LABELS[key],
					detail,
					Presentation.COLORS.special,
					attribute.bind(key)
				)
		_:
			if state.hull <= 0:
				view.add_child(
					_label("Your ship was destroyed. Expedition ended.", 22)
				)
			add_action("Continue", continue_requested)


func _present_poi_receipt(state: Resource, attribute: Callable, continue_requested: Callable) -> void:
	ui.hide()
	focus_backing.hide()
	return_button.hide()
	overview_hud.set_mode(EdgeHUD.Mode.HIDDEN)
	var frozen: Texture2D = null
	if is_instance_valid(map_layer) and is_instance_valid(map_layer.viewport):
		frozen = map_layer.viewport.get_texture()
	poi_reward_receipt = preload("res://scripts/ui/poi_reward_receipt.gd").new()
	add_child(poi_reward_receipt)
	var index: int = state.navigation_origin
	var context := "Point of Interest"
	if index >= 0 and index < state.encounters.size(): context = state.poi_display_name(index)
	poi_reward_receipt.present(state, context, frozen, attribute, continue_requested, settings_button.menu.present)


func _dismiss_poi_receipt() -> void:
	poi_reward_mode = false
	if is_instance_valid(poi_reward_receipt):
		poi_reward_receipt.hide()
		remove_child(poi_reward_receipt)
		poi_reward_receipt.queue_free()
	poi_reward_receipt = null


func set_defense_status(state: Resource) -> void:
	# Presentation of liberation is driven by the existing legality check.
	jump_button.text = "FTL JUMP"
	jump_button.disabled = not state.can_jump()
	jump_button.visible = kind == "system" and state.hull > 0 and state.can_jump()
	jump_button.tooltip_text = SystemDetails.defense_objective(state)
	overview_hud.set_defense_status(state)
	if system_details_overlay.shade.visible:
		var text := SystemDetails.tactical_text(state) if _showing_tactics else SystemDetails.text(state)
		if system_details_overlay.body.text != text:
			system_details_overlay.body.text = text


func set_warzone_status(state: Resource) -> void:
	overview_hud.set_warzone_status(state)
	jump_button.text = "FTL READY" if state.can_jump() else "FTL LOCKED"
	jump_button.tooltip_text = state.ftl_status()
	jump_button.disabled = not state.can_jump()
	jump_button.modulate = Color("a3f3e5") if state.can_jump() else Color.WHITE

func present_system_details(state: Resource) -> void:
	_details_state = state
	_showing_tactics = false
	_show_defense_details()


func _show_defense_details() -> void:
	var text := SystemDetails.tactical_text(_details_state) if _showing_tactics else SystemDetails.text(_details_state)
	system_details_overlay.show_text(text)
	_system_tactics.text = "Back to Status" if _showing_tactics else "Threats and Conditions"
	system_details_overlay.extra.show()
	system_details_overlay._fit()


func set_faction(profile: Resource) -> void:
	overview_hud.faction_label.text = profile.display_name if profile != null else ""
	overview_hud.faction_label.visible = profile != null
	if profile != null: overview_hud.faction_label.modulate = profile.accent
	overview_hud.queue_layout()
