extends Control

const Holo = preload("res://scripts/ui/holographic/skin.gd")
const HoloMotion = preload("res://scripts/ui/holographic/motion.gd")
const Motifs = preload("res://scripts/ui/card_motifs.gd")
## A clipped, non-modal drawer attached to a resource column.

signal closing

const Presentation = preload("res://scripts/ui/encounter_presentation.gd")
const WIDTH := 330.0
const HANDLE_WIDTH := 32.0
var expanded_compact := false
const CYAN := Color("79ddf5")

var handle: Button
var drawer: Control
var surface: Panel
var content: VBoxContainer
var scroll: ScrollContainer
var heading: Label
var open := false
var _left: bool
var _motion: Tween
var _resource_target: Button
var _mounted := false
var _drawer_max_height := 0.0
var _status_counts := Vector3i.ZERO
const ACTIVITY_ICON = preload("res://third_party/lucide/activity.svg")
const EFFECT_ICON = preload("res://third_party/lucide/chevrons-up.svg")
const EDGE_WIDTH := 48.0
const EDGE_HEIGHT := 132.0
var _edge_rows: Array[Control] = []
var _edge_counts: Array[Label] = []
var _edge_icons: Array[TextureRect] = []
var _edge_chevron: Label
var _drawer_center := 0.0
var _drawer_top := 0.0
var _drawer_bottom := 0.0
var _edge_extent := 48.0
var _legacy_handle_styles: Dictionary = {}
var _mounted_handle_styles: Dictionary = {}


func _init(left: bool) -> void:
	_left = left
	name = "PlayerTacticalPanel" if left else "EnemyTacticalPanel"
	mouse_filter = MOUSE_FILTER_IGNORE
	z_index = 20

	handle = Button.new()
	handle.name = "ResourceHandle"
	handle.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	handle.tooltip_text = "Player tactics · Tap resources" if left else "Enemy tactics · Tap resources"
	handle.accessibility_name = "Player tactical panel" if left else "Enemy tactical panel"
	handle.toggle_mode = true
	handle.add_theme_font_override("font", Presentation.UI_FONT)
	handle.add_theme_font_size_override("font_size", 21)
	for state in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		var tab := Holo.frame("compact", CYAN, state)
		tab.bg_color = Holo.DEFAULT.surface_depth.lerp(CYAN, 0.06 if state == "normal" else 0.14)
		tab.cut = 5.0
		tab.set_content_margin_all(3)
		tab.draw_center = state != "focus"
		_legacy_handle_styles[state] = tab
		var compact := Holo.instrument_frame(CYAN, 0.60, 5.0)
		compact.cut = 6.0
		compact.details = 0
		compact.draw_center = state != "focus"
		compact.border_color.a = 0.90 if state in ["hover", "pressed", "focus"] else 0.46
		compact.set_content_margin_all(3)
		_mounted_handle_styles[state] = compact
		handle.add_theme_stylebox_override(state, tab)
	handle.alignment = HORIZONTAL_ALIGNMENT_CENTER
	handle.add_theme_color_override("font_color", CYAN)
	add_child(handle)
	for index in 3:
		var line := Control.new()
		line.mouse_filter = MOUSE_FILTER_IGNORE
		handle.add_child(line)
		_edge_rows.append(line)
		var icon := TextureRect.new()
		icon.texture = ACTIVITY_ICON if index == 0 else EFFECT_ICON
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.flip_v = index == 2
		icon.mouse_filter = MOUSE_FILTER_IGNORE
		line.add_child(icon)
		_edge_icons.append(icon)
		var count := _label("", 13, Holo.DEFAULT.text)
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		line.add_child(count)
		_edge_counts.append(count)
	_edge_chevron = _label("", 20, CYAN)
	_edge_chevron.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_edge_chevron.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	handle.add_child(_edge_chevron)

	# Keep the whole resource rail as a secondary tap target for the drawer.
	_resource_target = Button.new()
	var transparent := StyleBoxEmpty.new()
	for style in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		_resource_target.add_theme_stylebox_override(style, transparent)
	_resource_target.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	_resource_target.focus_mode = Control.FOCUS_NONE
	_resource_target.tooltip_text = handle.tooltip_text
	add_child(_resource_target)
	_resource_target.pressed.connect(func():
		if not handle.disabled: handle.pressed.emit())

	drawer = Control.new()
	drawer.clip_contents = true
	drawer.mouse_filter = MOUSE_FILTER_STOP
	drawer.hide()
	add_child(drawer)
	surface = Panel.new()
	var frame := Holo.frame("panel", Holo.DEFAULT.friendly if left else Holo.DEFAULT.hostile)
	frame.bg_color = Color("101b2af5")
	frame.depth_color = Color("101722")
	frame.shadow_color = Color(frame.border_color, 0.20)
	frame.shadow_size = 5
	surface.add_theme_stylebox_override("panel", frame)
	drawer.add_child(surface)

	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color(0.09, 0.43, 0.65, 0.15), Color(0.09, 0.43, 0.65, 0)])
	var wash := GradientTexture2D.new()
	wash.gradient = gradient
	wash.fill_to = Vector2(0.6, 0.8)
	var tint := TextureRect.new()
	tint.texture = wash
	tint.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tint.mouse_filter = MOUSE_FILTER_IGNORE
	surface.add_child(tint)
	tint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tint.offset_left = 4
	tint.offset_top = 4
	tint.offset_right = -4
	tint.offset_bottom = -4

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 8)
	surface.add_child(layout)
	layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layout.offset_left = 14
	layout.offset_right = -12
	layout.offset_top = 10
	layout.offset_bottom = -10
	heading = _label("", 17, CYAN)
	layout.add_child(heading)
	var rule := ColorRect.new()
	rule.color = Color("286681")
	rule.custom_minimum_size.y = 1
	rule.mouse_filter = MOUSE_FILTER_IGNORE
	layout.add_child(rule)
	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	scroll.scroll_deadzone = 8
	layout.add_child(scroll)
	content = VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 7)
	scroll.add_child(content)
	content.minimum_size_changed.connect(_fit_content_height, CONNECT_DEFERRED)
	_update_handle()


func fit(first: Rect2, last: Rect2, hand_top: float, view_width: float, attachment: Rect2,
		activation := Rect2(), docked := false, mounted := false, reserved := Rect2(), edge_top := 0.0) -> void:
	if _mounted != mounted:
		for state in _legacy_handle_styles:
			handle.add_theme_stylebox_override(state, _mounted_handle_styles[state] if mounted else _legacy_handle_styles[state])
	_mounted = mounted
	var area := first.merge(last)
	var row := is_equal_approx(first.position.y, last.position.y)
	var width := minf(WIDTH, view_width * 0.43)
	var gap: float = Holo.DEFAULT.related_gap
	if not _left: attachment = area
	_resource_target.position = area.position
	_resource_target.size = area.size
	handle.size = Vector2(HANDLE_WIDTH, minf(Holo.DEFAULT.touch_height, attachment.size.y))
	var x := attachment.end.x + gap if _left else attachment.position.x - HANDLE_WIDTH - gap
	handle.position = Vector2(x, attachment.get_center().y - handle.size.y * 0.5)
	# Reserve the top EMP action footprint without moving the normal stacked
	# rail's handle. Short horizontal rails need more horizontal separation.
	if _left and activation.has_area() and handle.get_rect().intersects(activation.grow(gap)):
		handle.position.x = activation.end.x + gap
	var drawer_left := handle.get_rect().end.x + gap
	if _left and activation.has_area() and not row:
		drawer_left = maxf(drawer_left, activation.end.x + gap)
	width = minf(width, view_width - drawer_left - gap if _left else x - gap)
	var drawer_top := area.end.y + gap if row else area.position.y
	# Compact resource rails leave little room below them. The open drawer can
	# overlay the inward edge of the rail while keeping its controls above the hand.
	if row and expanded_compact:
		drawer_top = minf(drawer_top, maxf(48.0, hand_top - 136.0))
	drawer.position = Vector2(drawer_left if _left else x - width - gap, drawer_top)
	if docked:
		drawer.position = Vector2(area.position.x if _left else area.end.x - width, area.end.y + 8.0)
	handle.add_theme_font_size_override("font_size", 14 if mounted else 21)
	if mounted:
		# Center mirrored edge handles within the usable flight window, not
		# in the resource header or the card-dealing/defense corridor.
		var left_edge := area.position.x - 22.0 if _left else view_width - area.end.x - 22.0
		var edge := maxf(0.0, left_edge) + 4.0
		_drawer_top = maxf(area.end.y + 6.0, edge_top)
		_drawer_bottom = hand_top - 14.0
		var room := maxf(44.0, _drawer_bottom - _drawer_top)
		_edge_extent = minf(EDGE_HEIGHT, room)
		var height := _edge_extent
		_drawer_center = (_drawer_top + _drawer_bottom) * 0.5
		handle.size = Vector2(EDGE_WIDTH, height)
		handle.position = Vector2(edge if _left else view_width - edge - EDGE_WIDTH, _drawer_center - height * 0.5)
		width = minf(WIDTH, view_width * 0.43)
		var drawer_x := handle.get_rect().end.x + gap if _left else handle.position.x - gap - width
		# The anonymous trap is independent of the status drawer. In short
		# viewports reserve it horizontally instead of shrinking the drawer.
		if not _left and reserved.has_area() and Rect2(Vector2(drawer_x, _drawer_top), Vector2(width, room)).intersects(reserved):
			var drawer_right := reserved.position.x - gap
			width = minf(width, maxf(120.0, drawer_right - edge - EDGE_WIDTH - gap))
			drawer_x = drawer_right - width
		# Keep the mounted player drawer above the horizontal EMP readout.
		# Preserve the shared edge-handle center so the rails remain mirrored.
		if _left and activation.has_area() and Rect2(Vector2(drawer_x, _drawer_top), Vector2(width, room)).intersects(activation):
			_drawer_bottom = maxf(_drawer_top + 48.0, minf(_drawer_bottom, activation.position.y - gap))
		drawer.position = Vector2(drawer_x, _drawer_top)
		_layout_edge_icons()
	_drawer_max_height = maxf(48.0, (_drawer_bottom - _drawer_top) if mounted else hand_top - drawer.position.y - 12.0)
	drawer.size = Vector2(width, _drawer_max_height)
	surface.size = drawer.size
	if mounted: _fit_content_height()
	if _motion and _motion.is_running():
		_motion.kill()
		drawer.visible = open
	surface.position = Vector2.ZERO
	surface.modulate.a = 1
	_update_handle()


func set_open(value: bool, immediate: bool = false) -> void:
	if open == value and (not immediate or drawer.visible == value):
		return
	open = value
	if open: _fit_content_height()
	_update_handle()
	if _motion:
		_motion.kill()
	if not value:
		var focused := get_viewport().gui_get_focus_owner()
		if focused != null and drawer.is_ancestor_of(focused):
			focused.release_focus()
		closing.emit()
	if immediate or HoloMotion.duration(1.0) == 0.0:
		drawer.visible = value
		surface.position = Vector2.ZERO
		surface.modulate.a = 1
		return
	var retracted := Vector2(-drawer.size.x if _left else drawer.size.x, 0.0)
	if value and not drawer.visible:
		scroll.scroll_vertical = 0
		surface.position = retracted
		surface.modulate.a = 0.0
	drawer.show()
	_motion = create_tween().set_parallel().set_trans(Holo.DEFAULT.transition).set_ease(Holo.DEFAULT.easing)
	_motion.tween_property(surface, "position", Vector2.ZERO if value else retracted, 0.21)
	_motion.tween_property(surface, "modulate:a", 1.0 if value else 0.0, 0.17)
	if not value:
		_motion.chain().tween_callback(drawer.hide)


func add_effect_section(section: String) -> VBoxContainer:
	var group := VBoxContainer.new()
	group.add_theme_constant_override("separation", 6)
	content.add_child(group)
	group.add_child(_label(section, 13, CYAN))
	return group


func show_effects(group: VBoxContainer, effects: Array) -> void:
	if group.get_meta("effects", []) == effects:
		group.visible = not effects.is_empty()
		return
	group.set_meta("effects", effects)
	for index in range(group.get_child_count() - 1, 0, -1):
		var old := group.get_child(index)
		group.remove_child(old)
		old.queue_free()
	group.visible = not effects.is_empty()
	for effect in effects:
		var line := HBoxContainer.new()
		line.mouse_filter = MOUSE_FILTER_PASS
		line.add_theme_constant_override("separation", 8)
		line.tooltip_text = "%s\n%s\n%s" % [effect.title, effect.summary, effect.details if not effect.details.is_empty() else effect.status]
		if effect.has("tooltip"): line.tooltip_text += "\n" + effect.tooltip
		group.add_child(line)
		var badge := Panel.new()
		badge.mouse_filter = MOUSE_FILTER_IGNORE
		badge.custom_minimum_size = Vector2(26, 26)
		badge.size_flags_vertical = SIZE_SHRINK_BEGIN
		badge.add_theme_stylebox_override("panel", _frame(Color(effect.ink, 0.1), Color(effect.ink, 0.65)))
		line.add_child(badge)
		var icon := TextureRect.new()
		icon.mouse_filter = MOUSE_FILTER_IGNORE
		icon.texture = Motifs.texture_for_kind(effect.icon)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.modulate = effect.ink
		badge.add_child(icon)
		icon.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, 3)
		var wording := VBoxContainer.new()
		wording.mouse_filter = MOUSE_FILTER_IGNORE
		wording.size_flags_horizontal = SIZE_EXPAND_FILL
		wording.add_theme_constant_override("separation", 0)
		line.add_child(wording)
		wording.add_child(_label(effect.title, 17, Holo.DEFAULT.text))
		wording.add_child(_label(effect.summary, 16, Holo.DEFAULT.muted.lightened(0.2)))
		if not effect.details.is_empty():
			wording.add_child(_label(effect.details, 14, Holo.DEFAULT.muted))
		if not effect.status.is_empty():
			var status := _label(effect.status, 13, effect.ink.lightened(0.28))
			status.custom_minimum_size.x = minf(status.get_theme_font("font").get_string_size(effect.status,
				HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 2, 78)
			status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			line.add_child(status)


## x = other live conditions, y = buffs, z = debuffs.
func set_status_counts(counts: Vector3i) -> void:
	if _status_counts == counts: return
	_status_counts = counts
	_update_handle()


# Keep the full potential stack reserved for card flights and trap clearance,
# but visually collapse unused categories around the same fixed center.
func flight_bounds() -> Rect2:
	if not _mounted: return handle.get_rect()
	return Rect2(Vector2(handle.position.x, _drawer_center - _edge_extent * 0.5),
		Vector2(EDGE_WIDTH, _edge_extent))


func _layout_edge_icons() -> void:
	if not _mounted: return
	var rows := 2 + int(_status_counts.y > 0) + int(_status_counts.z > 0)
	handle.size.y = minf(_edge_extent, maxf(44.0, rows * 24.0))
	handle.position.y = _drawer_center - handle.size.y * 0.5
	var row_height := handle.size.y / float(rows)
	var icon_size := maxf(8.0, minf(20.0, row_height - 4.0))
	var slot := 0
	for index in 3:
		var line := _edge_rows[index]
		line.visible = index == 0 or _status_counts[index] > 0
		if not line.visible: continue
		line.position = Vector2(0.0, row_height * slot)
		line.size = Vector2(handle.size.x, row_height)
		var count: int = _status_counts[index]
		_edge_icons[index].position = Vector2((handle.size.x - icon_size) * 0.5 if count == 0 else 6.0, (row_height - icon_size) * 0.5)
		_edge_icons[index].size = Vector2.ONE * icon_size
		_edge_counts[index].position = Vector2(26.0, 0.0)
		_edge_counts[index].add_theme_font_size_override("font_size", mini(13, maxi(9, int(row_height - 2.0))))
		_edge_counts[index].size = Vector2(20.0, row_height)
		slot += 1
	_edge_chevron.position = Vector2(0.0, row_height * slot)
	_edge_chevron.add_theme_font_size_override("font_size", mini(20, maxi(10, int(row_height - 1.0))))
	_edge_chevron.size = Vector2(handle.size.x, row_height)


func _fit_content_height() -> void:
	if not _mounted or _drawer_max_height <= 0.0: return
	var target := clampf(content.get_combined_minimum_size().y + heading.get_combined_minimum_size().y + 40.0,
		minf(78.0, _drawer_max_height), _drawer_max_height)
	if not is_equal_approx(drawer.size.y, target):
		drawer.size.y = target
		surface.size.y = target
	drawer.position.y = clampf(_drawer_center - target * 0.5, _drawer_top, maxf(_drawer_top, _drawer_bottom - target))


func _update_handle() -> void:
	handle.set_pressed_no_signal(open)
	for line in _edge_rows: line.visible = _mounted
	_edge_chevron.visible = _mounted
	if _mounted:
		handle.text = ""
		var colors := [CYAN, Color("7de4ae"), Color("efbd71")]
		for index in 3:
			var count: int = _status_counts[index]
			_edge_icons[index].modulate = colors[index] if index == 0 or count > 0 else Color("50616f")
			_edge_counts[index].text = str(count) if count > 0 else ""
		_layout_edge_icons()
		_edge_chevron.text = "›" if _left != open else "‹"
		handle.tooltip_text = "System Status · %d buffs · %d debuffs · %d other conditions" % [
			_status_counts.y, _status_counts.z, _status_counts.x]
		handle.accessibility_description = handle.tooltip_text
	else:
		handle.text = "›" if _left != open else "‹"


static func _label(value: String, font_size: int, tint: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", Presentation.UI_FONT)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", tint)
	return label


static func _frame(background: Color, edge: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = background
	box.border_color = edge
	box.set_border_width_all(1)
	box.set_corner_radius_all(5)
	return box
