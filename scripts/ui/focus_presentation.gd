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
var _comparison: Control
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
var _tutorial := false
var _tutorial_age := 0.0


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


func present(options: Dictionary, visual: Control = null, native_size := Vector2.ZERO, comparison: Control = null) -> bool:
	var requested: Array = options.get("targets", [])
	for id in requested:
		if resolve(id) == null:
			if visual != null: visual.free()
			if comparison != null: comparison.free()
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
	_tutorial = options.get("tutorial", false) and visual == null
	_tutorial_age = 0.0
	_panel_extent = Vector2.ZERO if _tutorial else _panel_extent
	var frame := Holo.frame("dialog")
	if _tutorial:
		# Tutorial-only surface: no translucent nine-slice over text.
		frame.frame_texture = null
		frame.background_texture = null
		frame.ornament = null
		frame.bg_color = Color(0.055, 0.105, 0.16, 0.98)
		frame.border_color = Color(Holo.DEFAULT.edge, 0.74)
		frame.details = 1
		frame.cut = 8.0
		frame.set_content_margin_all(12.0)
	_panel.add_theme_stylebox_override("panel", frame)
	active = true
	_root.show()
	set_process(true)
	_remove_visual()
	_foreground = visual
	_foreground_size = native_size
	_comparison = comparison
	if _foreground != null:
		_root.add_child(_foreground)
		_visual_origin = options.get("origin", Rect2())
		var source := bounds_for(targets[0]) if not targets.is_empty() else _visual_origin
		if not source.has_area():
			source = Rect2(_root.size * 0.5 - native_size * 0.25, native_size * 0.5)
		_foreground.position = source.position
		_foreground.scale = Vector2.ONE * (source.size.x / native_size.x if native_size.x > 0 else 1.0)
		if is_instance_valid(_comparison):
			_root.add_child(_comparison)
			_comparison.modulate.a = 0.0 if Motion.duration(Holo.FOCUS_ENTER) > 0.0 else 1.0
			_comparison.position = source.position
			_comparison.scale = _foreground.scale
			var reveal_time := Motion.duration(Holo.FOCUS_ENTER)
			if reveal_time > 0.0:
				Motion.start(_comparison, &"panel").tween_property(_comparison, "modulate:a", 1.0, reveal_time)
	_clear_outlines()
	if options.get("outline", false):
		for i in targets.size():
			var outline := Panel.new()
			outline.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var style := Holo.frame("focus")
			if _tutorial:
				style.frame_texture = null
				style.background_texture = null
				style.ornament = null
				style.border_width_top = 1.15
				style.border_color = Color(Holo.DEFAULT.edge, 0.76)
				style.details = 1
				style.shadow_size = 1
				outline.self_modulate.a = 0.0 if Motion.duration(1.0, true) > 0.0 else 0.90
			outline.add_theme_stylebox_override("panel", style)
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
		var primary: bool = action.get("role", Holo.ActionRole.SECONDARY) == Holo.ActionRole.PRIMARY
		button.set_meta("tutorial_primary", primary)
		Holo.contextual_action(button, action.get("role", Holo.ActionRole.SECONDARY))
		if _tutorial and not primary:
			var quiet := Holo.frame("compact")
			quiet.frame_texture = null
			quiet.background_texture = null
			quiet.ornament = null
			quiet.bg_color = Color(0.06, 0.12, 0.18, 0.58)
			quiet.border_color = Color(Holo.DEFAULT.edge, 0.28)
			quiet.details = 0
			quiet.shadow_size = 0
			button.add_theme_stylebox_override("normal", quiet)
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
	if _tutorial:
		panel_area = _tutorial_layout(metrics, panel_area)
	elif _foreground != null:
		var hand_top := panel_area.end.y
		for id in allowed:
			var bounds := bounds_for(id)
			if bounds.has_area(): hand_top = minf(hand_top, bounds.position.y)
		var height: float = clampf(hand_top - panel_area.position.y - gap * 0.5, 120.0, panel_area.size.y)
		var factor: float = minf(height / maxf(1.0, _foreground_size.y),
			(panel_area.size.x * (0.62 if is_instance_valid(_comparison) else 0.36)
				- (gap * 2.0 if is_instance_valid(_comparison) else 0.0))
				/ maxf(1.0, _foreground_size.x * (2.0 if is_instance_valid(_comparison) else 1.0)))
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
		if is_instance_valid(_comparison):
			var next_at := at + Vector2(width + gap, 0)
			Motion.stop(_comparison, &"position")
			if seconds > 0.0:
				var slide := Motion.start(_comparison, &"position").set_parallel()
				slide.tween_property(_comparison, "position", next_at, seconds)
				slide.tween_property(_comparison, "scale", Vector2.ONE * factor, seconds)
			else:
				_comparison.position = next_at
				_comparison.scale = Vector2.ONE * factor
			if _comparison.has_method("fit_focus_description"):
				_comparison.fit_focus_description(ceili(14.5 / maxf(0.01, factor * metrics.scale)))
		var descriptor_left := at.x + width + gap * 2.0
		if is_instance_valid(_comparison): descriptor_left += width + gap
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


# All highlighted and permitted discrete targets are exclusion rectangles.
# The large skill-map canvas is an input surface, not a discrete highlighted
# button; keep its actual node/region anchor clear instead.
func _tutorial_exclusions(safe: Rect2) -> Array[Rect2]:
	var exclusions: Array[Rect2] = []
	var ids := targets.duplicate()
	for id in allowed:
		if id not in ids: ids.append(id)
	for id in ids:
		if id in native_directional: continue
		var bounds := bounds_for(id).intersection(safe)
		if not bounds.has_area() or bounds.get_area() > safe.get_area() * 0.6: continue
		exclusions.append(bounds.grow(12.0).intersection(safe))
	return exclusions


func _tutorial_layout(metrics, safe: Rect2) -> Rect2:
	var font: int = metrics.font_pixels(19)
	_heading.add_theme_font_size_override("font_size", metrics.font_pixels(24, 16.0))
	for label in _content.get_children():
		label.add_theme_font_size_override("font_size", font)
	for button in _actions.get_children():
		var primary: bool = button.get_meta("tutorial_primary", false)
		button.add_theme_font_size_override("font_size", font if primary else metrics.font_pixels(16))
		# A quieter secondary control still has a full accessible touch target.
		button.custom_minimum_size = Vector2(102.0 if primary else 0.0, metrics.action_height(42.0))
	var exclusions := _tutorial_exclusions(safe)
	var union := Rect2()
	for bounds in exclusions:
		union = union.merge(bounds) if union.has_area() else bounds
	var center := union.get_center() if union.has_area() else safe.get_center()
	var width := minf(safe.size.x, 620.0 if metrics.mode == Metrics.Mode.COMPACT else 520.0)
	# Measure actual wrapped font and action row, rather than a fixed 265px
	# empty panel. Longer lessons retain a scrollable body.
	var body_height := 0.0
	for label in _content.get_children():
		body_height += label.get_theme_font("font").get_multiline_string_size(
			label.text, HORIZONTAL_ALIGNMENT_LEFT, width - 32.0, font).y + 6.0
	var action_height: float = metrics.action_height(42.0)
	var row_width := 0.0
	var rows := 1
	for button in _actions.get_children():
		var minimum: Vector2 = button.get_combined_minimum_size()
		if row_width + minimum.x + 8.0 > width - 24.0 and row_width > 0.0:
			rows += 1
			row_width = 0.0
		row_width += minimum.x + 8.0
	var title_height: float = _heading.get_theme_font("font").get_height(_heading.get_theme_font_size("font_size"))
	var height_cap := minf(safe.size.y * 0.52, maxf(_descriptor_height, 330.0 if metrics.mode == Metrics.Mode.COMPACT else 250.0))
	var height := minf(safe.size.y, maxf(120.0, minf(height_cap, body_height + title_height + rows * (action_height + 6.0) + 52.0)))
	var size := Vector2(width, height)
	# Retain a valid previous position while world anchors move. A change of
	# viewport, content size, or actual occlusion triggers fresh placement.
	var previous := Rect2(_panel.position, size)
	if _panel_extent == size and safe.encloses(previous) and _tutorial_overlap(previous, exclusions) == 0.0:
		return previous
	var xs: Array[float] = [safe.position.x, safe.end.x - width, center.x - width * 0.5]
	var ys: Array[float] = [safe.position.y, safe.end.y - height, center.y - height * 0.5]
	for bounds in exclusions:
		xs.append(bounds.position.x - width)
		xs.append(bounds.end.x)
		ys.append(bounds.position.y - height)
		ys.append(bounds.end.y)
	# Favor a centered briefing away from the focused target. Overlap takes
	# precedence over distance, including when many card slots are highlighted.
	var preferred := Vector2(center.x - width * 0.5,
		union.position.y - height - 12.0 if union.has_area() and center.y > safe.get_center().y else center.y + 24.0)
	if not union.has_area(): preferred = safe.get_center() - size * 0.5
	var best := Rect2(safe.position, size)
	var best_score := INF
	for x in xs:
		for y in ys:
			var at := Vector2(clampf(x, safe.position.x, safe.end.x - width),
				clampf(y, safe.position.y, safe.end.y - height))
			var option := Rect2(at, size)
			var score := _tutorial_overlap(option, exclusions) * 1000.0 + at.distance_squared_to(preferred) / 1000.0
			if score < best_score:
				best_score = score
				best = option
	return best


func _tutorial_overlap(panel: Rect2, exclusions: Array[Rect2]) -> float:
	var area := 0.0
	for bounds in exclusions:
		area += panel.intersection(bounds).get_area()
	return area


func _update_holes() -> void:
	_bounds.clear()
	for id in targets:
		_bounds.append(bounds_for(id))
	for i in _outlines.size():
		var rect := _bounds[i].grow(3.0 if _tutorial else 5.0)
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


func _process(delta: float) -> void:
	if get_tree().paused:
		dismiss(false, false)
		return
	if _closing: return
	if _tutorial:
		_tutorial_age += delta
		var animated := Motion.duration(1.0, true) > 0.0
		var pulse := 0.74 + 0.22 * sin(_tutorial_age * TAU / 2.4)
		var alpha := pulse * smoothstep(0.0, 0.30, _tutorial_age) if animated else 0.90
		for outline in _outlines:
			outline.self_modulate.a = alpha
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
	for visual in [_foreground, _comparison]:
		if not is_instance_valid(visual): continue
		_root.remove_child(visual)
		visual.queue_free()
	_foreground = null
	_comparison = null


## The comparison is already committed by the owner. Return only the new face.
## The destination may be empty when a filter removes a fully upgraded card.
func accept_comparison(destination: Rect2) -> void:
	if not active or not is_instance_valid(_comparison):
		dismiss(false)
		return
	Motion.stop(_foreground, &"position")
	_root.remove_child(_foreground)
	_foreground.queue_free()
	_foreground = _comparison
	_comparison = null
	Motion.stop(_foreground, &"position")
	Motion.stop(_foreground, &"panel")
	_foreground.modulate = Color.WHITE
	_visual_origin = destination
	_exit_duration = 0.20
	if Motion.duration(0.12) <= 0.0:
		dismiss(false)
		return
	_closing = true
	# Keep the focus input boundary until the short reward flash and return complete.
	var glow := Motion.start(_foreground, &"accepted_upgrade")
	glow.tween_property(_foreground, "modulate", Color(1.36, 1.24, 0.88), 0.06)
	glow.tween_property(_foreground, "modulate", Color.WHITE, 0.08)
	glow.finished.connect(func():
		if not active: return
		_closing = false
		dismiss())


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
		if is_instance_valid(_comparison):
			Motion.stop(_comparison, &"position")
			tween.tween_property(_comparison, "modulate:a", 0.0, seconds)
		if is_instance_valid(_foreground):
			var source := bounds_for(targets[0]) if not targets.is_empty() else _visual_origin
			if source.has_area():
				Motion.stop(_foreground, &"position")
				tween.tween_property(_foreground, "position", source.position, seconds)
				tween.tween_property(_foreground, "scale", Vector2.ONE * source.size.x / _foreground_size.x, seconds)
			else: tween.tween_property(_foreground, "modulate:a", 0.0, seconds)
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
