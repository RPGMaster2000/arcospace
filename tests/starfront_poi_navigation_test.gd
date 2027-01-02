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

# Use the same native touch release path as Android, not a direct visit
# call that would bypass navigation and the broken zero-length projection.
func tap(at: Vector2) -> void:
	for pressed in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 0
		event.position = at
		event.pressed = pressed
		root.push_input(event, true)
		await process_frame


func until(condition: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + 5000
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await process_frame
	return condition.call()


func revisit_dossier() -> void:
	root.content_scale_size = Vector2i(1280, 720)
	root.size = Vector2i(1280, 720)
	var host = Host.instantiate()
	host.persistence_enabled = false
	host.play_system_intro = false
	host.rules = host.rules.duplicate(true)
	host.rules.debug_seed = 1042
	root.add_child(host)
	await create_timer(0.9).timeout
	var state: State = host.state
	var map = host.star_map
	quiet(state)
	map.sync_defense(state.defense_map_view())
	var poi := -1
	for key in state.defense.anchors:
		if state.encounter_at(key).kind == "poi" and not state.planet_occupied(key):
			poi = key
			break
	check(poi >= 0, "Generated system has an ordinary PoI to revisit")
	if poi < 0:
		host.queue_free()
		await process_frame
		return
	for index in [state.SERVICE_INDEX, poi]:
		# Begin a small real approach from a clear point beside the destination.
		# The subsequent revisit uses exactly the recorded arrival coordinates.
		var berth: Vector3 = map.objects[index].position + Vector3(map._orbit_radius(index), 0.15, 0)
		var origin := berth + Vector3.RIGHT * 0.1
		state.update_navigation_position(State.Defense.wire(origin))
		map.apply_navigation_position(origin)
		await create_timer(0.5).timeout
		var point: Vector2 = map.markers[index].get_global_rect().get_center()
		check(map.nearest_marker(point) == index and map._zoom_enabled(), "Destination marker is genuinely touch-selectable")
		await tap(point)
		var arrived := await until(func(): return host.phase == host.Phase.DESTINATION and host.selected_encounter == index)
		check(arrived and state.navigation_origin == index and not state.navigation.leg_active, "First tap commits normal arrival before allowing interaction")
		if not arrived:
			host.queue_free()
			await process_frame
			return
		var position: Vector3 = map.ship.position
		var snapshot: Dictionary = state.defense.snapshot()
		check(position.is_equal_approx(berth) and position != origin, "First visit actually travels to the berth")
		# Leave the dossier, without resolving any actions or moving the ship.
		check(host.return_button.is_visible_in_tree() and not host.return_button.disabled, "Real dossier exit is available")
		host.return_button.pressed.emit()
		check(await until(func(): return host.phase == host.Phase.OVERVIEW and map._zoom_enabled()), "Back returns to interactive chart")
		await process_frame
		point = map.markers[index].get_global_rect().get_center()
		check(map.nearest_marker(point) == index, "Same marker remains selectable from the same berth")
		await tap(point)
		arrived = await until(func(): return host.phase == host.Phase.DESTINATION and host.selected_encounter == index)
		check(arrived, "Retapping the same destination opens the dossier without moving away first")
		check(not map.traveling and not state.navigation.leg_active and state.travel_destination == -1 and state.navigation_origin == index,
			"Zero-length journey completes and releases navigation ownership")
		check(map.ship.position == position and State.Defense.point(state.navigation.position) == position and state.defense.snapshot() == snapshot,
			"Same-location revisit neither moves nor advances strategic time")
		check(not is_instance_valid(map.route_projection) or not map.route_projection.visible, "Zero-length revisit leaves no route overlay")
		if not arrived:
			host.queue_free()
			await process_frame
			return
		check(host.screen.allows_activation(), "Immediate revisit has active interaction controls")
		if index == state.SERVICE_INDEX:
			check(is_instance_valid(host.outpost_screen), "Trading outpost reopens its actual interactive service screen")
		else:
			var option: Button
			for button in host.approach_buttons:
				if not button.disabled:
					option = button
					break
			check(is_instance_valid(option), "Revisited ordinary PoI has an unlocked approach")
			if is_instance_valid(option):
				option.pressed.emit()
				check(host.confirmation.shade.visible, "Revisited PoI opens its actual confirmation without travelling")
				host.confirmation.dismiss()
		host.return_button.pressed.emit()
		await until(func(): return host.phase == host.Phase.OVERVIEW and map._zoom_enabled())
	# The projection owns its copy: clearing even a degenerate route must
	# not erase the authoritative path the caller is about to consume.
	var degenerate := PackedVector3Array([map.ship.position, map.ship.position])
	map._project_route(degenerate)
	check(degenerate.size() == 2, "Clearing a zero-distance ribbon preserves the caller's route")
	host.queue_free()
	await process_frame

func zero_distance_threat(missile: bool) -> void:
	var host = Host.instantiate()
	host.persistence_enabled = false
	host.play_system_intro = false
	host.rules = host.rules.duplicate(true)
	host.rules.debug_seed = 1042
	root.add_child(host)
	await create_timer(0.9).timeout
	var state: State = host.state
	var map = host.star_map
	var fleet = state.defense
	for post in fleet.invasion.planets.values():
		post.missile = 100.0
		post.fighter = 100.0
	var index: int
	var at: Vector3
	if missile:
		quiet(state)
		# Use a real strategic launch with a clear direct route; checkpoint the
		# player at the missile's live point between the planet and Homeworld.
		var launch: Vector3
		var found := false
		for post_index in fleet.invasion.planets:
			var candidate: Vector3 = fleet.anchors[int(post_index)]
			if fleet.navigation_path(candidate, fleet.home).size() == 2:
				launch = candidate
				found = true
				break
		check(found, "Generated system has an unobstructed missile route")
		if not found:
			host.queue_free()
			await process_frame
			return
		index = fleet.missiles.next_id
		fleet.missiles.launch_from(launch, fleet)
		var launched: Dictionary = fleet.missiles.active[index]
		launched.remaining *= 0.5
		at = fleet.missiles.position(launched, fleet.home)
	else:
		index = 0
		var unit: Dictionary = fleet.unit_for(index)
		at = unit.position
	state.update_navigation_position(State.Defense.wire(at))
	map.apply_navigation_position(at)
	if not missile:
		check(state.grant_pulse(State.Pulses.ION) and state.fire_pulse(State.Pulses.ION, index), "Real ion pulse immobilizes the selected fighter")
	map.sync_defense(state.defense_map_view())
	await create_timer(0.5).timeout
	check(fleet.intercept_point(index, at).distance_to(at) <= Routes.EPSILON, "Selected threat has an actual zero-length intercept path")
	check(not state.claim_exact_arrival_contact(index), "Coincident threats cannot open a contact without a selected navigation leg")
	var hull: int = state.hull
	var integrity: int = fleet.integrity
	var pressure: float = fleet.pressure
	var missiles_before: Dictionary = fleet.missiles.snapshot(fleet.home)
	var unit_positions: Array = fleet.units.map(func(unit): return unit.position)
	var pulses_before: Dictionary = fleet.pulses.snapshot()
	var point: Vector2 = map.markers[index].get_global_rect().get_center()
	check(map.nearest_marker(point) == index and map._zoom_enabled(), "Exact-contact threat marker is genuinely touch-selectable")
	await tap(point)
	var deadline := Time.get_ticks_msec() + 18000
	while host.phase != host.Phase.DESTINATION and Time.get_ticks_msec() < deadline:
		await process_frame
	check(host.phase == host.Phase.DESTINATION, "One zero-distance threat tap opens a real contact")
	check(not state.navigation.leg_active and state.travel_destination == -1 and state.navigation_origin == state.FREE_DESTINATION,
		"Exact contact settles authoritative navigation before presenting")
	check(State.Defense.point(state.navigation.position) == at and state.hull == hull
		and fleet.integrity == integrity and fleet.pressure == pressure
		and fleet.units.map(func(unit): return unit.position) == unit_positions and fleet.pulses.snapshot() == pulses_before,
		"Exact contact neither teleports the player nor advances time, enemies or active pulses")
	if missile:
		missiles_before.pending = index
		check(fleet.contact < 0 and fleet.missiles.snapshot(fleet.home) == missiles_before,
			"Missile selection claims the real pending missile without advancing it")
		check(host.selected_encounter == index and host.approach_buttons.size() == 3 and not host.approach_buttons[0].disabled,
			"The normal missile dossier offers Direct Interception")
	else:
		check(fleet.contact == index and fleet.contact_voluntary and state.can_withdraw_contact(index)
			and fleet.contact_bearing == null and fleet.contact_pursuit_bearing == null and fleet.missiles.snapshot(fleet.home) == missiles_before,
			"Exact hostile contact is voluntary with no invented movement bearing")
		check(is_instance_valid(host.engagement.panel), "The normal combat assessment opens at the same location")
	host.queue_free()
	await process_frame


func run() -> void:
	graph()
	movers()
	pursuit()
	var previous := Preferences.ui_motion()
	Preferences.set_ui_motion(1)
	await map_path()
	var previous_skip := Preferences.skip_cinematics()
	Preferences.set_skip_cinematics(true)
	Preferences.set_ui_motion(0)
	await revisit_dossier()
	await zero_distance_threat(false)
	await zero_distance_threat(true)
	Preferences.set_skip_cinematics(previous_skip)
	Preferences.set_ui_motion(previous)
	root.get_node("Music").play_track("", true)
	root.get_node("Sfx").stop_all()
	for frame in 4: await process_frame
	print("Starfront PoI navigation: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))
