extends RefCounted
## Pure presentation tracks. Ship offsets are fractions of the authored
## separation (along the battle axis, across it). Angles are degrees relative
## to each ship's authored orientation; camera keys are yaw, distance, shoulder.
const FRONT_LIMIT := 45.0
const REAR_LIMIT := 135.0
const SECONDS := 6.0
const NEUTRAL_SECONDS := 2.8
const Rear = preload("res://scripts/presentation/star_system/engagement_rear_pursuit.gd")
const TIMES := [0.0, 0.32, 0.68, 1.0]
# Camera offsets are in measured player hull lengths in battle-axis coordinates.
# Each cut holds a heading relative to the course while the ships move through it.
const SHOTS := {
	"front": [
		{"until": 0.34, "offset": Vector3(1.10, -0.30, 1.10), "look": 0.0, "fov": 44.0},
		{"until": 1.0, "offset": Vector3(-1.65, 0.25, 1.05), "look": 0.30, "fov": 46.0},
	],
	"flank": [
		{"until": 0.50, "offset": Vector3(-1.40, 0.15, 0.40), "look": 0.18, "fov": 42.0},
		{"until": 1.0, "offset": Vector3(-1.30, -0.10, 1.40), "look": 0.28, "fov": 46.0},
	],
}
const TRACKS := {
	"front": {
		"player": [Vector4(-0.75,-0.16,-8,-2), Vector4(-0.40,-0.13,-6,-3), Vector4(-0.13,-0.07,-3,-2), Vector4.ZERO],
		"enemy": [Vector4(1.05,0.16,9,2), Vector4(0.57,0.13,7,3), Vector4(0.19,0.07,3,2), Vector4.ZERO],
		"camera": [Vector3(-10,1.25,-0.04), Vector3(-14,1.17,-0.10), Vector3(-5,1.09,-0.04), Vector3(0,1,0)],
	},
	"flank": {
		"player": [Vector4(-0.65,-0.22,24,-2), Vector4(-0.38,-0.28,18,-5), Vector4(-0.12,-0.15,7,-4), Vector4.ZERO],
		"enemy": [Vector4(-0.20,1.35,-68,2), Vector4(0.16,0.94,-49,5), Vector4(0.17,0.38,-19,4), Vector4.ZERO],
		"camera": [Vector3(12,1.28,0.08), Vector3(18,1.18,0.14), Vector3(8,1.09,0.06), Vector3(0,1,0)],
	},
	"neutral": {
		"player": [Vector4(-0.18,-0.13,0,0), Vector4(-0.09,-0.18,8,-5), Vector4(-0.04,-0.06,4,0), Vector4.ZERO],
		"enemy": [Vector4(0.18,0.13,0,0), Vector4(0.09,0.18,8,5), Vector4(0.04,0.06,4,0), Vector4.ZERO],
		"camera": [Vector3(0,1.08,0), Vector3(-6,1.04,-0.04), Vector3(4,1.02,0.02), Vector3(0,1,0)],
	},
}


static func select(bearing: Variant, pursuit: Variant = null) -> Dictionary:
	if pursuit != null: return {"name": "player_rear", "mirror": -1.0 if float(pursuit) < 0.0 else 1.0}
	if bearing == null: return {"name": "neutral", "mirror": 1.0}
	var angle := float(bearing)
	var magnitude := absf(angle)
	var name := "front" if magnitude <= FRONT_LIMIT else ("rear" if magnitude >= REAR_LIMIT else "flank")
	return {"name": name, "mirror": -1.0 if angle < 0.0 else 1.0}


static func duration(profile: Dictionary) -> float:
	return NEUTRAL_SECONDS if profile.name == "neutral" else SECONDS


static func _sample(keys: Array, progress: float) -> Variant:
	var t := clampf(progress, 0.0, 1.0)
	var leg := 0 if t < TIMES[1] else (1 if t < TIMES[2] else 2)
	var fraction := inverse_lerp(TIMES[leg], TIMES[leg + 1], t)
	var previous: Variant = keys[maxi(0, leg - 1)]
	var following: Variant = keys[mini(keys.size() - 1, leg + 2)]
	# Catmull-Rom gives continuous motion through the broad turning points.
	var a: Variant = keys[leg]
	var b: Variant = keys[leg + 1]
	var squared := fraction * fraction
	return 0.5 * (2.0 * a + (b - previous) * fraction + (2.0 * previous - 5.0 * a + 4.0 * b - following) * squared + (3.0 * a - previous - 3.0 * b + following) * squared * fraction)


static func sample(profile: Dictionary, progress: float) -> Dictionary:
	var track: Dictionary = TRACKS[profile.name]
	var player: Vector4 = _sample(track.player, progress)
	var enemy: Vector4 = _sample(track.enemy, progress)
	var camera: Vector3 = _sample(track.camera, progress)
	var mirror: float = profile.mirror
	return {"player": Vector4(player.x, player.y * mirror, player.z * mirror, player.w * mirror),
		"enemy": Vector4(enemy.x, enemy.y * mirror, enemy.z * mirror, enemy.w * mirror),
		"camera": Vector3(camera.x * mirror, camera.y, camera.z * mirror)}
