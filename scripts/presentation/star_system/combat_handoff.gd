extends CanvasLayer
## One frozen render target and one scene-owned transition. No viewport readback.
const Sweep = preload("res://shaders/starfront_combat_handoff.gdshader")
const Type = preload("res://scripts/ui/holographic/typography.gd")
const ACCESSIBLE_SECONDS := 0.08
const RETURN_SECONDS := 0.72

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


func reveal_assessment(animated: bool, duration: float, direction := 1.0) -> void:
	# Keep the frozen-frame handoff, but use an even fade instead of a wipe.
	material.set_shader_parameter("sweep", false)
	material.set_shader_parameter("direction", direction)
	motion = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	motion.tween_method(_set_progress, 0.0, 1.0, duration if animated else ACCESSIBLE_SECONDS)


func present_return(message: String, animated: bool, tint_fade := true) -> void:
	plate.hide()
	var tint := ColorRect.new()
	tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tint.material = material
	add_child(tint)
	tint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	material.set_shader_parameter("returning", true)
	material.set_shader_parameter("direction", -1.0)
	# Keep the frozen-frame handoff, but use an even fade instead of a wipe.
	material.set_shader_parameter("sweep", false)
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
	if animated and tint_fade:
		motion.tween_method(_set_progress, 0.0, 1.0, RETURN_SECONDS)
	else:
		tint.hide()
	motion.tween_callback(tint.hide)
	motion.tween_interval(2.4)
	if animated: motion.tween_property(notice, "modulate:a", 0.0, 0.20)
	motion.tween_callback(queue_free)


func _set_progress(value: float) -> void:
	material.set_shader_parameter("progress", value)
