extends RefCounted
## Rear interception in battle-axis coordinates, measured in authored separation.
## The player flies a cubic climbing pass, tangent-continuous semicircle and
## braking approach. The pursuer has its own monotonically decelerating course.
const BUILDUP := 0.72
const BOOST := 1.38
const TURN := 3.05
const SETTLE := 1.08
const SECONDS := BUILDUP + BOOST + TURN + SETTLE
const TURN_START := BUILDUP + BOOST
const REVEAL_START := TURN_START + TURN
const TURN_X := -0.82
const CRUISE_HEIGHT := 0.94
const BANK := 24.0

static func _smooth(t: float) -> float:
	t = clampf(t, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)

static func _smoother(t: float) -> float:
	t = clampf(t, 0.0, 1.0)
	return t * t * t * (t * (6.0 * t - 15.0) + 10.0)

static func _cubic(a: Vector3, b: Vector3, c: Vector3, d: Vector3, t: float) -> Vector3:
	var r := 1.0 - t
	return a * r * r * r + 3.0 * b * r * r * t + 3.0 * c * r * t * t + d * t * t * t

static func _tangent(a: Vector3, b: Vector3, c: Vector3, d: Vector3, t: float) -> Vector3:
	var r := 1.0 - t
	return (3.0 * (b - a) * r * r + 6.0 * (c - b) * r * t + 3.0 * (d - c) * t * t).normalized()

static func sample(seconds: float, mirror: float, clearance: float) -> Dictionary:
	var time := clampf(seconds, 0.0, SECONDS)
	var lateral := maxf(0.58, clearance + 0.12)
	var radius := maxf(0.72, lateral * 0.62 + 0.30)
	var initial := Vector3(1.72, 0.10, -lateral * mirror)
	var turn_entry := Vector3(TURN_X, CRUISE_HEIGHT, -2.0 * radius * mirror)
	var turn_exit := Vector3(TURN_X, 0.12, 0.0)
	var turn_speed := PI * radius / TURN
	var player := initial
	var lift_tangent := Vector3(-0.48, 0.20, 0.0)
	var heading := Vector3.LEFT.lerp(lift_tangent.normalized(), _smooth(time / BUILDUP)).normalized()
	var bank := 0.0
	var thrust := lerpf(0.14, 0.62, _smooth(time / BUILDUP))
	var focus := 0.22 * (1.0 - _smooth(time / BUILDUP))
	var assessment_angle := -mirror * 64.0
	var buildup_angle := -mirror * 52.0
	# The rear-side camera crosses the wake during the climbing pass, then
	# arcs on the battle-facing side. This avoids an extra full apparent spin.
	var boost_angle := 20.0 if mirror > 0.0 else 30.0
	var turn_angle := 92.0 if mirror > 0.0 else 108.0
	var camera_angle := lerpf(assessment_angle, buildup_angle, _smooth(time / BUILDUP))
	var camera_distance := lerpf(1.0, 0.86, _smooth(time / BUILDUP))
	var elevation := 0.26
	var fov := 48.0
	var settlement := 0.0
	if time >= BUILDUP and time < TURN_START:
		var t := (time - BUILDUP) / BOOST
		# Zero starting velocity, then an acceleration burst. The final speed
		# matches the semicircle's tangent rather than stopping at the join.
		var u := t * t * (2.0 - t)
		var b := initial + lift_tangent
		var c := turn_entry + Vector3.RIGHT * (turn_speed * BOOST / 3.0)
		player = _cubic(initial, b, c, turn_entry, u)
		heading = _tangent(initial, b, c, turn_entry, u)
		thrust = lerpf(0.62, 1.0, _smooth(t / 0.24)) - 0.32 * _smooth((t - 0.58) / 0.42)
		camera_angle = lerpf(buildup_angle, boost_angle, _smooth((t - 0.20) / 0.80))
		camera_distance = lerpf(0.86, 0.79, _smooth(t))
		elevation = lerpf(0.26, 0.21, _smooth(t))
	elif time >= TURN_START and time < REVEAL_START:
		var t := (time - TURN_START) / TURN
		var angle := PI * t
		player = Vector3(TURN_X - radius * sin(angle),
			lerpf(CRUISE_HEIGHT, turn_exit.y, _smooth(t)),
			-radius * (1.0 + cos(angle)) * mirror)
		heading = Vector3(-PI * radius * cos(angle),
			(turn_exit.y - CRUISE_HEIGHT) * 6.0 * t * (1.0 - t),
			PI * radius * sin(angle) * mirror).normalized()
		bank = -mirror * deg_to_rad(BANK) * _smooth(t / 0.24) * (1.0 - _smooth((t - 0.72) / 0.28))
		thrust = lerpf(0.68, 0.48, _smooth(t))
		camera_angle = lerpf(boost_angle, turn_angle, _smooth(t))
		camera_distance = lerpf(0.79, 0.94, _smooth(t))
		elevation = lerpf(0.21, 0.25, _smooth(t))
	elif time >= REVEAL_START:
		var t := (time - REVEAL_START) / SETTLE
		var control := turn_exit + Vector3.RIGHT * (turn_speed * SETTLE / 3.0)
		player = _cubic(turn_exit, control, Vector3.ZERO, Vector3.ZERO, t)
		# Smoother altitude decay yields a horizontal tangent at touchdown.
		player.y = turn_exit.y * (1.0 - _smoother(t))
		var dx := 3.0 * (control.x - turn_exit.x) * (1.0 - t) ** 2 + 6.0 * -control.x * (1.0 - t) * t
		heading = Vector3(dx, -turn_exit.y * 30.0 * t * t * (1.0 - t) ** 2, 0.0).normalized() if t < 0.99999 else Vector3.RIGHT
		thrust = lerpf(0.48, 0.14, _smooth(t))
		camera_angle = turn_angle
		camera_distance = 0.94
		elevation = 0.25
		settlement = _smooth(t)
	# The pursuer closes while the player builds thrust, slips underneath the
	# climbing player and brakes on its own course. It never follows the camera.
	var enemy_time := clampf(time / 2.65, 0.0, 1.0)
	var remainder := 1.0 - enemy_time
	var enemy := Vector3(1.0 + 1.84 * remainder ** 3, 0.0, 0.16 * mirror * remainder ** 4)
	var enemy_heading := Vector3(-1.84 * 3.0, 0.0, -0.16 * mirror * 4.0 * remainder).normalized()
	return {"player": player, "heading": heading, "bank": bank, "enemy": enemy,
		"enemy_heading": enemy_heading, "thrust": thrust, "enemy_thrust": lerpf(0.39, 0.14, _smooth(enemy_time)),
		"camera_angle": camera_angle, "camera_distance": camera_distance, "elevation": elevation,
		"focus": focus, "fov": fov, "settlement": settlement}
