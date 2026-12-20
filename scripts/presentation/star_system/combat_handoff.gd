extends CanvasLayer
## One frozen render target and one scene-owned transition. No viewport readback.
const Sweep = preload("res://shaders/starfront_combat_handoff.gdshader")
const Type = preload("res://scripts/ui/holographic/typography.gd")
const Sfx = preload("res://scripts/audio/sfx.gd")

const FIRST_SECONDS := 0.42
const REPEAT_SECONDS := 0.16
const ACCESSIBLE_SECONDS := 0.08
const RETURN_SECONDS := 0.17

var plate: TextureRect
var material: ShaderMaterial
var motion: Tween


func _ready() -> void:
	layer = 299
	plate = TextureRect.new()
	plate.name = "FrozenFrame"
	plate.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	plate.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(plate)
	plate.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	material = ShaderMaterial.new()
	material.shader = Sweep
	plate.material = material
	_set_progress(0.0)


func hold(frame: Texture2D) -> void:
	plate.texture = frame


func reveal(board: Control, center: Vector2, direction: float, animated: bool, first: bool) -> float:
	var duration := ACCESSIBLE_SECONDS
	if animated: duration = FIRST_SECONDS if first else REPEAT_SECONDS
	var sweep := animated and first
	var hold_seconds := 0.08 if sweep else 0.0
	material.set_shader_parameter("sweep", sweep)
	material.set_shader_parameter("direction", direction)
	motion = create_tween().set_parallel(true)
	motion.tween_method(_set_progress, 0.0, 1.0, duration - hold_seconds).set_delay(hold_seconds).set_trans(Tween.TRANS_SINE)
	if animated:
		motion.tween_method(board.frame_starfront_entry.bind(center), 0.0, 1.0, duration - hold_seconds).set_delay(hold_seconds)
	if sweep:
		motion.tween_callback(func(): Sfx.play(&"ship_departure", board, 0.72)).set_delay(hold_seconds)
		motion.tween_method(_set_softness, 0.0, 1.0, hold_seconds)
		motion.tween_method(_set_softness, 1.0, 0.0, 0.24).set_delay(hold_seconds)
	return duration


func present_return(message: String, animated: bool) -> void:
	plate.hide()
	var tint := ColorRect.new()
	tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tint.material = material
	add_child(tint)
	tint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	material.set_shader_parameter("returning", true)
	material.set_shader_parameter("direction", -1.0)
	material.set_shader_parameter("sweep", animated)
	var notice := Label.new()
	notice.name = "ContactOutcome"
	notice.text = message
	notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	notice.add_theme_font_override("font", Type.face(Type.Heading))
	notice.add_theme_font_size_override("font_size", 23)
	notice.add_theme_color_override("font_color", Color("c9f3ff"))
	notice.add_theme_color_override("font_outline_color", Color("07101a"))
	notice.add_theme_constant_override("outline_size", 10)
	add_child(notice)
	notice.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	notice.anchor_top = 0.22
	notice.anchor_bottom = 0.22
	motion = create_tween()
	if animated:
		motion.tween_method(_set_progress, 0.0, 1.0, RETURN_SECONDS)
	motion.tween_callback(tint.hide)
	motion.tween_interval(2.4)
	if animated: motion.tween_property(notice, "modulate:a", 0.0, 0.20)
	motion.tween_callback(queue_free)


func _set_progress(value: float) -> void:
	material.set_shader_parameter("progress", value)


func _set_softness(value: float) -> void:
	material.set_shader_parameter("softness", value)
