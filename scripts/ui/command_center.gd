extends CanvasLayer
## Expedition navigation owns one workspace. Content controllers can still present standalone.
signal closed
const Status = preload("res://scripts/ui/ship_status_view.gd")
const Typography = preload("res://scripts/ui/encounter_presentation.gd")
const Metrics = preload("res://scripts/ui/responsive_metrics.gd")
const Holo = preload("res://scripts/ui/holographic/skin.gd")
const Density = preload("res://scripts/ui/command_center_density.gd")
const Motion = preload("res://scripts/ui/holographic/motion.gd")
const Sound = preload("res://scripts/audio/sfx.gd")
const TABS := ["Ship Status", "Engineering", "Tactical Archive"]
const REVEAL_TIME_SCALE := 2.0
const TAB_SWEEP_SECONDS := 0.16
const TAB_SWEEP_STAGGER := 0.016
enum Tab { STATUS, ENGINEERING, ARCHIVE }
var shade := ColorRect.new()
var activation_parts: Array[Control] = []
var activation_tween: Tween
var backdrop := ShaderMaterial.new()
var margin := MarginContainer.new()
var body := Control.new()
var status := Status.new()
var grid: CanvasLayer
var archive: CanvasLayer
var tabs: Array[Button] = []
var return_button := Button.new()
var location: Label
var salvage: Label
var active := Tab.STATUS
var state: Resource
var previous_focus: Control
var archive_initialized := false
var focus_memory := {}
var grid_dirty := true
var archive_dirty := true
var last_upgrades := -1


func _ready() -> void:
	layer = 115
	shade.color = Color("08131e")
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var atmosphere := ColorRect.new()
	atmosphere.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop.shader = preload("res://shaders/command_center_backdrop.gdshader")
	atmosphere.material = backdrop
	shade.add_child(atmosphere)
	atmosphere.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", Density.GAP)
	margin.add_child(column)
	var rail := HFlowContainer.new()
	rail.add_theme_constant_override("h_separation", Density.GAP)
	rail.add_theme_constant_override("v_separation", Density.ROW)
	column.add_child(rail)
	return_button.text = "‹"
	return_button.tooltip_text = "Return to expedition"
	return_button.accessibility_name = return_button.tooltip_text
	_style_navigation(return_button)
	rail.add_child(return_button)
	return_button.pressed.connect(request_close)
	var navigation := HBoxContainer.new()
	navigation.add_theme_constant_override("separation", Density.GAP)
	rail.add_child(navigation)
	for index in TABS.size():
		var tab := Button.new()
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.toggle_mode = true
		tab.text = TABS[index]
		Holo.action(tab)
		tab.add_theme_font_override("font", Typography.DISPLAY_FONT)
		_style_navigation(tab)
		tab.pressed.connect(select_tab.bind(index))
		navigation.add_child(tab)
		tabs.append(tab)
	var context := HBoxContainer.new()
	context.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	context.alignment = BoxContainer.ALIGNMENT_END
	context.add_theme_constant_override("separation", Density.SECTION)
	rail.add_child(context)
	salvage = Status.label(context, "", 16, Holo.DEFAULT.reward)
	location = Status.label(context, "", 16, Status.INK)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.clip_contents = true
	column.add_child(body)
	body.add_child(status)
	status.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	status.engineering_requested.connect(select_tab.bind(Tab.ENGINEERING))
	shade.hide()
	status.hide()
	shade.resized.connect(_fit)
	get_window().size_changed.connect(_fit)
	get_viewport().gui_focus_changed.connect(_remember_focus)
	Motion.Preferences.events.ui_motion_changed.connect(_motion_changed)
	_fit()


func _style_navigation(button: Button) -> void:
	for state_name in ["normal", "pressed", "hover", "hover_pressed"]:
		var ink := StyleBoxFlat.new()
		var selected: bool = state_name in ["pressed", "hover_pressed"]
		ink.bg_color = Color("17323f70") if selected else (Color("17323f55") if state_name == "hover" else Color.TRANSPARENT)
		ink.border_color = Color("75e4ee") if selected else Color.TRANSPARENT
		ink.border_width_bottom = 2 if selected else 0
		ink.content_margin_left = 10
		ink.content_margin_right = 10
		ink.content_margin_top = 0
		ink.content_margin_bottom = 0
		button.add_theme_stylebox_override(state_name, ink)
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.border_color = Color("9cd8e0")
	focus.set_border_width_all(1)
	button.add_theme_stylebox_override("focus", focus)


func _capture_backdrop() -> void:
	backdrop.set_shader_parameter("has_snapshot", false)
	if DisplayServer.get_name() == "headless" or Motion.duration(0.1) == 0.0: return
	var image := get_viewport().get_texture().get_image()
	if image == null or image.is_empty(): return
	image.resize(96, maxi(24, roundi(96.0 * image.get_height() / image.get_width())), Image.INTERPOLATE_BILINEAR)
	backdrop.set_shader_parameter("snapshot", ImageTexture.create_from_image(image))
	backdrop.set_shader_parameter("has_snapshot", true)


func _fit() -> void:
	if shade.size.x <= 1: return
	var metrics = Metrics.from_control(shade)
	for side in ["top", "bottom", "left", "right"]:
		var inset: float
		match side:
			"top": inset = metrics.bounds.position.y
			"left": inset = metrics.bounds.position.x
			"bottom": inset = shade.size.y - metrics.bounds.end.y
			"right": inset = shade.size.x - metrics.bounds.end.x
		margin.add_theme_constant_override("margin_" + side,
			roundi(inset) + ((4 if side == "top" else Density.INSET_Y) if side in ["top", "bottom"] else Density.INSET_X))
	for button in tabs + [return_button]:
		button.custom_minimum_size.y = metrics.action_height(36)
		button.add_theme_font_size_override("font_size", Density.font(metrics, "navigation"))
	return_button.custom_minimum_size.x = Density.action(metrics)
	return_button.add_theme_font_size_override("font_size", Density.font(metrics, "value"))
	salvage.add_theme_font_size_override("font_size", Density.font(metrics, "label"))
	location.add_theme_font_size_override("font_size", Density.font(metrics, "metadata"))
	if state != null: _header_text(metrics.mode == Metrics.Mode.COMPACT)
	status._fit()


func open(expedition: Resource, target: int, owner: Control) -> void:
	if shade.visible: return
	_capture_backdrop()
	previous_focus = owner
	var new_expedition := state != expedition
	if new_expedition:
		archive_initialized = false
		active = Tab.STATUS
		status.selected = "overview"
	state = expedition
	archive_dirty = true
	last_upgrades = state.skills.upgrades
	grid.embedded = true
	archive.embedded = true
	for page in [grid, archive]:
		page.shade.reparent(body, false)
		page.shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		page.return_button.hide()
		page.inspector.layer = layer + 10
	grid.shade.color.a = 0.0 if grid.embedded else 1.0
	grid._fit()
	archive._fit_surface()
	grid.state = state
	grid.canvas.state = state
	if new_expedition: grid._overview()
	else: grid._refresh()
	grid_dirty = false
	Motion.open_window(shade, true, REVEAL_TIME_SCALE)
	select_tab(active if target < 0 else target, false)
	_activate_components()
	Sound.interface_cue(&"panel_open", self, &"ui_confirm")


func select_tab(index: int, animate := true) -> void:
	if not shade.visible or Motion.window_closing(shade): return
	var changed := index != active
	_reset_activation()
	if index != Tab.ARCHIVE: archive.close_workspace()
	var pages := [status, grid.shade, archive.shade]
	for i in pages.size():
		pages[i].visible = i == index
		tabs[i].set_pressed_no_signal(i == index)
	active = index
	match index:
		Tab.STATUS: status.present(state)
		Tab.ENGINEERING:
			if grid_dirty: grid._refresh()
			grid_dirty = false
			grid.canvas.queue_redraw()
		Tab.ARCHIVE:
			if not archive_initialized or archive.expedition != state or not archive.gallery.archive_layout:
				archive.show_expedition(state)
				# The embedded archive uses the Command Center's reveal, not a
				# second fullscreen scan during the first tab switch.
				Motion.reset_window(archive.shade)
				archive_initialized = true
			elif archive_dirty:
				archive._show_collection(archive.current_card.identity_key() if archive.current_card else "", archive.gallery.scroll_anchor())
			archive_dirty = false
	refresh_header()
	if animate:
		_activate_tab()
		if changed: Sound.interface_cue(&"tab_change", self)
	var restored: Control = focus_memory[index].get_ref() if focus_memory.has(index) else null
	if is_instance_valid(restored) and restored.is_visible_in_tree() and not (restored is BaseButton and restored.disabled): restored.grab_focus()
	elif index == Tab.ENGINEERING: grid.canvas.grab_focus()
	else: tabs[index].grab_focus()


func _remember_focus(control: Control) -> void:
	if not shade.visible or control == null: return
	var page: Control = [status, grid.shade, archive.shade][active]
	if page.is_ancestor_of(control): focus_memory[active] = weakref(control)


func committed() -> void:
	if not shade.visible: return
	grid_dirty = active != Tab.ENGINEERING
	archive_dirty = active != Tab.ARCHIVE
	if active == Tab.STATUS: status.present(state)
	if last_upgrades < state.skills.upgrades: Motion.reveal(tabs[Tab.ARCHIVE], 0.25)
	refresh_header()


func refresh_header() -> void:
	_header_text(Metrics.from_control(shade).mode == Metrics.Mode.COMPACT)
	last_upgrades = state.skills.upgrades


func _header_text(compact: bool) -> void:
	tabs[Tab.STATUS].text = "Status" if compact else TABS[Tab.STATUS]
	tabs[Tab.ENGINEERING].text = TABS[Tab.ENGINEERING]
	tabs[Tab.ARCHIVE].text = "Archive" if compact else TABS[Tab.ARCHIVE]
	if state.skills.unspent > 0: tabs[Tab.ENGINEERING].text += " · %d SP" % state.skills.unspent
	if state.skills.upgrades > 0: tabs[Tab.ARCHIVE].text += " · %d %s" % [state.skills.upgrades,
		"upgrade" if state.skills.upgrades == 1 else "upgrades"]
	tabs[Tab.ENGINEERING].tooltip_text = "%d Skill Points available" % state.skills.unspent
	tabs[Tab.ARCHIVE].tooltip_text = "%d card upgrades available" % state.skills.upgrades
	for index in TABS.size():
		tabs[index].accessibility_name = TABS[index] + (" · " + tabs[index].tooltip_text if index != Tab.STATUS else "")
	salvage.text = "%d Salvage" % state.salvage
	location.text = "System %d" % state.system_number
	location.tooltip_text = state.system_name


func _reset_activation() -> void:
	if activation_tween != null and activation_tween.is_valid(): activation_tween.kill()
	activation_tween = null
	for part in activation_parts:
		if is_instance_valid(part): part.modulate.a = 1.0
	activation_parts.clear()


func _motion_changed(profile: int) -> void:
	if profile == 0: _reset_activation()


func _visible_content_parts() -> Array[Control]:
	# Group whole instruments instead of tweening every card/label separately.
	# Every visible area participates without a new viewport or persistent work.
	var candidates: Array
	match active:
		Tab.STATUS:
			candidates = [status.ship_name, status.classification, status.at_a_glance,
				status.bay, status.internal_tabs, status.reserve_table, status.scroll, status.link]
		Tab.ENGINEERING:
			candidates = [grid.canvas, grid.sidebar]
		_:
			candidates = [archive.toolbar, archive.gallery, archive.composition,
				archive.results_label.get_parent(), archive.dossier]
	var result: Array[Control] = []
	for candidate in candidates:
		if is_instance_valid(candidate) and candidate is Control and candidate.is_visible_in_tree():
			result.append(candidate)
	return result


func _activate_components() -> void:
	_reset_activation()
	if not Motion.ScreenReveal.enabled(): return
	activation_parts.assign([return_button, tabs[0], tabs[1], tabs[2], salvage, location])
	activation_parts.append_array(_visible_content_parts())
	activation_tween = create_tween().set_parallel(true).set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	for i in activation_parts.size():
		var part := activation_parts[i]
		part.modulate.a = 0.0
		var delay := (0.09 + float(i) * 0.025) * REVEAL_TIME_SCALE
		activation_tween.tween_property(part, "modulate:a", 1.0, 0.22 * REVEAL_TIME_SCALE).set_delay(delay).set_trans(Tween.TRANS_SINE)


func _activate_tab() -> void:
	_reset_activation()
	if Motion.duration(TAB_SWEEP_SECONDS) <= 0.0: return
	activation_parts.assign(_visible_content_parts())
	if activation_parts.is_empty(): return
	activation_tween = create_tween().set_parallel(true).set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	for i in activation_parts.size():
		var part := activation_parts[i]
		part.modulate.a = 0.58
		# A brief registration flicker: one soft dip, then a stable, readable
		# fade. Keep all geometry and focus intact through rapid tab changes.
		var delay := float(i) * TAB_SWEEP_STAGGER
		activation_tween.tween_method(_tab_alpha.bind(part), 0.0, 1.0,
			TAB_SWEEP_SECONDS).set_delay(delay)


func _tab_alpha(progress: float, part: Control) -> void:
	if not is_instance_valid(part): return
	if progress < 0.28:
		part.modulate.a = lerpf(0.58, 0.95, progress / 0.28)
	elif progress < 0.5:
		part.modulate.a = lerpf(0.95, 0.76, (progress - 0.28) / 0.22)
	else:
		part.modulate.a = lerpf(0.76, 1.0, (progress - 0.5) / 0.5)


func request_close() -> void:
	if not shade.visible or Motion.window_closing(shade): return
	Sound.interface_cue(&"panel_close", self)
	_reset_activation()
	Motion.close_window(shade, dismiss, true, REVEAL_TIME_SCALE)

func dismiss() -> void:
	if not shade.visible: return
	_reset_activation()
	Motion.reset_window(shade)
	shade.hide()
	status.hide()
	backdrop.set_shader_parameter("snapshot", null)
	for page in [grid, archive]:
		page.inspector.dismiss()
		page.shade.hide()
		page.shade.reparent(page, false)
		page.shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		page.embedded = false
		page.return_button.show()
	grid.shade.color.a = 0.0 if grid.embedded else 1.0
	grid._fit()
	archive._fit_surface()
	focus_memory.clear()
	closed.emit()
	if is_instance_valid(previous_focus) and previous_focus.is_visible_in_tree(): previous_focus.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if not shade.visible or grid.inspector.shade.visible or archive.inspector.shade.visible or archive.workspace.active: return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		request_close()
	elif event is InputEventJoypadButton and event.pressed and event.button_index in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
		get_viewport().set_input_as_handled()
		select_tab(posmod(active + (1 if event.button_index == JOY_BUTTON_RIGHT_SHOULDER else -1), 3))
