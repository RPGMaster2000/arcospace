extends SceneTree

const Preferences = preload("res://scripts/ui/menu_preferences.gd")

var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if ok: return
	failures += 1
	push_error(message)

func run() -> void:
	var motion := Preferences.ui_motion()
	var skip := Preferences.skip_cinematics()
	for intentional in [true, false]:
		Preferences.set_ui_motion(1 if intentional else 0)
		Preferences.set_skip_cinematics(not intentional)
		await contact(intentional)
	Preferences.set_ui_motion(motion)
	Preferences.set_skip_cinematics(skip)
	print("Starfront assessment: %d failures" % failures)
	quit(int(failures > 0))

func contact(intentional: bool) -> void:
	root.size = Vector2i(800, 450) if intentional else Vector2i(1536, 717)
	var host = preload("res://scenes/expedition.tscn").instantiate()
	host.persistence_enabled = false
	host.play_system_intro = false
	host.rules = host.rules.duplicate(true)
	host.rules.debug_seed = 1042
	host.rules.log_rolls = false
	root.add_child(host)
	for frame in 8: await process_frame
	var map = host.star_map
	var state = host.state
	var unit: Dictionary = state.defense.unit_for(0)
	var enemy: Vector3 = unit.position
	var start := enemy + Vector3(1.0, 0, 0)
	state.navigation.checkpoint_position([start.x, start.y, start.z])
	map.apply_navigation_position(start)
	if intentional: map.travel(0)
	else: map.travel_to_position(start + Vector3(4, 0, 1))
	var deadline := Time.get_ticks_msec() + 12000
	while host.phase == host.Phase.TRAVELING and Time.get_ticks_msec() < deadline:
		await process_frame
	var summary: Control = host.screen.contact_summary
	check(is_instance_valid(summary) and state.defense.contact == 0, "Swept travel opens the real contact assessment")
	if not is_instance_valid(summary):
		host.queue_free()
		await process_frame
		return
	var context: Label = summary.get_node("ContactContext")
	check(context.text.contains("CONTACT YOU SELECTED" if intentional else "INTERCEPTED IN TRANSIT"), "Contact reports how travel began")
	check(context.text.contains("STRATEGIC TIME PAUSED") and not state.navigation.leg_active, "Clock reports the settled travel leg")
	check(not host.return_button.visible and host.screen.allows_activation(), "Locked combat opens with live controls and no departure action")
	var pressure: float = state.defense.pressure
	for frame in 8: await process_frame
	var pane: Rect2 = host.screen.model_space.get_global_rect()
	var projection := preload("res://scripts/ui/holographic/spatial_anchor.gd")
	check(pane.has_point(projection.project_world(map.camera, map.ship.global_position, map.get_global_rect()))
		and pane.has_point(projection.project_world(map.camera, map.tactical_enemy.global_position, map.get_global_rect())), "Both ship centers fit in the scenery pane")
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var folder := "res://.godot/testlogs"
		DirAccess.make_dir_recursive_absolute(folder)
		root.get_texture().get_image().save_webp("%s/contact-%s.webp" % [folder, "compact" if intentional else "wide"])
	var intel: Button = host.screen.sidebar.get_node("ContactIntel")
	var entry: Button = host.screen.sidebar.get_node("CombatEntry")
	var entry_position := entry.global_position
	intel.button_pressed = true
	await process_frame
	check(host.screen.contact_intel.is_visible_in_tree() and entry.global_position.is_equal_approx(entry_position),
		"Intel opens without moving the combat action")
	check(state.defense.pressure == pressure, "Reading intel leaves strategic time paused")
	if not intentional:
		host.show_system()
		check(host.screen.contact_summary.get_node("ContactContext").text.contains("CONTACT LOCKED"),
			"Reopening a committed contact gives an honest origin label")
		entry = host.screen.sidebar.get_node("CombatEntry")
	for frame in 6: await process_frame
	var tap_at := entry.get_global_rect().get_center()
	for pressed in [true, false]:
		var tap := InputEventScreenTouch.new()
		tap.position = tap_at
		tap.pressed = pressed
		root.push_input(tap, true)
	check(host.phase == host.Phase.BATTLE_ENTRY, "First tap reaches the existing battle handoff")
	host.queue_free()
	await process_frame
