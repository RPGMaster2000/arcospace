extends Control
## Cosmetic camera offset and title; no additional viewport or simulation.
const Preferences = preload("res://scripts/ui/menu_preferences.gd")
const Sound = preload("res://scripts/audio/sfx.gd")
var departing := false
var weight := 0.0
var animation: Tween
var veil: ColorRect
var caption: Label
var hud: Control

static func enabled() -> bool:
	return Preferences.ui_motion() > 0 and not Preferences.skip_cinematics()

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 20
	veil = ColorRect.new()
	veil.color = Color("09121d")
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(veil)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	caption = Label.new()
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	caption.add_theme_font_size_override("font_size", 26)
	caption.add_theme_constant_override("outline_size", 8)
	add_child(caption)
	caption.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hide()

func arrive(host: Control) -> void:
	if not enabled(): return
	hud = host.hud_margin
	show()
	weight = 1.0
	veil.modulate.a = 1.0
	caption.text = "PLANETARY ASSAULT\n" + str(host.planet_name)
	Sound.ground(&"arrival", host, &"", 0.6)
	caption.modulate = Color.WHITE
	hud.modulate.a = 0.0
	animation = create_tween().set_parallel(true)
	animation.tween_property(veil, "modulate:a", 0.0, 0.55)
	animation.tween_property(self, "weight", 0.0, 1.65).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	animation.tween_property(caption, "modulate:a", 0.0, 0.45).set_delay(1.05)
	animation.tween_property(hud, "modulate:a", 1.0, 0.45).set_delay(1.2)
	animation.chain().tween_callback(cancel)

func depart(host: Control, outcome: String) -> void:
	cancel()
	if not enabled(): return
	departing = true
	hud = host.hud_margin
	show()
	mouse_filter = Control.MOUSE_FILTER_STOP
	veil.modulate.a = 0.0
	caption.text = "PLANET LIBERATED" if outcome == "VICTORY" else ("WITHDRAWAL" if outcome.is_empty() else "ASSAULT FAILED")
	caption.modulate = Color("a2d8ca") if outcome == "VICTORY" else Color("e4b4aa")
	caption.modulate.a = 0.0
	animation = create_tween().set_parallel(true)
	animation.tween_property(hud, "modulate:a", 0.0, 0.25)
	animation.tween_property(caption, "modulate:a", 1.0, 0.3)
	animation.tween_property(self, "weight", 0.35, 1.3)
	animation.tween_property(veil, "modulate:a", 1.0, 0.55).set_delay(0.8)
	if outcome.is_empty(): Sound.ground(&"withdrawal", host, &"result_reveal", 0.55)

func apply_camera(camera: Camera3D, groups: Array[Dictionary]) -> void:
	if not visible or weight <= 0.0 or groups.size() != 3: return
	var target: Vector3 = groups[1].player.global_position + Vector3.UP * 0.6
	var pose := camera.global_transform
	var cinematic := Transform3D(Basis.IDENTITY, target + Vector3(-9, 8, 15)).looking_at(target, Vector3.UP)
	camera.global_transform = pose.interpolate_with(cinematic, weight)
	camera.size = lerpf(camera.size, 13.0, weight)

func _input(event: InputEvent) -> void:
	# A player can immediately take command; do not swallow the first gesture.
	if visible and not departing and (event is InputEventScreenTouch or event is InputEventMouseButton or event is InputEventKey):
		if event.is_pressed(): cancel()

func cancel() -> void:
	if animation != null and animation.is_valid(): animation.kill()
	if is_instance_valid(hud): hud.modulate.a = 1.0
	weight = 0.0
	departing = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	hide()
