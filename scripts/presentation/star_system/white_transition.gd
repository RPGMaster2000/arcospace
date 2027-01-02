extends CanvasLayer
# Scene-owned curtain survives replacement of the map UI by the battle child.
# Owns one cancellable fade/delay at a time; interrupted waiters return false.
signal settled
const Iris = preload("res://scripts/presentation/opening/optical_iris.gd")
const Sound = preload("res://scripts/audio/sfx.gd")
const Preferences = preload("res://scripts/ui/menu_preferences.gd")
var curtain: ColorRect
var motion: Tween
var revision: int = 0


func _ready() -> void:
	layer = 300
	curtain = ColorRect.new()
	curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	curtain.color = Color(1, 1, 1, 0)
	curtain.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(curtain)
	curtain.hide()


func block() -> void:
	curtain.show()


func fade(opacity: float, duration: float) -> bool:
	cancel(false)
	curtain.material = null
	var request: int = revision
	block()
	motion = create_tween()
	motion.tween_property(curtain, "color:a", opacity, duration)
	motion.tween_callback(settled.emit)
	await settled
	if request != revision or not is_inside_tree():
		return false
	if opacity == 0:
		curtain.hide()
		curtain.color = Color(1, 1, 1, 0)
	return true


func iris_covered() -> bool:
	return is_instance_valid(curtain) and curtain.visible and curtain.material is ShaderMaterial \
		and curtain.material.shader == Iris.SHADER \
		and is_equal_approx(float(curtain.material.get_shader_parameter("openness")), 0.0)


# Close and open the same scene-owned curtain around projected ship anchors.
# Like fade()/pause(), revision cancellation wakes waiters; loading readiness
# and the actual battle/map ownership transfer remain with the caller.
func optical_iris(opening: bool, duration: float, anchor: Callable) -> bool:
	cancel(false)
	var request := revision
	var shader := Iris.material_for(curtain)
	curtain.color = Iris.PLATE
	var start := 0.0 if opening else 1.0
	var finish := 1.0 if opening else 0.0
	var sample := func(value: float):
		Iris.set_frame(curtain, shader, anchor.call() if anchor.is_valid() else Vector2(0.5, 0.5), value)
	sample.call(start)
	block()
	# One restrained registration sweep for the complete close/open pair.
	# Keep its scope alive across the actual scene swap; never retrigger on open.
	if not opening and Preferences.ui_motion() > 0 and not Preferences.skip_cinematics():
		_stop_iris_sound()
		Sound.starfront(&"optical_transfer", self, &"ui_confirm", Sound.StarfrontBank.optical_transfer_gain())
	motion = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	motion.tween_method(sample, start, finish, duration * Iris.DURATION_SCALE).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	motion.tween_callback(settled.emit)
	await settled
	if request != revision or not is_inside_tree(): return false
	if opening:
		curtain.hide()
		curtain.material = null
		curtain.color = Color(1, 1, 1, 0)
	return true


func pause(duration: float) -> bool:
	cancel(false)
	var request: int = revision
	motion = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	motion.tween_interval(duration)
	motion.tween_callback(settled.emit)
	await settled
	return request == revision and is_inside_tree()


func cancel(clear: bool = true) -> void:
	revision += 1
	if motion and motion.is_valid():
		motion.kill()
	if clear and is_instance_valid(curtain):
		_stop_iris_sound()
		curtain.material = null
		curtain.color = Color(1, 1, 1, 0)
		curtain.hide()
	settled.emit()


func _stop_iris_sound() -> void:
	if not is_inside_tree(): return
	var service := get_node_or_null("/root/Sfx")
	if service != null: service.stop_scope(get_instance_id())


func _exit_tree() -> void:
	cancel()
