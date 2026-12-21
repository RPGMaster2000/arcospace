extends SceneTree

const Routes = preload("res://scripts/expedition/poi_navigation.gd")
const State = preload("res://scripts/expedition_state.gd")
const Rules = preload("res://encounters/expedition_rules.tres")
const Save = preload("res://scripts/persistence/expedition_save.gd")
const Preferences = preload("res://scripts/ui/menu_preferences.gd")
const Host = preload("res://scenes/expedition.tscn")
var checks := 0
var failures := 0

func _initialize() -> void: run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func safe(path: PackedVector3Array, obstacles: Array) -> bool:
	for i in range(1, path.size()):
		if not Routes.clear_segment(path[i - 1], path[i], obstacles, i == 1, i == path.size() - 1): return false
	return path.size() >= 2

func quiet(state: State) -> void:
	var fleet = state.defense
	for unit in fleet.units:
		if not unit.mothership and unit.status == "active":
			fleet.neutralize(unit.encounter, false)
			state.encounters[unit.encounter].completed = true
	for post in fleet.invasion.planets.values():
		post.missile = 100.0
		post.fighter = 100.0

func fresh() -> State:
	var state := State.new()
	state.start(0, Rules, 42, {}, State.SkillProgress.GRID)
	return state

func graph() -> void:
	var obstacles := [{"position": Vector3.ZERO, "radius": 3.0}, {"position": Vector3(5, 0, -2), "radius": 2.0}]
	var bounds := Rect2(-20, -20, 40, 40)
	var a := Vector3(-10, 0, 0)
	var b := Vector3(10, 0, 0)
	var direct := Routes.path(a, a + Vector3.FORWARD * 4, obstacles, bounds)
	check(direct.size() == 2, "Unobstructed travel stays direct")
	var detour := Routes.path(a, b, obstacles, bounds)
	check(detour.size() > 2 and safe(detour, obstacles), "Detour clears both collision disks")
	check(Routes.length(detour) > a.distance_to(b) and Routes.length(detour) < 23.0, "Detour adds only necessary distance")
	check(detour == Routes.path(a, b, obstacles, bounds), "Detour is deterministic")
	var arrival := Routes.path(a, Vector3.ZERO, obstacles, bounds)
	check(arrival[-1] == Vector3.ZERO, "Intended arrival can enter its destination")
	check(Routes.outside(Vector3.ZERO, obstacles, a).length() > 3.0, "Empty-space travel stops outside collision radius")

func movers() -> void:
	var state := fresh()
	quiet(state)
	var fleet = state.defense
	# A controlled route crossing a physical obstruction exercises the real
	# fleet clock, not a second movement simulation.
	fleet.home = Vector3(10, 0, 0)
	fleet._route_obstacles = [{"position": Vector3.ZERO, "radius": 3.0}]
	var mother: Dictionary = fleet.unit_for(fleet.mothership_index())
	mother.position = Vector3(-10, 0, 0)
	mother.route_origin = mother.position
	fleet.mothership_advancing = true
	var path: PackedVector3Array = fleet._unit_path(mother).duplicate()
	check(path.size() > 2 and safe(path, fleet.route_obstacles()), "Mothership plans a safe path around the PoI")
	var origin: Vector3 = mother.position
	var speed: float = fleet._speed(mother)
	var first_distance := origin.distance_to(path[1])
	var time := (first_distance + 0.3) / speed
	fleet.advance_time(time, fleet.start, fleet.start, true)
	check(mother.position.distance_to(path[1].move_toward(path[2], 0.3)) < 0.005, "Fleet clocks split exactly at the detour waypoint")
	check(fleet.integrity == 100, "Waypoint does not trigger an arrival attack")
	fleet.missiles.launch_from(origin, fleet)
	var missile: Dictionary = fleet.missiles.active.values()[0]
	var missile_path: PackedVector3Array = missile.path
	check(missile_path.size() > 2 and safe(missile_path, fleet.route_obstacles()), "Missiles use the same obstacle geometry")
	var missile_speed: float = fleet.missiles.speed(fleet.tuning, fleet.invasion)
	var distance := missile_path[0].distance_to(missile_path[1]) + 0.3
	fleet.advance_time(distance / missile_speed, fleet.start, fleet.start, true)
	check(fleet.missiles.position(missile, fleet.home).distance_to(missile_path[1].move_toward(missile_path[2], 0.3)) < 0.005, "Missile speed and event boundaries follow remaining route length")
	var saved := fresh()
	var saved_fleet = saved.defense
	var launch: Vector3 = -saved_fleet.home.normalized() * 12.0
	saved_fleet.missiles.launch_from(launch, saved_fleet)
	saved_fleet.missiles.advance(0.75, saved_fleet)
	var before: Dictionary = saved_fleet.missiles.snapshot(saved_fleet.home)
	var restored := Save.new().decode(JSON.parse_string(JSON.stringify(Save.encode(saved))), saved.rules)
	check(restored != null, "Save with a missile route reloads")
	if restored != null:
		var after: Dictionary = restored.defense.missiles.snapshot(restored.defense.home)
		check(before.active[0].path == after.active[0].path and before.active[0].path.size() > 2, "Saved missile keeps its detour")
		var legacy: Dictionary = JSON.parse_string(JSON.stringify(Save.encode(saved)))
		var record: Dictionary = legacy.defense.missiles.active[0]
		record.erase("path")
		var home: Vector3 = saved_fleet.home
		var old_position := launch.lerp(home, 0.3)
		record.position = State.Defense.wire(old_position)
		record.remaining = old_position.distance_to(home)
		var migrated := Save.new().decode(legacy, saved.rules)
		check(migrated != null, "Older straight-flight missile save migrates")
		if migrated != null:
			var migrated_fleet = migrated.defense
			var active: Dictionary = migrated_fleet.missiles.active.values()[0]
			check(active.has("path") and migrated_fleet.missiles.position(active, home).distance_to(old_position) < 0.001, "Migration keeps the saved missile position and plans from there")


func pursuit() -> void:
	var state := fresh()
	quiet(state)
	var fleet = state.defense
	fleet.home = Vector3(10, 0, 0)
	fleet._route_obstacles = [{"position": Vector3.ZERO, "radius": 3.0}]
	var attacker: Dictionary = fleet.unit_for(0)
	attacker.status = "active"
	state.encounters[0].completed = false
	attacker.position = Vector3(-10, 0, 0)
	attacker.route_origin = attacker.position
	var mother: Dictionary = fleet.unit_for(fleet.mothership_index())
	mother.position = Vector3(10, 0, 10)
	var player := Vector3(10, 0, -6)
	var target: Vector3 = fleet.intercept_point(0, player)
	var route: PackedVector3Array = fleet.player_path(player, target, 0)
	check(safe(fleet._unit_path(attacker), fleet.route_obstacles()), "Fighter follows a clear detour")
	check(safe(route, fleet.route_obstacles()), "Pursuit prediction accounts for the player's own detour")
	var contacted := false
	for i in range(1, route.size()):
		var duration: float = route[i - 1].distance_to(route[i]) * fleet.tuning.seconds_per_distance
		var events: Dictionary = fleet.advance_time(duration, route[i - 1], route[i])
		if events.contact == 0:
			contacted = true
			break
	check(contacted, "Swept pursuit intercepts the intended moving fighter on the planned route")
	var direct := PackedVector3Array([Vector3(-10, 0, 7), Vector3(10, 0, 7)])
	var fast: float = 1.5 / fleet.tuning.seconds_per_distance
	var direct_player := Vector3(-2, 0, 9)
	check(fleet._route_intercept(direct, fast, direct_player).is_equal_approx(fleet._intercept(direct[0], direct[1], fast, direct_player)), "Unobstructed faster target preserves the original exact intercept")

func map_path() -> void:
	root.size = Vector2i(1280, 720)
	var host = Host.instantiate()
	host.persistence_enabled = false
	host.play_system_intro = false
	host.rules = host.rules.duplicate(true)
	host.rules.debug_seed = 1042
	root.add_child(host)
	for i in 8: await process_frame
	var state: State = host.state
	var map = host.star_map
	quiet(state)
	map.sync_defense(state.defense_map_view())
	var obstacles: Array = state.defense.route_obstacles()
	var from := Vector3.ZERO
	var to := Vector3.ZERO
	var candidates := obstacles.slice(2).filter(func(obstacle): return float(obstacle.radius) >= 1.5)
	candidates.sort_custom(func(a, b): return a.position.distance_squared_to(state.defense.home) > b.position.distance_squared_to(state.defense.home))
	for obstacle in candidates:
		for axis in [Vector3.RIGHT, Vector3.FORWARD]:
			var a: Vector3 = obstacle.position + axis * (float(obstacle.radius) + 4.5)
			var b: Vector3 = obstacle.position - axis * (float(obstacle.radius) + 4.5)
			if not Routes.clear_segment(a, a, obstacles) or not Routes.clear_segment(b, b, obstacles): continue
			from = a
			to = b
			break
		if from != to: break
	check(from != to, "Generated system has an accessible PoI detour fixture")
	if from == to:
		host.queue_free()
		return
	map.apply_navigation_position(from)
	state.navigation.checkpoint_position(State.Defense.wire(from))
	var expected: PackedVector3Array = state.defense.player_path(from, to, -3)
	map.travel_to_position(to)
	check(map.traveling and expected.size() > 2, "Normal Starfront free travel starts immediately on a detour")
	if not is_instance_valid(map.route_projection):
		check(false, "Travel constructs the route projection")
		host.queue_free()
		return
	var route = map.route_projection
	check(route.visible and route.points == expected, "Projected points are exactly the movement path")
	check(route.destination_orb.is_visible_in_tree() and route.destination_orb.position.is_equal_approx(to + Vector3.UP * 0.15),
		"Destination orb marks the planned endpoint")
	check(is_equal_approx(route.revealed, route.distance), "Normal motion shows the full route immediately")
	var previous := from
	var clear := true
	var deadline := Time.get_ticks_msec() + 18000
	while map.traveling and Time.get_ticks_msec() < deadline:
		await process_frame
		var point: Vector3 = map.ship.position
		clear = clear and Routes.clear_segment(previous, point, obstacles)
		previous = point
		if map.ship.position.distance_to(from) > 0.0: break
	check(clear and map.ship.position.distance_to(from) > 0.0, "Movement begins immediately, without crossing the PoI")
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		DirAccess.make_dir_recursive_absolute("res://.godot/testlogs/poi-navigation")
		root.get_texture().get_image().save_webp("res://.godot/testlogs/poi-navigation/route.webp")
	var at: Vector3 = map.ship.position
	Preferences.set_ui_motion(0)
	map.travel_to_position(from)
	check(route.visible and route.points[0].distance_to(at) < 0.001 and route.points[-1].distance_to(from) < 0.001, "Redirect replaces the projected route from the live ship position")
	check(is_equal_approx(route.revealed, route.distance), "Reduced Motion shows the full replacement route immediately")
	check(is_zero_approx(float(route.material.get_shader_parameter("motion"))), "Reduced Motion disables the directional pulse")
	check(route.destination_orb.position.is_equal_approx(from + Vector3.UP * 0.15),
		"Destination orb moves to the replacement endpoint with Reduced Motion")
	deadline = Time.get_ticks_msec() + 18000
	while map.traveling and Time.get_ticks_msec() < deadline: await process_frame
	check(not map.traveling and not route.visible and not route.destination_orb.is_visible_in_tree()
		and map.ship.position.distance_to(from) < 0.001, "Arrival clears the route and orb and settles at the intended position")
	# A slow frame can cross a tween waypoint. A chord between two rendered
	# samples is not the path the ship took. Observe the actual tween boundaries.
	var boundaries: Array[Vector3] = [from]
	map.travel_boundary.connect(func(): boundaries.append(map.ship.position))
	map.travel_to_position(to)
	var final_path: PackedVector3Array = route.points.duplicate()
	var samples_clear := true
	deadline = Time.get_ticks_msec() + 18000
	while map.traveling and Time.get_ticks_msec() < deadline:
		await process_frame
		var point: Vector3 = map.ship.position
		samples_clear = samples_clear and Routes.clear_segment(point, point, obstacles)
	check(not map.traveling and map.ship.position.distance_to(to) < 0.001, "Complete normal travel arrives at its destination")
	var boundaries_clear := boundaries.size() > 2 and boundaries[-1].distance_to(to) < 0.001
	for i in range(1, boundaries.size()):
		boundaries_clear = boundaries_clear and Routes.clear_segment(boundaries[i - 1], boundaries[i], obstacles)
	var waypoint := 1
	for point in boundaries:
		if waypoint < final_path.size() and point.distance_to(final_path[waypoint]) < 0.001:
			waypoint += 1
	check(samples_clear and boundaries_clear and final_path.size() > 2 and waypoint == final_path.size(), "Normal travel stays clear and visits every detour waypoint in order")
	check(not route.visible and State.Defense.point(state.navigation.position).distance_to(to) < 0.001, "The authoritative navigation checkpoint settles at the projected destination")
	map.cancel_presentation()
	host.queue_free()
	await process_frame

func run() -> void:
	graph()
	movers()
	pursuit()
	var previous := Preferences.ui_motion()
	Preferences.set_ui_motion(1)
	await map_path()
	Preferences.set_ui_motion(previous)
	root.get_node("Music").play_track("", true)
	root.get_node("Sfx").stop_all()
	for frame in 4: await process_frame
	print("Starfront PoI navigation: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))
