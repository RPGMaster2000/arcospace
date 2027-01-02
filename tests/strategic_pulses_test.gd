extends SceneTree
const State = preload("res://scripts/expedition_state.gd")
const Rules = preload("res://encounters/expedition_rules.tres")
const Save = preload("res://scripts/persistence/expedition_save.gd")
const Details = preload("res://scripts/ui/system_details.gd")
const WindowWait = preload("res://tests/window_transition_wait.gd")
const P = State.Pulses
const CAPTURES := "res://.godot/testlogs/strategic-pulses"
var checks := 0
var failures := 0

func _initialize() -> void: call_deferred("run")
func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func fresh(seed_value: int) -> State:
	var state := State.new()
	state.start(0, Rules, seed_value, {}, State.SkillProgress.GRID)
	return state

func advance(state: State, seconds: float) -> Dictionary:
	var at := State.Defense.point(state.navigation.position)
	return state._advance_strategy(seconds, at, at, true)

func moving(state: State) -> Dictionary:
	for unit in state.defense.units:
		if state.defense.available(unit) and state.defense._base_speed(unit) > 0 and not unit.mothership: return unit
	return {}

func put_in_range(state: State, unit: Dictionary) -> void:
	# Use an actual strategic position from the generated scene, no change to the enemy.
	var at: Vector3 = unit.position.move_toward(state.defense.home, 4)
	state.navigation.checkpoint_position(State.Defense.wire(at))

func capture(name: String) -> void:
	if DisplayServer.get_name() == "headless": return
	await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png("%s/%s-%s.png" % [CAPTURES, RenderingServer.get_current_rendering_method(), name]) == OK, "Captured " + name)

func run() -> void:
	root.size = Vector2i(1608,720)
	DirAccess.make_dir_recursive_absolute(CAPTURES)
	var state := fresh(44)
	var fleet = state.defense
	var unit := moving(state)
	var index: int = unit.encounter
	var original: Vector3 = unit.position
	var base: float = fleet._base_speed(unit)
	check(not state.fire_pulse(P.ION, index), "Unowned pulse cannot fire")
	check(state.grant_pulse(P.ION) and state.grant_pulse(P.ION) and not state.grant_pulse(P.ION), "Exact inventory cap")
	check(state.grant_pulse(P.DISRUPTION), "Disruption stocked")
	check(not state.fire_pulse(P.ION, -1) and state.pulse_count(P.ION) == 2, "Invalid target preserves stock")
	state.navigation.checkpoint_position(State.Defense.wire(unit.position + Vector3.RIGHT * (P.ION_RANGE + 1)))
	check(not state.fire_pulse(P.ION, index) and state.pulse_count(P.ION) == 2, "Out-of-range target preserves stock")
	put_in_range(state, unit)
	var eta: float = fleet.route_seconds(unit)
	check(state.fire_pulse(P.ION, index), "Fire stored ion from legal location")
	check(state.pulse_count(P.ION) == 1 and not state.fire_pulse(P.ION, index), "Consume once and cannot stack same target")
	check(fleet._speed(unit) == 0.0 and is_equal_approx(fleet.route_seconds(unit), eta + P.ION_SECONDS), "Immobilization + exact forecast")
	check(Details.contact_arrival(state, unit).contains("Homeworld in"), "Immobilization keeps finite arrival forecast")
	check(state.fire_pulse(P.DISRUPTION) and is_equal_approx(fleet.pulses.slow, 12.0), "Independent global disruption")
	var original_save := Save.encode(state)
	var restored: State = Save.new().decode(JSON.parse_string(JSON.stringify(original_save)))
	check(restored != null, "Running pulses and inventory restore after JSON round trip")
	if restored != null:
		check(restored.pulse_count(P.ION) == 1 and restored.defense.pulses.snapshot() == fleet.pulses.snapshot(), "Existing durations and inventory survive Continue")
		var bad := original_save.duplicate(true)
		bad.pulse_inventory[P.ION] = 3
		check(Save.new().decode(bad) == null, "Reject excess inventory")
		bad = original_save.duplicate(true)
		bad.defense.pulses.ion[str(index)] = 100
		check(Save.new().decode(bad) == null, "Reject invalid ion lifetime")
		bad = original_save.duplicate(true)
		bad.defense.pulses.ion["-1"] = 1.0
		check(Save.new().decode(bad) == null, "Reject unknown target")
	if restored != null:
		advance(restored, 12.0)
	advance(state, 5)
	check(unit.position.is_equal_approx(original) and is_equal_approx(fleet.pulses.ion[str(index)], 5), "Frozen across strategic advancement")
	advance(state, 5)
	check(unit.position.is_equal_approx(original) and not fleet.pulses.ion.has(str(index)), "Ion expires exactly at ten seconds")
	check(is_equal_approx(fleet._speed(unit), base * 0.6), "Remaining global slow applies after ion ends")
	advance(state, 2)
	check(fleet.pulses.slow == 0.0 and is_equal_approx(fleet._speed(unit), base), "Disruption expires exactly at twelve seconds")
	check(unit.position.distance_to(original) > 0.01, "Motion resumes without wall-clock delay")
	if restored != null:
		check(restored.defense.unit_for(index).position.distance_to(unit.position) < 0.001 and restored.defense.pulses.snapshot() == fleet.pulses.snapshot(), "A single 12-second span matches sliced pulse advancement")
	var station := fresh(44)
	station.salvage = 50
	check(not station.purchase_pulse(P.ION, station.service_revision), "No remote purchase")
	station.navigation.checkpoint_position(State.Defense.wire(station.defense.anchors[State.SERVICE_INDEX]))
	station.navigation_origin = State.SERVICE_INDEX
	var rev := station.service_revision
	check(station.purchase_pulse(P.ION, rev) and station.salvage == 50 - P.PRICE[P.ION], "Purchase authoritative price and stock")
	check(not station.purchase_pulse(P.ION, rev), "Stale purchase confirmation cannot charge twice")
	check(station.purchase_pulse(P.DISRUPTION, station.service_revision), "Disruption station offer uses same transaction")
	var found := {}
	for seed_value in [1,2,3,4,5,7,9,13,31,42,44]:
		for kind in P.KINDS:
			if found.has(kind): continue
			var reward_state := fresh(seed_value)
			for i in reward_state.encounters.size():
				if reward_state.encounters[i].kind != "poi" or reward_state.planet_occupied(i): continue
				var approaches := reward_state.poi_approaches(i)
				var slot := approaches.find_custom(func(a): return a.get_meta("strategic_reward", {}).get("pulse", "") == kind)
				if slot < 0: continue
				reward_state.navigation.checkpoint_position(State.Defense.wire(reward_state.defense.anchors[i]))
				reward_state.navigation_origin = i
				reward_state.grant_pulse(kind)
				reward_state.grant_pulse(kind)
				check(not reward_state.resolve_approach(i, slot) and not reward_state.encounters[i].completed, "Full inventory must not consume POI")
				reward_state.pulse_inventory.clear()
				check(reward_state.resolve_approach(i, slot), "Pulse reward uses genuine POI transaction")
				check(reward_state.pulse_count(kind) == 1 and not reward_state.resolve_approach(i, slot), "Pulse reward cannot repeat")
				found[kind] = true
				break
	check(found.size() == 2, "Both reward types encountered on seeded maps")
	# Instantiate real map and target through the same authorizer as a marker tap.
	var ui_state := fresh(44)
	var ui_unit := moving(ui_state)
	put_in_range(ui_state, ui_unit)
	var host = load("res://scenes/expedition.tscn").instantiate()
	host.persistence_enabled = false
	host.play_system_intro = false
	host.resume_data = {"state":ui_state,"battle":{}}
	root.add_child(host)
	for frame in 5: await process_frame
	host._update_decoy_controls()
	var launcher: Button = host.screen.overview_hud.inventory_button
	check(launcher.is_visible_in_tree() and not launcher.disabled and launcher.tooltip_text == "Inventory (0)",
		"Empty inventory keeps the same enabled launcher")
	var before_inventory := Save.encode(ui_state)
	for pressed in [true, false]:
		var tap := InputEventScreenTouch.new()
		tap.index = 0
		tap.position = launcher.get_global_rect().get_center()
		tap.pressed = pressed
		root.push_input(tap, true)
		await process_frame
	check(host.decoy_confirmation.shade.visible, "Touch opens empty inventory")
	await process_frame
	check(launcher.is_visible_in_tree() and launcher.disabled, "Inventory modal keeps dock mounted but blocks a second activation")
	host.ion_button.pressed.emit()
	check(host.decoy_confirmation.initiate.disabled and host.decoy_confirmation.heading.text.contains("Out of stock."),
		"Empty inventory explains the item but cannot deploy it")
	host.decoy_confirmation.dismiss()
	await WindowWait.until_closed(host.decoy_confirmation.shade)
	check(Save.encode(ui_state) == before_inventory and not ui_state.navigation.leg_active,
		"Empty inventory touch and close do not mutate the run")
	ui_state.grant_pulse(P.ION)
	ui_state.grant_pulse(P.DISRUPTION)
	host._update_decoy_controls()
	check(launcher.tooltip_text == "Inventory (2)" and launcher.is_visible_in_tree(), "New stock updates the caption without replacing the launcher")
	host.screen.overview_hud.inventory_button.pressed.emit()
	check(host.ion_button.is_visible_in_tree() and host.disruption_button.is_visible_in_tree(), "Inventory shows stocked consumables")
	check(not host._map_input_allowed() and host.decoy_confirmation.initiate.disabled, "Opening inventory blocks travel without selecting an item")
	var inventory = host.decoy_confirmation
	var lessons = preload("res://scripts/tutorial/tutorial_lessons.gd")
	for pair in [["installation", host.turret_button], ["decoy", host.decoy_button]]:
		var item: Button = pair[1]
		item.pressed.emit()
		var instructions: String = lessons.CONTEXT[pair[0]][1]
		check(instructions.contains("Inventory") and instructions.contains(inventory.slots[item].caption)
			and instructions.contains(inventory.initiate.text),
			"Deployment lesson names the inventory item and its action: " + pair[0])
	var stored_ion := ui_state.pulse_count(P.ION)
	host.turret_button.pressed.emit()
	if ui_state.turret_inventory == 0:
		check(inventory.initiate.disabled and inventory.heading.text.contains("Out of stock."),
			"Empty item still explains its role but cannot be deployed")
	inventory.dismiss()
	check(ui_state.pulse_count(P.ION) == stored_ion and not ui_state.navigation.leg_active,
		"Closing the inventory consumes no item and starts no navigation")
	host.screen.overview_hud.inventory_button.pressed.emit()
	await create_timer(0.20).timeout
	await capture("inventory")
	host.ion_button.pressed.emit()
	check(inventory.shade.visible and inventory.heading.text.contains("10 strategic seconds") and not inventory.initiate.disabled,
		"Ion selection shows actual duration and enables targeting")
	await capture("inventory-selected")
	host.decoy_confirmation.initiate.pressed.emit()
	check(host.ion_targeting and is_instance_valid(host.ion_range_preview), "Ion targeting displays range")
	check(not host._authorize_map_destination(-1) and ui_state.pulse_count(P.ION) == 1, "Invalid marker does not move or consume")
	await capture("targeting")
	host.star_map.travel(int(ui_unit.encounter))
	check(ui_state.pulse_count(P.ION) == 0, "Valid marker fires instead of travel")
	check(not host.ion_targeting and not ui_state.navigation.leg_active, "Ion targeting exits cleanly and does not navigate")
	await capture("ion-fired")
	host.screen.overview_hud.inventory_button.pressed.emit()
	host.disruption_button.pressed.emit()
	check(host.decoy_confirmation.shade.visible, "Disruption opens activation confirmation")
	host.decoy_confirmation.initiate.pressed.emit()
	check(ui_state.pulse_count(P.DISRUPTION) == 0 and ui_state.defense.pulses.slow > 0, "Map disruption commits")
	await capture("disruption-fired")
	await process_frame
	check(launcher.is_visible_in_tree() and not launcher.disabled and launcher.tooltip_text == "Inventory (0)",
		"Consuming the last item keeps inventory accessible")
	host.screen.hide_for_battle()
	await process_frame
	check(not launcher.is_visible_in_tree() and launcher.get_parent() == host.screen.overview_hud,
		"Deliberate battle handoff unmounts and hides the launcher")
	host.queue_free()
	await process_frame
	# Exercise real outpost tiles and confirmation, not only model purchase.
	var station_ui = load("res://scenes/expedition.tscn").instantiate()
	station_ui.persistence_enabled = false
	station_ui.play_system_intro = false
	station_ui.resume_data = {"state":station,"battle":{}}
	root.add_child(station_ui)
	for frame in 5: await process_frame
	station_ui.show_outpost()
	for frame in 5: await process_frame
	check(station_ui.outpost_screen.pulse_offers.size() == 2, "Real outpost dossier lists both purchases")
	await capture("station")
	var before_buy := station.salvage
	station_ui.outpost_screen.select_pulse(P.ION)
	check(station_ui.outpost_screen.confirmation.shade.visible, "Actual station opens pulse confirmation")
	station_ui.outpost_screen.confirm_purchase()
	check(station.pulse_count(P.ION) == 2 and station.salvage == before_buy - P.PRICE[P.ION], "Actual purchase wires once to stored charge")
	station_ui.queue_free()
	await process_frame
	print("Strategic pulses: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
