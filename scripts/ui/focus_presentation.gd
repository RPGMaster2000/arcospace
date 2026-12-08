extends CanvasLayer
## Presentation owns the floating visuals and input boundary. Callers own actions.
signal dismissed

const Holo = preload("res://scripts/ui/holographic/skin.gd")
const Motion = preload("res://scripts/ui/holographic/motion.gd")
const Metrics = preload("res://scripts/ui/responsive_metrics.gd")
const FontStyle = preload("res://scripts/ui/encounter_presentation.gd")
enum Policy { INFORMATIONAL, TACTICAL, RESTRICTED }

var active := false
var policy := Policy.INFORMATIONAL
var targets: Array = []
var allowed: Array = []
var native_directional: Array = []
var cancel_action: Callable
var covered: Callable
var _registry: Dictionary = {}
var _prior_focus: WeakRef
var _root: Control
var _dimmer: ShaderMaterial
var _panel: PanelContainer
var _heading: Label
var _content: VBoxContainer
var _actions: HFlowContainer
var _foreground: Control
var _foreground_size := Vector2.ZERO
var _bounds: Array[Rect2] = []
var _output := Vector2.ZERO
var _logical := Vector2.ZERO
var _blocked: Dictionary = {}
var _closing := false
var _scroll: ScrollContainer
var _outlines: Array[Panel] = []
var _panel_extent := Vector2.ZERO
var _exit_duration := Holo.FOCUS_EXIT
var _descriptor_height := 340.0
var _custom_surface: Control
var _visual_origin := Rect2()
var _centered := false
var _top_aligned := false


func _ready() -> void:
	layer = 64
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dimmer = ShaderMaterial.new()
	_dimmer.shader = preload("res://shaders/tactical_focus_dim.gdshader")
	shade.material = _dimmer
	_root.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", Holo.frame("dialog"))
	_root.add_child(_panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", Holo.FOCUS_SPACING)
	_panel.add_child(column)
	_heading = _label()
	_heading.add_theme_color_override("font_color", Holo.DEFAULT.edge)
	column.add_child(_heading)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_scroll)
	_content = VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 6)
	_scroll.add_child(_content)
	_actions = HFlowContainer.new()
	_actions.add_theme_constant_override("h_separation", 8)
	_actions.add_theme_constant_override("v_separation", 6)
	column.add_child(_actions)
	_root.hide()
	set_process(false)


func register_target(id: StringName, control: Control) -> void:
	_registry[id] = weakref(control)


func resolve(id: StringName) -> Control:
	if not _registry.has(id): return null
	var control: Control = _registry[id].get_ref()
	if control == null or control.is_queued_for_deletion() or not control.is_visible_in_tree(): return null
	return control


func bounds_for(id: StringName) -> Rect2:
	var control := resolve(id)
	if control == null: return Rect2()
	return control.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, control.size)


## Options include targets, allowed, policy, opacity, title, rows, actions and duration.
## An optional noninteractive visual begins at the first anchor and floats into layout.
func set_custom_surface(surface: Control) -> void:
	if is_instance_valid(_custom_surface): _custom_surface.hide()
	_custom_surface = surface
	_heading.get_parent().visible = surface == null
	if surface == null: return
	if surface.get_parent() != _panel: surface.reparent(_panel)
	surface.show()


func present(options: Dictionary, visual: Control = null, native_size := Vector2.ZERO) -> bool:
	var requested: Array = options.get("targets", [])
	for id in requested:
		if resolve(id) == null:
			if visual != null: visual.free()
			return false
	Motion.stop(_root, &"focus")
	_closing = false
	if not active:
		var owner := get_viewport().gui_get_focus_owner()
		_prior_focus = weakref(owner) if owner != null else null
		_dimmer.set_shader_parameter("opacity", 0.0)
	targets = requested.duplicate()
	allowed = options.get("allowed", []).duplicate()
	native_directional = options.get("native_directional", []).duplicate()
	policy = options.get("policy", Policy.INFORMATIONAL)
	cancel_action = options.get("cancel", Callable())
	_exit_duration = maxf(0.0, options.get("exit_duration", Holo.FOCUS_EXIT))
	_descriptor_height = maxf(140.0, options.get("descriptor_height", 340.0))
	_centered = options.get("centered", false)
	_top_aligned = options.get("top_aligned", false)
	active = true
	_root.show()
	set_process(true)
	_remove_visual()
	_foreground = visual
	_foreground_size = native_size
	if _foreground != null:
		_root.add_child(_foreground)
		_visual_origin = options.get("origin", Rect2())
		var source := bounds_for(targets[0]) if not targets.is_empty() else _visual_origin
		if not source.has_area():
			source = Rect2(_root.size * 0.5 - native_size * 0.25, native_size * 0.5)
		_foreground.position = source.position
		_foreground.scale = Vector2.ONE * (source.size.x / native_size.x if native_size.x > 0 else 1.0)
	_clear_outlines()
	if options.get("outline", false):
		for i in targets.size():
			var outline := Panel.new()
			outline.mouse_filter = Control.MOUSE_FILTER_IGNORE
			outline.add_theme_stylebox_override("panel", Holo.frame("focus"))
			_root.add_child(outline)
			_outlines.append(outline)
	_heading.text = options.get("title", "")
	for container in [_actions, _content]:
		for child in container.get_children():
			container.remove_child(child)
			child.queue_free()
	for row in options.get("rows", []):
		var label := _label()
		label.text = row.get("text", "")
		label.add_theme_color_override("font_color", row.get("color", Holo.DEFAULT.text))
		_content.add_child(label)
	for action in options.get("actions", []):
		var button := Button.new()
		button.text = action.text
		button.disabled = action.get("disabled", false)
		button.tooltip_text = action.get("reason", "")
		button.pressed.connect(action.run)
		Holo.contextual_action(button, action.get("role", Holo.ActionRole.SECONDARY))
		_actions.add_child(button)
	_scroll.set_deferred("scroll_vertical", 0)
	var seconds := Motion.duration(options.get("duration", Holo.FOCUS_ENTER))
	_layout(seconds)
	var opacity: float = clampf(options.get("opacity", Holo.FOCUS_DIM), 0.0, 1.0)
	if seconds > 0.0:
		Motion.start(_root, &"focus").tween_method(_set_opacity, float(_dimmer.get_shader_parameter("opacity")), opacity, seconds)
		Motion.reveal(_panel, seconds)
	else:
		_set_opacity(opacity)
		_panel.modulate.a = 1.0
	return true


func _label() -> Label:
	var label := Label.new()
	label.add_theme_font_override("font", FontStyle.UI_FONT)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


func _set_opacity(value: float) -> void:
	_dimmer.set_shader_parameter("opacity", value)


func _layout(seconds := 0.0) -> void:
	var metrics = Metrics.from_control(_root)
	_output = metrics.output
	_logical = _root.size
	var safe: Rect2 = metrics.bounds
	var gap := float(Holo.FOCUS_SPACING)
	var compact: bool = metrics.mode == Metrics.Mode.COMPACT
	var panel_area := safe.grow(-gap * 2.0)
	var font: int = metrics.font_pixels(20)
	_heading.add_theme_font_size_override("font_size", metrics.font_pixels(25, 16.0))
	for label in _content.get_children(): label.add_theme_font_size_override("font_size", font)
	for button in _actions.get_children():
		button.add_theme_font_size_override("font_size", font)
		button.custom_minimum_size = Vector2(0, metrics.action_height())
	if _foreground != null:
		var hand_top := panel_area.end.y
		for id in allowed:
			var bounds := bounds_for(id)
			if bounds.has_area(): hand_top = minf(hand_top, bounds.position.y)
		var height: float = clampf(hand_top - panel_area.position.y - gap * 0.5, 120.0, panel_area.size.y)
		var factor: float = minf(height / maxf(1.0, _foreground_size.y),
			panel_area.size.x * 0.36 / maxf(1.0, _foreground_size.x))
		factor = minf(factor, 1.85)
		var width := _foreground_size.x * factor
		if _foreground.has_method("fit_focus_description"):
			_foreground.fit_focus_description(ceili(14.5 / maxf(0.01, factor * metrics.scale)))
		var left := panel_area.position.x + (minf(72.0, panel_area.size.x * 0.05) if not compact else 0.0)
		var at := Vector2(left, panel_area.position.y)
		Motion.stop(_foreground, &"position")
		if seconds > 0.0:
			var float_in := Motion.start(_foreground, &"position").set_parallel()
			float_in.tween_property(_foreground, "position", at, seconds)
			float_in.tween_property(_foreground, "scale", Vector2.ONE * factor, seconds)
		else:
			_foreground.position = at
			_foreground.scale = Vector2.ONE * factor
		var descriptor_left := at.x + width + gap * 2.0
		panel_area = Rect2(Vector2(descriptor_left, at.y), Vector2(
			minf(panel_area.end.x - descriptor_left, 740.0), height))
	else:
		var anchor := bounds_for(targets[0]) if not targets.is_empty() else Rect2(safe.get_center(), Vector2.ZERO)
		var width := minf(600.0, panel_area.size.x)
		var height := minf(panel_area.size.y * 0.62, _descriptor_height)
		var x := anchor.end.x + gap
		if x + width > panel_area.end.x: x = anchor.position.x - width - gap
		var y := anchor.position.y
		if x < panel_area.position.x and anchor.has_area():
			y = anchor.end.y + gap if anchor.end.y + gap + height <= panel_area.end.y else anchor.position.y - height - gap
		if _centered:
			x = panel_area.get_center().x - width * 0.5
			y = panel_area.position.y if _top_aligned else panel_area.get_center().y - height * 0.5
		panel_area = Rect2(Vector2(
			clampf(x, panel_area.position.x, panel_area.end.x - width),
			clampf(y, panel_area.position.y, panel_area.end.y - height)), Vector2(width, height))
	_panel.position = panel_area.position
	_panel_extent = panel_area.size
	_panel.size = _panel_extent
	_update_holes()


func _update_holes() -> void:
	_bounds.clear()
	for id in targets:
		_bounds.append(bounds_for(id))
	for i in _outlines.size():
		var rect := _bounds[i].grow(5.0)
		_outlines[i].position = rect.position
		_outlines[i].size = rect.size
	var holes := PackedVector4Array()
	holes.resize(24)
	var extent := _root.size.max(Vector2.ONE)
	var count := 0
	var visible_anchors := allowed.duplicate()
	if _foreground == null: visible_anchors.append_array(targets)
	for id in visible_anchors:
		var bounds := bounds_for(id)
		if not bounds.has_area() or count == holes.size(): continue
		var low := (bounds.position - Vector2.ONE * 3.0) / extent
		var high := (bounds.end + Vector2.ONE * 3.0) / extent
		holes[count] = Vector4(low.x, low.y, high.x, high.y)
		count += 1
	_dimmer.set_shader_parameter("holes", holes)
	_dimmer.set_shader_parameter("hole_count", count)


func _process(_delta: float) -> void:
	if get_tree().paused:
		dismiss(false, false)
		return
	if _closing: return
	# Flow containers can briefly report the previous wrapped minimum after a
	# switch or resize. Restore the requested height when that layout settles.
	if _panel.size != _panel_extent and _panel_extent.y >= _panel.get_combined_minimum_size().y:
		_panel.size = _panel_extent
	for i in targets.size():
		var bounds := bounds_for(targets[i])
		if not bounds.has_area():
			dismiss(false)
			return
		if bounds != _bounds[i]:
			if _foreground == null: _layout()
			else: _update_holes()
			break
	if _logical != _root.size or _output != Vector2(get_window().size): _layout()


func _remove_visual() -> void:
	if not is_instance_valid(_foreground): return
	_root.remove_child(_foreground)
	_foreground.queue_free()
	_foreground = null


func _clear_outlines() -> void:
	for outline in _outlines:
		_root.remove_child(outline)
		outline.queue_free()
	_outlines.clear()


func dismiss(animate := true, restore_focus := true) -> void:
	if not active: return
	var seconds := Motion.duration(_exit_duration) if animate else 0.0
	if seconds > 0.0 and not _closing:
		_closing = true
		var tween := Motion.start(_root, &"focus").set_parallel()
		tween.tween_method(_set_opacity, float(_dimmer.get_shader_parameter("opacity")), 0.0, seconds)
		tween.tween_property(_panel, "modulate:a", 0.0, seconds)
		if is_instance_valid(_foreground):
			var source := bounds_for(targets[0]) if not targets.is_empty() else _visual_origin
			if source.has_area():
				Motion.stop(_foreground, &"position")
				tween.tween_property(_foreground, "position", source.position, seconds)
				tween.tween_property(_foreground, "scale", Vector2.ONE * source.size.x / _foreground_size.x, seconds)
		tween.finished.connect(_finish.bind(restore_focus))
	elif seconds <= 0.0:
		Motion.stop(_root, &"focus")
		_finish(restore_focus)


func _finish(restore_focus: bool) -> void:
	active = false
	_closing = false
	_root.hide()
	set_process(false)
	_remove_visual()
	_clear_outlines()
	if restore_focus and _prior_focus != null:
		var control: Control = _prior_focus.get_ref()
		if is_instance_valid(control) and control.is_visible_in_tree(): control.grab_focus()
	_prior_focus = null
	dismissed.emit()


func owns_pointer(point: Vector2) -> bool:
	return active and _panel.get_global_rect().has_point(point)


func _input(event: InputEvent) -> void:
	if covered.is_valid() and covered.call(): return
	if event is InputEventMouseButton or event is InputEventScreenTouch:
		var pointer: int = event.index if event is InputEventScreenTouch else -event.button_index
		if _blocked.has(pointer):
			get_viewport().set_input_as_handled()
			if not event.pressed:
				_blocked.erase(pointer)
				if active and policy == Policy.TACTICAL: dismiss()
			return
		if not active or not event.pressed: return
		if not _closing and (_panel.get_global_rect().has_point(event.position) or policy == Policy.INFORMATIONAL):
			return
		if not _closing:
			for id in allowed:
				if bounds_for(id).has_point(event.position): return
		if event is InputEventScreenTouch or event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			_blocked[pointer] = true
		get_viewport().set_input_as_handled()
		return
	if not active: return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if cancel_action.is_valid(): cancel_action.call()
		else: dismiss()
		return
	if policy == Policy.INFORMATIONAL: return
	var owner := get_viewport().gui_get_focus_owner()
	if event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right") or event.is_action_pressed("ui_up") or event.is_action_pressed("ui_down"):
		for id in native_directional:
			if owner != null and resolve(id) == owner: return
	var back := event.is_action_pressed("ui_focus_prev") or event.is_action_pressed("ui_left") or event.is_action_pressed("ui_up")
	var next := event.is_action_pressed("ui_focus_next") or event.is_action_pressed("ui_right") or event.is_action_pressed("ui_down")
	var accept := event.is_action_pressed("ui_accept")
	if not (back or next or accept): return
	var controls: Array[Control] = []
	for id in allowed:
		var control := resolve(id)
		if control != null and control.focus_mode != Control.FOCUS_NONE: controls.append(control)
	for button in _actions.get_children():
		if button.is_visible_in_tree() and not button.disabled: controls.append(button)
	if is_instance_valid(_custom_surface):
		for child in _custom_surface.find_children("*", "Control", true, false):
			if child.is_visible_in_tree() and child.focus_mode == Control.FOCUS_ALL and not (child is BaseButton and child.disabled):
				controls.append(child)
	var index := controls.find(owner)
	if _closing or back or next or index < 0:
		get_viewport().set_input_as_handled()
		if not _closing and not controls.is_empty() and (back or next):
			controls[posmod(index + (-1 if back else 1), controls.size())].grab_focus()
