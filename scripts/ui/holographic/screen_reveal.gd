extends ColorRect
## A short shared visual veil. Never owns gameplay, modal focus, input barriers,
## loading readiness or a viewport. No screen readback or offscreen composition.
const Preferences = preload("res://scripts/ui/menu_preferences.gd")
const REVEAL_SHADER = preload("res://shaders/holographic_reveal.gdshader")
const DEFAULT_ACCENT := Color("71c6e7")
const PLATE := Color("07131f")
const MAJOR_OPEN := 0.48
const MAJOR_CLOSE := 0.20
const DOSSIER_OPEN := 0.76
const RETURN_OPEN := 0.42
const NODE_NAME := "HolographicScreenReveal"
var animation: Tween
var progress := 1.0:
	set(value):
		progress = clampf(value, 0.0, 1.0)
		if material is ShaderMaterial: material.set_shader_parameter("progress", progress)


static func enabled() -> bool:
	return Preferences.ui_motion() > 0 and not Preferences.skip_cinematics()


static func make_material(tint := DEFAULT_ACCENT, background := PLATE) -> ShaderMaterial:
	var shader_material := ShaderMaterial.new()
	shader_material.shader = REVEAL_SHADER
	shader_material.set_shader_parameter("accent", tint)
	shader_material.set_shader_parameter("plate", background)
	return shader_material


static func mount(host: Control) -> ColorRect:
	var existing := host.get_node_or_null(NODE_NAME) as ColorRect
	if existing != null: return existing
	var reveal = load("res://scripts/ui/holographic/screen_reveal.gd").new()
	reveal.name = NODE_NAME
	host.add_child(reveal)
	reveal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return reveal


static func cancel_for(host: Control) -> void:
	if not is_instance_valid(host): return
	var reveal := host.get_node_or_null(NODE_NAME)
	if is_instance_valid(reveal): reveal.cancel()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	z_index = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	material = make_material()
	hide()
	# Parent dismissal and rapid synchronous resets cannot strand a veil.
	visibility_changed.connect(_visibility_changed)
	Preferences.events.ui_motion_changed.connect(_motion_changed)


func _motion_changed(profile: int) -> void:
	if profile == 0: cancel()


func _visibility_changed() -> void:
	if not is_visible_in_tree() and visible: cancel()


func cancel() -> void:
	if animation != null and animation.is_valid(): animation.kill()
	animation = null
	progress = 1.0
	hide()


func play(seconds: float, tint := DEFAULT_ACCENT, reverse := false, background := PLATE) -> void:
	var start := progress if visible else (1.0 if reverse else 0.0)
	cancel()
	if not enabled() or seconds <= 0.0 or not is_inside_tree(): return
	material.set_shader_parameter("accent", tint)
	material.set_shader_parameter("plate", background)
	progress = start
	show()
	animation = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	animation.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	animation.tween_property(self, "progress", 0.0 if reverse else 1.0, seconds)
	animation.tween_callback(_finish)


func _finish() -> void:
	animation = null
	progress = 1.0
	hide()
