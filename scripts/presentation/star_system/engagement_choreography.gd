extends RefCounted
## Pure presentation tracks. Ship offsets are fractions of the authored
## separation (along the battle axis, across it). Angles are degrees relative
## to each ship's authored orientation; camera keys are yaw, distance, shoulder.
const FRONT_LIMIT := 45.0
const REAR_LIMIT := 135.0
const SECONDS := 2.8
const TIMES := [0.0, 0.32, 0.68, 1.0]
const TRACKS := {
	"front": {
		"player": [Vector4(-0.32,-0.36,-12,-6), Vector4(0.65,-0.52,18,-16), Vector4(0.34,-0.31,-105,13), Vector4.ZERO],
		"enemy": [Vector4(0.32,0.36,12,6), Vector4(-0.65,0.52,18,16), Vector4(-0.34,0.31,-105,-13), Vector4.ZERO],
		"camera": [Vector3(-5,1.10,-0.04), Vector3(-18,1.04,-0.20), Vector3(12,1.05,0.08), Vector3(0,1,0)],
	},
	"flank": {
		"player": [Vector4(-0.12,-0.27,8,-4), Vector4(0.16,-0.37,-35,-16), Vector4(0.12,-0.12,-22,8), Vector4.ZERO],
		"enemy": [Vector4(-0.55,0.94,-95,5), Vector4(0.32,0.66,-135,-16), Vector4(0.25,0.28,-40,10), Vector4.ZERO],
		"camera": [Vector3(10,1.08,0.04), Vector3(23,1.04,0.16), Vector3(10,1.05,0.07), Vector3(0,1,0)],
	},
	"rear": {
		"player": [Vector4(0.25,-0.30,0,-3), Vector4(0.34,-0.58,35,-18), Vector4(-0.14,-0.33,-65,15), Vector4.ZERO],
		"enemy": [Vector4(-1.28,0.40,180,4), Vector4(-0.18,0.77,145,-15), Vector4(0.35,0.32,38,10), Vector4.ZERO],
		"camera": [Vector3(-22,1.05,-0.09), Vector3(-13,1.06,-0.15), Vector3(17,1.05,0.08), Vector3(0,1,0)],
	},
	"neutral": {
		"player": [Vector4(-0.18,-0.13,0,0), Vector4(-0.09,-0.18,8,-5), Vector4(-0.04,-0.06,4,0), Vector4.ZERO],
		"enemy": [Vector4(0.18,0.13,0,0), Vector4(0.09,0.18,8,5), Vector4(0.04,0.06,4,0), Vector4.ZERO],
		"camera": [Vector3(0,1.08,0), Vector3(-6,1.04,-0.04), Vector3(4,1.02,0.02), Vector3(0,1,0)],
	},
}


static func select(bearing: Variant) -> Dictionary:
	if bearing == null: return {"name": "neutral", "mirror": 1.0}
	var angle := float(bearing)
	var magnitude := absf(angle)
	var name := "front" if magnitude <= FRONT_LIMIT else ("rear" if magnitude >= REAR_LIMIT else "flank")
	return {"name": name, "mirror": -1.0 if angle < 0.0 else 1.0}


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


static func sample(profile: Dictionary, progress: float, forced: bool) -> Dictionary:
	var track: Dictionary = TRACKS[profile.name]
	var player_progress := progress
	if forced and profile.name == "rear":
		# The pursuer moves first. The player's turn still ends at the same time.
		player_progress = clampf((progress - 0.12) / 0.88, 0.0, 1.0)
	var player: Vector4 = _sample(track.player, player_progress)
	var enemy: Vector4 = _sample(track.enemy, progress)
	var camera: Vector3 = _sample(track.camera, progress)
	var mirror: float = profile.mirror
	return {"player": Vector4(player.x, player.y * mirror, player.z * mirror, player.w * mirror),
		"enemy": Vector4(enemy.x, enemy.y * mirror, enemy.z * mirror, enemy.w * mirror),
		"camera": Vector3(camera.x * mirror, camera.y, camera.z * mirror)}
