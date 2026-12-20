extends Control
## Optical overlay for an assessment, not part of the battlefield or input.
const Spatial = preload("res://scripts/ui/holographic/spatial_anchor.gd")
const Preferences = preload("res://scripts/ui/menu_preferences.gd")
const INK := Color("87dff5")
const SWEEP_SECONDS := 0.94
const FADE_SECONDS := 1.65

var camera: Camera3D
var target: Node3D
var hull: AABB
var view: Control
var readouts: Control
var sweep_enabled := false
var fading := false
var elapsed := 0.0
var frame := Rect2()
var fade: Tween
var was_moving := false


func _ready() -> void:
	name = "EngagementScan"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	z_index = -1
	hide()


func present(animate: bool) -> void:
	if fade != null and fade.is_valid(): fade.kill()
	fading = false
	sweep_enabled = animate
	elapsed = 0.0
	self_modulate.a = 1.0
	show()


func skip_motion() -> void:
	sweep_enabled = false
	if fading: dismiss(false)
	else: queue_redraw()


func dismiss(animate: bool) -> void:
	if fade != null and fade.is_valid(): fade.kill()
	fading = true
	if not animate:
		hide()
		return
	fade = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	fade.tween_property(self, "self_modulate:a", 0.0, FADE_SECONDS)
	fade.tween_callback(hide)


func _process(delta: float) -> void:
	if not is_visible_in_tree() or not is_instance_valid(target): return
	var moving := sweep_enabled and Preferences.ui_motion() > 0
	if moving: elapsed += delta
	if fading and not moving:
		dismiss(false)
		return
	var canvas := view.get_rect()
	var safe := canvas.intersection(Rect2(Vector2.ZERO, size))
	if readouts.is_visible_in_tree():
		safe.end.y = minf(safe.end.y, readouts.position.y - 5.0)
	var measured := Spatial.projected_bounds(camera, target, hull, canvas)
	var next := measured.grow(10.0).intersection(safe) if measured.has_area() else Rect2()
	if moving or moving != was_moving or not frame.is_equal_approx(next):
		frame = next
		queue_redraw()
	was_moving = moving


func _draw() -> void:
	if frame.size.x < 22.0 or frame.size.y < 17.0: return
	var moving := sweep_enabled and Preferences.ui_motion() > 0
	var left := frame.position.x
	var right := frame.end.x
	var span := minf(16.0, frame.size.y * 0.25)
	for corner in [frame.position, Vector2(right, frame.position.y), Vector2(left, frame.end.y), frame.end]:
		var inward := Vector2(1.0 if corner.x == left else -1.0, 1.0 if corner.y == frame.position.y else -1.0)
		draw_line(corner, corner + Vector2(inward.x * span, 0), Color(INK, 0.64), 1.5, true)
		draw_line(corner, corner + Vector2(0, inward.y * span), Color(INK, 0.64), 1.5, true)
	var phase := fposmod(elapsed * 7.0, 8.0) if moving else 0.0
	for row in range(1, mini(48, int(frame.size.y / 8.0))):
		var y := frame.position.y + row * 8.0 - phase
		draw_line(Vector2(left + 3.0, y), Vector2(right - 3.0, y), Color(INK, 0.055), 1.0)
		if row % 3 == 0:
			draw_line(Vector2(right - 8.0, y), Vector2(right - 3.0, y), Color(INK, 0.38), 1.0)
	if moving and elapsed < SWEEP_SECONDS:
		var progress := clampf(elapsed / SWEEP_SECONDS, 0.0, 1.0)
		var y := lerpf(frame.position.y, frame.end.y, progress)
		var strength := sin(progress * PI)
		for trail in range(1, 5):
			var trail_y := y - trail * 3.0
			if trail_y > frame.position.y:
				draw_line(Vector2(left, trail_y), Vector2(right, trail_y), Color(INK, strength * 0.10 / trail), 2.0)
		draw_line(Vector2(left, y), Vector2(right, y), Color(INK, strength * 0.63), 2.0, true)
