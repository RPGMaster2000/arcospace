extends SceneTree
const State = preload("res://scripts/expedition_state.gd")
const Rules = preload("res://encounters/expedition_rules.tres")
const Env = preload("res://scripts/expedition/battle_environment.gd")
const Host = preload("res://scenes/expedition.tscn")
const Assault = preload("res://scenes/prototypes/planetary_assault.tscn")
const Options = preload("res://scripts/prototypes/planetary_valley_launch_options.gd")
const Budget = preload("res://scripts/presentation/opening/build_budget.gd")
var failures := 0
var checks := 0

func _initialize() -> void: run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func ground(staged: bool) -> Control:
	var scene = Assault.instantiate()
	scene.staged = staged
	scene.assault_seed = 44
	scene.environment_index = 9
	scene.valley_shadow_override = Options.Shadows.BAKED
	scene.valley_quality = load("res://resources/planetary_valley_mobile.tres")
	root.add_child(scene)
	return scene

func run() -> void:
	var ticket := Budget.new(root)
	var newer := Budget.new(root)
	check(not ticket.current() and newer.current(), "A new ticket invalidates the old build")
	var canceled = ground(true)
	canceled.prepare_covered()
	check(Budget._busy and canceled.staged, "Terrain computation yields while the cover owns input")
	canceled.queue_free()
	await process_frame
	while Budget._busy: await process_frame
	check(not is_instance_valid(canceled), "A detached computation cannot retain the old assault")
	var staged = ground(true)
	var start := Engine.get_process_frames()
	await staged.prepare_covered()
	check(not staged.staged and Engine.get_process_frames() > start, "Construction crosses frame boundaries")
	var heights: PackedFloat32Array = staged.terrain.valley.height_grid
	var mask: PackedByteArray = staged.daylight_controller.baked_result.image.get_data()
	var poses: PackedVector3Array = staged.terrain.curves[0].get_baked_points()
	staged.free()
	var direct = ground(false)
	check(heights == direct.terrain.valley.height_grid and poses == direct.terrain.curves[0].get_baked_points(),
		"Worker preserves every graded height and route sample")
	check(mask == direct.daylight_controller.baked_result.image.get_data(), "Baked mask pixels are identical")
	direct.free()
	for value in [42, 1042, 1300285865354961780]:
		var state := State.new()
		state.start(checks % 3, Rules, value, {}, State.SkillProgress.GRID)
		var locations := [[], state.navigation.position]
		for item in state.environmental_instances: locations.append(item.position)
		for point in locations:
			for overlap in [false, true]:
				for legacy in [0, 3]:
					var receipt := Env.evaluate(state, point, state.environmental_instances, 0, legacy, overlap)
					check(Env.preview_id(point, state.environmental_instances, legacy, overlap) == Env.modifier_id(receipt),
						"Live preview agrees with the frozen battle receipt")
		var host = Host.instantiate()
		host.staged = true
		host.play_system_intro = false
		host.persistence_enabled = false
		host.resume_data = {"state":state}
		root.add_child(host)
		if value == 42:
			host.prepare_covered()
			host.queue_free()
			await process_frame
			check(not is_instance_valid(host), "Cancelled map retires before publication")
			continue
		await host.prepare_covered()
		await host.prepare_map_reveal()
		check(not host.staged and host.star_map.ship.is_inside_tree() and host.star_map.chart_labels.labels.size() > 0,
			"The chart has its ship and projected labels before reveal")
		host.queue_free()
		await process_frame
	var restored := State.new()
	restored.start(0, Rules, 42, {}, State.SkillProgress.GRID)
	var target := int(restored.defense.invasion.planets.keys()[0])
	restored.update_navigation_position(State.Defense.wire(restored.defense.anchors[target]))
	restored.arrive_destination(target)
	var checkpoint := {"index": target, "seed": restored.planetary_post(target).seed, "planetary": true}
	var resumed = Host.instantiate()
	resumed.staged = true
	resumed.persistence_enabled = false
	resumed.resume_data = {"state": restored, "battle": checkpoint}
	root.add_child(resumed)
	await resumed.prepare_covered()
	check(is_instance_valid(resumed.ground_assault) and resumed.ground_marker == checkpoint
		and resumed.phase == resumed.Phase.BATTLE and not resumed.ground_assault.staged,
		"Continue publishes the complete assault with the same battle checkpoint")
	resumed.queue_free()
	await process_frame
	print("Covered build: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))
