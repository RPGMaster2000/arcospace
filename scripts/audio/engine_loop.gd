extends AudioStreamPlayer
## One scene-owned voice. The host supplies thrust and selects when it is audible.
const Sfx = preload("res://scripts/audio/sfx.gd")
var level := 0.0
var target := 0.0
var gain_db := 0.0
var pitch_multiplier := 1.0
var _base_gain := -30.0
var _base_pitch := 1.0
var _configured := false


func _ready() -> void:
	volume_db = -60.0
	set_process(false)


func drive(power: float) -> void:
	target = clampf(power, 0.0, 1.0)
	if target > 0.0 or level > 0.0:
		set_process(true)


func _process(delta: float) -> void:
	level = move_toward(level, target, delta * 5.0)
	if is_zero_approx(level) and target == 0.0:
		reset()
		return
	var service := get_node_or_null("/root/Sfx")
	if service == null or service.volume <= 0.0:
		if playing: stop()
		return
	if not _configured:
		var event := Sfx.loop_event(&"map_engine", self, self)
		if event == null:
			return
		_base_gain = event.volume_db
		_base_pitch = event.pitch_scale
		_configured = true
	volume_db = lerpf(-60.0, _base_gain + gain_db, level)
	pitch_scale = _base_pitch * pitch_multiplier * lerpf(0.86, 1.36, level)
	if not playing and target > 0.0:
		play()


func reset() -> void:
	stop()
	level = 0.0
	target = 0.0
	volume_db = -60.0
	set_process(false)
