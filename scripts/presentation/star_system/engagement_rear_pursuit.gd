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

# The player leads this variant. The pursuit line remains forward-facing
# while the hostile bends outward and makes the banking reversal.
const PLAYER_BUILDUP := 0.60
const PLAYER_BOOST := 1.61
const PLAYER_TURN := 2.62
const PLAYER_SETTLE := 1.17
const PLAYER_BANK := 16.0
const PLAYER_SECONDS := PLAYER_BUILDUP + PLAYER_BOOST + PLAYER_TURN + PLAYER_SETTLE
const PLAYER_TURN_START := PLAYER_BUILDUP + PLAYER_BOOST
const PLAYER_REVEAL_START := PLAYER_TURN_START + PLAYER_TURN

static func sample_player(seconds: float, mirror: float, clearance: float) -> Dictionary:
	var time := clampf(seconds, 0.0, PLAYER_SECONDS)
	var radius := maxf(0.60, clearance * 0.60 + 0.20)
	var initial := Vector3(-3.00, 0.06, -0.22 * mirror)
	var lift := initial + Vector3(0.60, 0.16, 0.0)
	var brake := Vector3(-0.36, 0.0, 0.0)
	var t := clampf((time - PLAYER_BUILDUP) / (PLAYER_SECONDS - PLAYER_BUILDUP), 0.0, 1.0)
	var u := 1.0 - (1.0 - t) ** 4 * (1.0 + 4.0 * t)
	var player := _cubic(initial, lift, brake, Vector3.ZERO, u)
	var heading := _tangent(initial, lift, brake, Vector3.ZERO, u) if u < 0.99999 else Vector3.RIGHT
	if time < PLAYER_BUILDUP:
		heading = Vector3.RIGHT.lerp(heading, _smooth(time / PLAYER_BUILDUP)).normalized()
	var bank := mirror * deg_to_rad(7.0) * sin(PI * u)
	var thrust := lerpf(0.14, 0.64, _smooth(time / PLAYER_BUILDUP))
	var focus := lerpf(0.22, 0.15, _smooth(time / PLAYER_BUILDUP))
	var camera_angle := 138.0
	var camera_distance := lerpf(1.14, 1.06, _smooth(time / PLAYER_BUILDUP))
	var elevation := 0.24
	var settlement := 0.0
	if time >= PLAYER_BUILDUP and time < PLAYER_TURN_START:
		var boost := (time - PLAYER_BUILDUP) / PLAYER_BOOST
		thrust = lerpf(0.64, 1.0, _smooth(boost / 0.25)) - 0.25 * _smooth((boost - 0.60) / 0.40)
		focus = 0.15
		camera_angle = 138.0
		camera_distance = lerpf(1.06, 1.00, _smooth(boost))
	elif time >= PLAYER_TURN_START and time < PLAYER_REVEAL_START:
		var turn := (time - PLAYER_TURN_START) / PLAYER_TURN
		thrust = lerpf(0.75, 0.36, _smooth(turn))
		focus = lerpf(0.15, 0.10, _smooth(turn))
		camera_angle = 112.0
		camera_distance = lerpf(1.00, 0.94, _smooth(turn))
	elif time >= PLAYER_REVEAL_START:
		var settle := (time - PLAYER_REVEAL_START) / PLAYER_SETTLE
		thrust = lerpf(0.36, 0.14, _smooth(settle))
		focus = lerpf(0.10, 0.0, _smooth(settle))
		camera_angle = 112.0
		camera_distance = 0.94
		settlement = _smooth(settle)
	# Opposing ship's own course: it moves and banks outward, reverses
	# through a broad semicircle, then brakes while the player closes.
	var enemy_initial := Vector3(0.75, 0.0, 0.20 * mirror)
	var speed := PI * radius / PLAYER_TURN
	# Preserve a forward tangent even for the widest hull-clearance turn.
	var turn_x := maxf(1.45, enemy_initial.x + 0.12 + speed * PLAYER_TURN_START / 3.0)
	var turn_entry := Vector3(turn_x, 0.16, 2.0 * radius * mirror)
	var turn_exit := Vector3(turn_x, 0.04, 0.0)
	var enemy := enemy_initial
	var enemy_heading := Vector3.RIGHT
	var enemy_bank := 0.0
	var enemy_thrust := 0.38
	if time < PLAYER_TURN_START:
		var v := time / PLAYER_TURN_START
		var b := enemy_initial + Vector3.RIGHT * 0.10
		var c := turn_entry - Vector3.RIGHT * (speed * PLAYER_TURN_START / 3.0)
		enemy = _cubic(enemy_initial, b, c, turn_entry, v)
		enemy_heading = _tangent(enemy_initial, b, c, turn_entry, v)
		enemy_bank = mirror * deg_to_rad(10.0) * sin(TAU * v)
		enemy_thrust = lerpf(0.38, 0.62, _smooth(v))
	elif time < PLAYER_REVEAL_START:
		var turn := (time - PLAYER_TURN_START) / PLAYER_TURN
		var angle := PI * turn
		enemy = Vector3(turn_entry.x + radius * sin(angle),
			lerpf(turn_entry.y, turn_exit.y, _smooth(turn)), radius * (1.0 + cos(angle)) * mirror)
		enemy_heading = Vector3(PI * radius * cos(angle), (turn_exit.y - turn_entry.y) * 6.0 * turn * (1.0 - turn), -PI * radius * sin(angle) * mirror).normalized()
		enemy_bank = -mirror * deg_to_rad(PLAYER_BANK) * _smooth(turn / 0.24) * (1.0 - _smooth((turn - 0.72) / 0.28))
		enemy_thrust = lerpf(0.62, 0.40, _smooth(turn))
	else:
		var settle := (time - PLAYER_REVEAL_START) / PLAYER_SETTLE
		var control := turn_exit - Vector3.RIGHT * (speed * PLAYER_SETTLE / 3.0)
		enemy = _cubic(turn_exit, control, Vector3.RIGHT, Vector3.RIGHT, settle)
		enemy.y = turn_exit.y * (1.0 - _smoother(settle))
		var dx := 3.0 * (control.x - turn_exit.x) * (1.0 - settle) ** 2 + 6.0 * (1.0 - control.x) * (1.0 - settle) * settle
		enemy_heading = Vector3(dx, -turn_exit.y * 30.0 * settle * settle * (1.0 - settle) ** 2, 0.0).normalized() if settle < 0.99999 else Vector3.LEFT
		enemy_thrust = lerpf(0.40, 0.14, _smooth(settle))
	return {"player": player, "heading": heading, "bank": bank, "enemy": enemy,
		"enemy_heading": enemy_heading, "enemy_bank": enemy_bank, "thrust": thrust, "enemy_thrust": enemy_thrust,
		"camera_angle": camera_angle + (4.0 if mirror < 0.0 else 0.0) * (1.0 - settlement),
		"camera_distance": camera_distance, "elevation": elevation, "focus": focus, "fov": 44.0, "settlement": settlement}
