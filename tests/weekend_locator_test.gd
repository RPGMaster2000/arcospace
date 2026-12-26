extends SceneTree
const Feedback = preload("res://scripts/presentation/star_system/map_feedback.gd")
const Edge = preload("res://scripts/presentation/star_system/edge_contacts.gd")
var failures := 0
var checks := 0
func check(ok: bool, text: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(text)
func reference_slot(desired: Vector2, safe: Rect2, reserved: Array) -> Vector2:
	var best := Vector2.INF
	var cost := INF
	var candidates: Array[Vector2] = [desired.clamp(safe.position, safe.end)]
	for x in range(25):
		var px := lerpf(safe.position.x, safe.end.x, float(x) / 24.0)
		candidates.append(Vector2(px, safe.position.y))
		candidates.append(Vector2(px, safe.end.y))
	for y in range(17):
		var py := lerpf(safe.position.y, safe.end.y, float(y) / 16.0)
		candidates.append(Vector2(safe.position.x, py))
		candidates.append(Vector2(safe.end.x, py))
	for candidate in candidates:
		var footprint := Rect2(candidate - Vector2.ONE * Edge.RADIUS, Vector2.ONE * Edge.RADIUS * 2.0)
		if reserved.any(func(rect): return rect.intersects(footprint)): continue
		var distance := candidate.distance_squared_to(desired)
		if distance < cost:
			cost = distance
			best = candidate
	if best.is_finite(): return best
	for x in range(1, 24):
		for y in range(1, 16):
			var candidate := safe.position + safe.size * Vector2(float(x) / 24.0, float(y) / 16.0)
			var footprint := Rect2(candidate - Vector2.ONE * Edge.RADIUS, Vector2.ONE * Edge.RADIUS * 2.0)
			if reserved.any(func(rect): return rect.intersects(footprint)): continue
			var distance := candidate.distance_squared_to(desired)
			if distance < cost:
				cost = distance
				best = candidate
	return best


# Match the previous exhaustive perimeter allocator, including tie order and
# interior fallback. No rendering, input or layout changes are acceptable.
func verify_slot_equivalence() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 987632
	for i in range(360):
		var safe := Rect2(24,24, 1232.0 if i%2 == 0 else 1560.0,672)
		var desired := Vector2(rng.randf_range(-100.0, safe.end.x + 100.0), rng.randf_range(-100.0, safe.end.y + 100.0))
		var reserved: Array = []
		for j in range(i%22):
			reserved.append(Rect2(Vector2(rng.randf_range(safe.position.x-70.0,safe.end.x), rng.randf_range(safe.position.y-70.0,safe.end.y)), Vector2(rng.randf_range(25,240),rng.randf_range(25,190))))
		if i % 9 == 0:
			reserved.append(Rect2(safe.position-Vector2.ONE*30,Vector2(safe.size.x+60,80)))
			reserved.append(Rect2(Vector2(safe.position.x-30,safe.end.y-50),Vector2(safe.size.x+60,80)))
			reserved.append(Rect2(safe.position-Vector2.ONE*30,Vector2(80,safe.size.y+60)))
			reserved.append(Rect2(Vector2(safe.end.x-50,safe.position.y-30),Vector2(80,safe.size.y+60)))
		if i % 37 == 0: reserved.append(safe.grow(100))
		var expected := reference_slot(desired,safe,reserved)
		check(Edge.slot(desired,safe,reserved) == expected, "Optimized slot is exactly the original nearest legal candidate, fixture %d" % i)

func _initialize() -> void: call_deferred("run")
func run() -> void:
	verify_slot_equivalence()
	root.size = Vector2i(1280,720)
	var canvas := Control.new()
	canvas.size = Vector2(1280,720)
	root.add_child(canvas)
	var camera := Camera3D.new()
	root.add_child(camera)
	var ship := Node3D.new()
	ship.position = Vector3(3,0,-20)
	root.add_child(ship)
	var world := Node3D.new()
	root.add_child(world)
	var feedback := Feedback.new()
	feedback.canvas = canvas
	feedback.camera = camera
	feedback.ship = ship
	world.add_child(feedback)
	feedback._process(0.2)
	check(feedback.position == ship.position, "Locator follows actual ship position")
	var phase: float = feedback.locator_phase
	feedback._process(0.2)
	check(feedback.locator_phase != phase and feedback.identification.visible, "Stationary player locator pulses")
	feedback.update_direction(Vector2(1400,300))
	check(feedback.direction_arrow.visible and feedback.direction_arrow.position.x <= 1252, "Offscreen player receives safe edge indicator")
	check(feedback.direction_caption.text == "YOU", "Offscreen player has an explicit identity")
	check(Edge.name_alpha(Vector2(640,360), Vector2(1280,720)) == 1.0, "Central PoI name is opaque")
	check(Edge.name_alpha(Vector2(100,360), Vector2(1280,720)) == 0.0, "Outside central 40 percent PoI name is hidden")
	var fade := Edge.name_alpha(Vector2(416,360), Vector2(1280,720))
	check(fade > 0.0 and fade < 1.0, "PoI name feathers at the central boundary")
	check(Edge.name_alpha(Vector2(350,360), Vector2(1280,720)) == 0.0, "Old inner region no longer shows names")
	check(Edge.name_dwell(0.0, 1.0, 0.49) < 0.5 and Edge.name_dwell(0.49, 1.0, 0.02) == 0.5, "Names require half a second of continuous dwell")
	check(Edge.name_dwell(0.5, 0.0, 0.1) == 0.0, "Leaving the region resets dwell")
	var safe := Rect2(24,24,1232,672)
	var first := Edge.slot(Vector2(1256,360), safe, [])
	var second := Edge.slot(Vector2(1256,360), safe, [Rect2(first-Vector2(22,22),Vector2(44,44))])
	check(first.is_finite() and second.is_finite() and first.distance_to(second) >= 38.0, "Overlapping hostile bearings receive separate slots")
	feedback.update_direction(Vector2(1270,300))
	check(feedback.direction_arrow.visible, "Viewport boundary hysteresis avoids flicker")
	feedback.update_direction(Vector2(640,360))
	check(not feedback.direction_arrow.visible, "Visible ship hides offscreen arrow")
	feedback.suppressed = true
	feedback.update_direction(Vector2(-100,300))
	check(not feedback.direction_arrow.visible, "Scripted cinematic suppresses player arrow")
	feedback.suppressed = false
	for dimensions in [Vector2(960,540),Vector2(1920,1080),Vector2(1024,600)]:
		canvas.size = dimensions
		feedback.update_direction(Vector2(-100,300))
		check(feedback.direction_arrow.position.x >= feedback.arrow_margin.x and feedback.direction_arrow.position.y <= dimensions.y-feedback.arrow_margin.w, "Resized arrow clears existing action/status areas")
	check(feedback.direction_arrow.mouse_filter == Control.MOUSE_FILTER_IGNORE, "Locator never captures mouse or touch input")
	feedback.free()
	check(not is_instance_valid(feedback), "Locator cleanup completes")
	world.free()
	canvas.free()
	ship.free()
	camera.free()
	print("Weekend player locator: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
