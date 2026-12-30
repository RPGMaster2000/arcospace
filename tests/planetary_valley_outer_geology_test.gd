extends SceneTree

const Heightfield = preload("res://scripts/prototypes/valley_heightfield.gd")
const Themes = preload("res://scripts/prototypes/planetary_valley_themes.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func run() -> void:
	var field := Heightfield.new()
	field.detail.seed = 1999
	field.detail.frequency = .12
	field.phase = .7
	var signatures: Array[PackedFloat32Array] = []
	for biome in 6:
		field.theme_id = biome
		var signature := PackedFloat32Array()
		for z in [-70.0, -55.0, -40.0, 0.0, 40.0, 55.0, 70.0]:
			for x in [-50.0, -20.0, 10.0, 40.0]:
				var height: float = field._outer_geology(x, z)
				check(is_finite(height) and absf(height) <= 10.0, "Outer geology stays finite and bounded")
				signature.append(height)
		check(not signatures.has(signature), "Each biome has distinct outer landforms")
		signatures.append(signature)
		for i in signature.size():
			var z: float = [-70.0, -55.0, -40.0, 0.0, 40.0, 55.0, 70.0][i / 4]
			var x: float = [-50.0, -20.0, 10.0, 40.0][i % 4]
			check(is_equal_approx(signature[i], field._outer_geology(x, z)), "Landforms are deterministic")
	# A planned support outside the old |z| < 35 sculpting window must
	# still receive its exact pad, even on a high-relief seed.
	field.theme_id = 2
	field.terrain_profile = 2
	field.landscape = Themes.profile(2)
	field.clumps.seed = 433
	field.clumps.frequency = .07
	field.detail.seed = 1999
	field.samples = []
	for z in [-16.0, 0.0, 16.0]:
		field.samples.append(PackedVector3Array([Vector3(-70, 0, z), Vector3(70, 0, z)]))
	field._index_roads()
	for x in range(-80, 81, 8):
		for z in range(-80, 81, 8):
			var nearby: Array[Vector2] = field._nearby_roads(x, z)
			for lane in 3:
				var exact: Vector2 = field._route_nearest(x, z, lane, 20.0)
				check(nearby[lane].is_equal_approx(exact), "Road envelope preserves the exact nearby route query")
	check(is_zero_approx(field._landform_weight(0.0, 0.0)), "Landforms do not alter a route center")
	check(is_zero_approx(field._landform_weight(0.0, 7.0)), "Landforms leave the road shoulder intact")
	check(field._landform_weight(0.0, 28.0) > 0.0, "Landforms can reach the visible banks")
	field.foundations = [{"center": Vector3(0, 3, 40), "forward": Vector3.RIGHT, "dim": Vector2(8, 6)}]
	field.generate(42)
	for x in [-2.0, 0.0, 2.0]:
		for z in [38.0, 40.0, 42.0]:
			check(absf(field.height_at(x, z) - 3.0) < .001, "Outlying foundation core is level")
	print("Planetary Valley Outer Geology: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
