extends SceneTree

const Host = preload("res://scenes/expedition.tscn")
const State = preload("res://scripts/expedition_state.gd")
const Preferences = preload("res://scripts/ui/menu_preferences.gd")
const SERVICE := State.SERVICE_INDEX
var failures := 0
var checks := 0
var _host: Node


func _initialize() -> void:
	run.call_deferred()


func check(condition: bool, message: String) -> void:
	checks += 1
	if condition: return
	failures += 1
	push_error(message)


func dock() -> bool:
	var map = _host.star_map
	var position: Vector3 = map.objects[SERVICE].position + Vector3(3.0, 0.0, 0.0)
	_host.state.navigation.checkpoint_position([position.x, position.y, position.z])
	map.apply_navigation_position(position)
	map.travel(SERVICE)
	var deadline := Time.get_ticks_msec() + 18000
	while _host.phase == _host.Phase.TRAVELING and Time.get_ticks_msec() < deadline:
		await process_frame
	var arrived: bool = _host.state.navigation_origin == SERVICE and is_instance_valid(_host.outpost_screen)
	check(arrived, "The real map journey opens Trading Outpost")
	return arrived


func capture(label: String) -> void:
	var args := OS.get_cmdline_user_args()
	if DisplayServer.get_name() == "headless" or args.is_empty(): return
	await RenderingServer.frame_post_draw
	var filename := "/dev/shm/arco-port-%s-%s-%s.png" % [args[0], RenderingServer.get_current_rendering_method(), label]
	check(root.get_texture().get_image().save_png(filename) == OK, "Native landscape capture saved")


func run() -> void:
	root.size = Vector2i(960, 432)
	var saved_motion := Preferences.ui_motion()
	var saved_skip := Preferences.skip_cinematics()
	var saved_time := Preferences.strategic_time_overview()
	Preferences.set_ui_motion(1)
	Preferences.set_skip_cinematics(false)
	Preferences.set_strategic_time_overview(false)
	var rules: Resource = preload("res://encounters/expedition_rules.tres").duplicate(true)
	rules.log_rolls = false
	var args := OS.get_cmdline_user_args()
	var historical := "--historical" in args
	if historical: rules.starfront_rules = null
	var progression := State.SkillProgress.LEGACY if historical or "--legacy" in args else State.SkillProgress.GRID
	var state := State.new()
	state.start(0, rules, 1042, {}, progression)
	state.service = {"kind": "service", "poi": rules.trading_outpost, "title": "Trading Outpost", "completed": false}
	state.hull -= 8
	state.salvage = 12
	_host = Host.instantiate()
	_host.persistence_enabled = false
	_host.play_system_intro = false
	_host.resume_data = {"state": state, "battle": {}}
	root.add_child(_host)
	for frame in 8: await process_frame
	_host._inspect_marker(SERVICE)
	var inspection_offer = _host.outpost_screen.turret_offer
	var initial_salvage: int = state.salvage
	var initial_revision: int = state.service_revision
	check(is_instance_valid(inspection_offer) and inspection_offer.disabled, "Remote inspection disables turret purchase")
	inspection_offer.pressed.emit()
	_host._purchase_station_turret(initial_revision, _host.outpost_screen)
	check(state.salvage == initial_salvage and state.turret_inventory == 0, "Remote inspection may not spend or store stock")
	check(_host.inspecting and not is_instance_valid(_host.screen.port_visit),
		"Station inspection keeps its normal map view")
	check(_host.header.encounter_caption.is_empty(), "Inspection keeps its original header")
	_host._dismiss_inspection()
	if await dock():
		await verify_visit(state)
	_host.free()
	Preferences.set_ui_motion(saved_motion)
	Preferences.set_skip_cinematics(saved_skip)
	Preferences.set_strategic_time_overview(saved_time)
	await process_frame
	print("Starfront port: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func verify_visit(state: Resource) -> void:
	var port: Control = _host.screen.port_visit
	check(is_instance_valid(port), "A real visit mounts the port exterior")
	if not is_instance_valid(port): return
	check(_host.screen.allows_activation() and not _host.outpost_screen.buttons[0].disabled,
		"Repair is available on the first interactive frame")
	check(_host.star_map.viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED,
		"The live map is parked while the bounded port renders")
	await capture("arrival")
	for frame in 4: await process_frame
	var repair = _host.outpost_screen.buttons[0]
	check(_host.outpost_screen.action_scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_RESERVE,
		"Docked service scroll reserves its gutter to keep wrap width stable across revisits and motion settings")
	check(_host.return_button.text == "Leave" and _host.return_button.size.y >= 48
		and _host.header.encounter_caption == "DOCKED AT STATION" and not _host.header.image.visible,
		"The live trade visit uses a labeled, banner-free encounter header")
	check(is_instance_valid(repair.encounter_price) and repair.encounter_price.text == "%d Salvage / Hull" % state.station_hull_unit_cost()
		and repair.details.text.begins_with("Hull ")
		and repair.encounter_terms.text == ("Immediate" if state.defense.invasion != null else ""),
		"Repair separates unit price, condition and timing")
	var pose: Transform3D = port.traffic[0].transform
	var trade_bounds: Rect2 = _host.screen.sidebar.get_global_rect()
	await create_timer(1.0).timeout
	check(port.traffic.size() == 3 and port.traffic[0].transform != pose,
		"Three decorative ships are visible on their timed routes")
	check(_host.screen.sidebar.get_global_rect().is_equal_approx(trade_bounds),
		"Moving traffic leaves the trade panel still")
	check(port.picture.get_global_rect().end.x <= _host.screen.sidebar.get_global_rect().position.x + 1.0,
		"The exterior and trade hit targets occupy separate areas")
	check(port.port_view.size == Vector2i(768, 432) and port.get_children().any(func(node): return node is SubViewport and node.size == Vector2i(384, 216))
		and port.picture.texture_filter == CanvasItem.TEXTURE_FILTER_LINEAR,
		"The port has a sharper foreground and retains its bounded soft background")
	# The two dock ends should spread farther apart than at the old 33-degree FOV,
	# while staying inside the image. Traffic may naturally travel out of frame.
	var dock_camera: Camera3D = port.port_view.get_camera_3d()
	var near_dock := Vector3(2.65, 0.06, 0.06)
	var far_dock := Vector3(-2.27, 0.29, -1.10)
	var near_point := dock_camera.unproject_position(near_dock)
	var far_point := dock_camera.unproject_position(far_dock)
	var actual_span := absf(near_point.x - far_point.x)
	var actual_fov := dock_camera.fov
	dock_camera.fov = 33.0
	var old_span := absf(dock_camera.unproject_position(near_dock).x - dock_camera.unproject_position(far_dock).x)
	dock_camera.fov = actual_fov
	var field := Rect2(Vector2.ZERO, Vector2(port.port_view.size)).grow(-12.0)
	check(actual_span > old_span * 1.15 and field.has_point(near_point) and field.has_point(far_point),
		"The station fills more of the view without clipping the dock ends")
	await capture("settled")
	_host.return_button.pressed.emit()
	check_live_map()
	await wait_for_departure(port)

	if not await dock(): return
	port = _host.screen.port_visit
	var camera: Camera3D = port.port_view.get_camera_3d()
	var repeat_pose := camera.transform
	await process_frame
	check(camera.transform == repeat_pose, "Repeat arrival crossfades with a still camera")
	var back := InputEventAction.new()
	back.action = "ui_cancel"
	back.pressed = true
	root.push_input(back, true)
	check_live_map()
	await wait_for_departure(port)

	if not await dock(): return
	port = _host.screen.port_visit
	var outpost = _host.outpost_screen
	var balance: int = state.salvage
	var hull: int = state.hull
	var revision: int = state.service_revision
	var cost: int = state.service_cost(0, 2)
	outpost.buttons[0].pressed.emit()
	check(outpost.confirmation.shade.visible and outpost.confirm_button.disabled,
		"Selecting repair during arrival shows confirmation with zero quantity locked")
	outpost.selector.value = 2
	check(not outpost.confirm_button.disabled and outpost.note.text.contains(str(cost)),
		"Repair quantity previews the authoritative price")
	Preferences.set_strategic_time_overview(true)
	outpost.confirm_button.pressed.emit()
	outpost.confirm_button.pressed.emit()
	if state.defense.invasion == null:
		check(_host.strategic_overview.active and _host.star_map.visible and not port.visible,
			"Paid service still presents its strategic clock on the live map")
		_host.strategic_overview.finish_immediately()
		await process_frame
	Preferences.set_strategic_time_overview(false)
	check(state.hull == hull + 2 and state.salvage == balance - cost and state.service_revision == revision + 1,
		"Repair applies and charges exactly once")
	check(_host.screen.port_visit == port, "Refreshing trade keeps the same port instead of replaying arrival")
	state.salvage = 0
	_host.show_outpost()
	outpost = _host.outpost_screen
	check(outpost.buttons[0].disabled and is_instance_valid(outpost.buttons[0].encounter_terms)
		and outpost.buttons[0].encounter_terms.text == "Requires %d more Salvage" % state.service_cost(0),
		"An unaffordable repair shows the lock reason")
	outpost.buttons[0].pressed.emit()
	outpost.confirm_button.pressed.emit()
	check(state.hull == hull + 2 and state.salvage == 0 and state.service_revision == revision + 1
		and not outpost.confirmation.shade.visible, "Unaffordable input leaves the transaction unchanged")
	root.size = Vector2i(686, 384)
	for frame in 12: await process_frame
	var compact_bounds := root.get_visible_rect().grow(1)
	var leave_bounds: Rect2 = _host.return_button.get_global_rect()
	var sidebar_bounds: Rect2 = _host.screen.sidebar.get_global_rect()
	check(compact_bounds.encloses(leave_bounds) and sidebar_bounds.end.x <= compact_bounds.end.x,
		"Trade and Leave stay inside the compact viewport (%s, %s, %s)" % [compact_bounds, leave_bounds, sidebar_bounds])
	var price_bounds: Rect2 = outpost.buttons[0].encounter_price.get_global_rect()
	var name_bounds: Rect2 = outpost.buttons[0].heading.get_global_rect()
	check(leave_bounds.position.x >= _host.header.title.get_global_rect().end.x
		and price_bounds.position.x >= name_bounds.end.x and price_bounds.end.x <= sidebar_bounds.end.x,
		"Leave and price columns stay clear of headings in the compact viewport")
	await capture("compact")
	_host.return_button.pressed.emit()
	await wait_for_departure(port)

	# Actual docked purchase uses a confirmation, retains the station view, then exposes deployment on exit.
	state.salvage = state.defense.tuning.turret_salvage_cost
	root.size = Vector2i(1280,720)
	Preferences.set_ui_motion(0)
	if not await dock(): return
	port = _host.screen.port_visit
	outpost = _host.outpost_screen
	var turret_cost: int = state.defense.tuning.turret_salvage_cost
	var turret_revision: int = state.service_revision
	var offer = outpost.turret_offer
	check(is_instance_valid(offer) and not offer.disabled and offer.encounter_price.text == str(turret_cost)
		and offer.encounter_price.accessibility_name == "%d Salvage" % turret_cost
		and offer.encounter_price.get_parent().get_children().any(func(child): return child.get("kind") == "salvage"),
		"Docked station offers the exact turret price with its salvage icon and accessible unit")
	await capture("turret-offer")
	offer.pressed.emit()
	check(outpost.confirmation.shade.visible and not outpost.confirm_button.disabled and state.salvage == turret_cost,
		"Turret selection opens exact quote before spending")
	await capture("turret-confirm")
	outpost.cancel_selection()
	check(state.turret_inventory == 0 and state.salvage == turret_cost, "Cancel is free")
	offer.pressed.emit()
	outpost.confirm_button.pressed.emit()
	outpost.confirm_button.pressed.emit()
	check(state.turret_inventory == 1 and state.salvage == 0 and state.service_revision == turret_revision + 1 and state.defense.turrets.is_empty(),
		"Confirmed turret purchase charges once and stores, rather than deploying")
	check(_host.screen.port_visit == port and _host.outpost_screen.turret_offer.disabled,
		"Purchase refresh retains station view and disables unaffordable quote")
	_host._purchase_station_turret(turret_revision, outpost)
	check(state.turret_inventory == 1, "Stale station source cannot duplicate a purchase")
	_host.return_button.pressed.emit()
	await wait_for_departure(port)
	_host._purchase_station_turret(state.service_revision, _host.outpost_screen)
	_host.screen.overview_hud.inventory_button.pressed.emit()
	check(state.turret_inventory == 1 and _host.turret_button.is_visible_in_tree(),
		"Map purchase is absent; stored turret is ready to deploy")
	_host.decoy_confirmation.dismiss()

	for settings in [[0, false], [1, true]]:
		Preferences.set_ui_motion(settings[0])
		Preferences.set_skip_cinematics(settings[1])
		if not await dock(): return
		port = _host.screen.port_visit
		var still_pose: Transform3D = port.traffic[0].transform
		await process_frame
		check(port.traffic[0].transform == still_pose and _host.screen.allows_activation()
			and port.port_view.render_target_update_mode != SubViewport.UPDATE_ALWAYS,
			"Either accessibility setting presents still traffic and usable trade")
		_host.return_button.pressed.emit()
		check_live_map()
		await wait_for_departure(port)


func check_live_map() -> void:
	check(_host.view_kind == "system" and _host.star_map.interactive
		and _host.star_map.viewport.render_target_update_mode == SubViewport.UPDATE_ALWAYS,
		"Leave immediately restores the interactive live map")
	check(_host.header.encounter_caption.is_empty(), "Leaving clears the encounter styling")


func wait_for_departure(port: Control) -> void:
	var deadline := Time.get_ticks_msec() + 3000
	while is_instance_valid(port) and Time.get_ticks_msec() < deadline:
		await process_frame
	check(not is_instance_valid(port), "The exterior and decorative traffic are freed after leaving")
