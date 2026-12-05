extends CanvasLayer
## Expedition navigation owns one workspace. Content controllers can still present standalone.
signal closed
const Status = preload("res://scripts/ui/ship_status_view.gd")
const Metrics = preload("res://scripts/ui/responsive_metrics.gd")
const Holo = preload("res://scripts/ui/holographic/skin.gd")
const Motion = preload("res://scripts/ui/holographic/motion.gd")
const Sound = preload("res://scripts/audio/sfx.gd")
const TABS := ["Ship Status", "Engineering", "Tactical Archive"]
enum Tab { STATUS, ENGINEERING, ARCHIVE }
var shade := ColorRect.new()
var margin := MarginContainer.new()
var body := Control.new()
var status := Status.new()
var grid: CanvasLayer
var archive: CanvasLayer
var tabs: Array[Button] = []
var return_button := Button.new()
var identity: Label
var location: Label
var heading: Label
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
	shade.add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	margin.add_child(column)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 18)
	column.add_child(bar)
	heading = Status.label(bar, "COMMAND CENTER", 28)
	identity = Status.label(bar, "", 18, Holo.DEFAULT.edge)
	identity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	identity.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	location = Status.label(bar, "", 17, Status.INK)
	return_button.text = "Return"
	Holo.action(return_button)
	bar.add_child(return_button)
	return_button.pressed.connect(request_close)
	var rail := HBoxContainer.new()
	rail.add_theme_constant_override("separation", 6)
	column.add_child(rail)
	for index in TABS.size():
		var tab := Button.new()
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.toggle_mode = true
		tab.text = TABS[index]
		Holo.action(tab)
		for state_name in ["normal", "pressed", "hover", "hover_pressed"]:
			var skin := StyleBoxFlat.new()
			var selected: bool = state_name in ["pressed", "hover_pressed"]
			skin.bg_color = Color("17323f") if selected else (Color("112936") if state_name == "hover" else Color("0d1d29"))
			skin.border_color = Color("75e4ee") if selected else Color("2c4a59")
			skin.border_width_bottom = 4 if selected else 1
			skin.skew = Vector2(-0.15, 0)
			tab.add_theme_stylebox_override(state_name, skin)
		tab.pressed.connect(select_tab.bind(index))
		rail.add_child(tab)
		tabs.append(tab)
	var line := ColorRect.new()
	line.custom_minimum_size.y = 2
	line.color = Color("406074")
	column.add_child(line)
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
	_fit()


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
		margin.add_theme_constant_override("margin_" + side, roundi(inset) + (18 if side in ["top", "bottom"] else 26))
	for button in tabs + [return_button]:
		button.custom_minimum_size.y = metrics.action_height(42)
		button.add_theme_font_size_override("font_size", metrics.font_pixels(18))
	location.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	location.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	location.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	location.add_theme_font_size_override("font_size", metrics.font_pixels(17, 13))
	identity.visible = metrics.mode != Metrics.Mode.COMPACT
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL if not identity.visible else Control.SIZE_FILL
	status._fit()


func open(expedition: Resource, target: int, owner: Control) -> void:
	if shade.visible: return
	previous_focus = owner
	var new_expedition := state != expedition
	if new_expedition:
		archive_initialized = false
		active = Tab.STATUS
		status.selected = "hull"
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
	grid.counters.hide()
	archive.title.get_parent().hide()
	grid.state = state
	grid.canvas.state = state
	if new_expedition: grid._overview()
	else: grid._refresh()
	grid_dirty = false
	Motion.open_window(shade)
	var seconds := Motion.duration(0.30)
	if seconds > 0:
		Motion.start(shade, &"window").tween_property(shade, "modulate:a", 1.0, seconds)
	select_tab(active if target < 0 else target)
	Sound.play(&"ui_confirm", self)


func select_tab(index: int) -> void:
	if not shade.visible or Motion.window_closing(shade): return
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
				archive_initialized = true
			elif archive_dirty:
				archive._show_collection(archive.current_card.identity_key() if archive.current_card else "", archive.gallery.scroll_anchor())
			archive_dirty = false
	refresh_header()
	Motion.reveal(pages[index], 0.20)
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
	identity.text = state.ship().ship_name.to_upper()
	location.text = "%02d %s   ·   %d Salvage" % [state.system_number, state.system_name, state.salvage]
	tabs[Tab.ENGINEERING].text = "Engineering   ·   %d SP" % state.skills.unspent
	tabs[Tab.ARCHIVE].text = "Tactical Archive   ·   %d" % state.skills.upgrades
	tabs[Tab.ARCHIVE].tooltip_text = "%d card upgrades available" % state.skills.upgrades
	last_upgrades = state.skills.upgrades


func request_close() -> void:
	Motion.close_window(shade, dismiss)


func dismiss() -> void:
	if not shade.visible: return
	Motion.reset_window(shade)
	shade.hide()
	status.hide()
	for page in [grid, archive]:
		page.inspector.dismiss()
		page.shade.hide()
		page.shade.reparent(page, false)
		page.shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		page.embedded = false
		page.return_button.show()
	grid.counters.show()
	archive.title.get_parent().show()
	focus_memory.clear()
	closed.emit()
	if is_instance_valid(previous_focus) and previous_focus.is_visible_in_tree(): previous_focus.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if not shade.visible or grid.inspector.shade.visible or archive.inspector.shade.visible: return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		request_close()
	elif event is InputEventJoypadButton and event.pressed and event.button_index in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
		get_viewport().set_input_as_handled()
		select_tab(posmod(active + (1 if event.button_index == JOY_BUTTON_RIGHT_SHOULDER else -1), 3))
