extends SceneTree
const WindowWait = preload("res://tests/window_transition_wait.gd")
const Holo = preload("res://scripts/ui/holographic/skin.gd")
const Save = preload("res://scripts/persistence/expedition_save.gd")
var checks := 0
var failures := 0
func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
func settle() -> void:
	for frame in range(6): await process_frame
func activate(control: Control, touch: bool) -> void:
	for pressed in [true,false]:
		var event: InputEvent = InputEventScreenTouch.new() if touch else InputEventMouseButton.new()
		if event is InputEventMouseButton: event.button_index = MOUSE_BUTTON_LEFT
		else: event.index = 0
		event.position = control.get_global_rect().get_center()
		event.pressed = pressed
		root.push_input(event,true)
		await process_frame
	await settle()
func capture(label: String) -> void:
	if DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("res://.godot/testlogs/status-layout")
	root.get_texture().get_image().save_webp("res://.godot/testlogs/status-layout/%s-%s.webp" % [RenderingServer.get_current_rendering_method(),label])
func _initialize() -> void: call_deferred("run")
func run() -> void:
	var host = load("res://scenes/expedition.tscn").instantiate()
	host.persistence_enabled = false
	host.play_system_intro = false
	host.rules = host.rules.duplicate(true)
	host.rules.starfront_rules = null # Historical pressure HUD fixture.
	host.rules.game_mode = "defense"
	host.rules.debug_seed = 42
	root.add_child(host)
	await settle()
	var hud = host.screen.overview_hud
	check(hud.inventory_button.get_parent() == hud.utilities and hud.inventory_button.is_visible_in_tree(), "Defense overview mounts the inventory in the command dock")
	# Travel publishes repeated status snapshots even when the visible
	# objectives have not changed. The dock must not relayout on every sample.
	var layouts := [0]
	var count_layout := func(): layouts[0] += 1
	hud.geometry_changed.connect(count_layout)
	for i in 12:
		host.screen.set_defense_status(host.state)
		await process_frame
	await settle()
	hud.geometry_changed.disconnect(count_layout)
	check(layouts[0] <= 2, "Unchanged strategic snapshots do not repeatedly relayout the dock (got %d)" % layouts[0])
	check(hud.details_button.text.is_empty() and hud.details_button.icon == null and hud.details_button.tooltip_text == "System Status","System identity is the report action without a separate globe")
	check(hud.command_dock is HBoxContainer and not hud.panels[1].visible and not hud.panels[2].visible,"One horizontal dock replaces the detached groups")
	for dimensions in [Vector2i(1920,1080),Vector2i(1280,720),Vector2i(960,540),Vector2i(1280,573),Vector2i(686,384)]:
		root.size = dimensions
		await settle()
		var button: Rect2 = hud.details_button.get_global_rect()
		var settings: Rect2 = host.screen.settings_button.get_global_rect()
		var command: Rect2 = hud._skill_button.get_global_rect()
		var utilities: Rect2 = hud.panels[4].get_global_rect()
		check(hud.details_button.size.x >= 44 and hud.details_button.size.y >= 44,"Identity retains its unscaled touch target")
		var salvage: Button = host.resource_bar.entries.salvage
		var budget: Rect2 = salvage.get_global_rect()
		check(hud.resources.get_child_count() == 3 and salvage.get_parent() == hud.utilities,
			"Salvage is separate from the three battle reserves")
		check(utilities.encloses(budget) and utilities.encloses(hud.resources.get_global_rect())
			and utilities.encloses(hud.ship_readouts.get_global_rect()), "Dock contains all ship and resource groups")
		check(hud.ship_readouts.get_global_rect().end.x <= hud.resources.get_global_rect().position.x
			and hud.resources.get_global_rect().end.x <= hud.utilities.get_global_rect().position.x
			and budget.end.x <= hud.inventory_button.get_global_rect().position.x
			and hud.inventory_button.get_global_rect().end.x <= settings.position.x and settings.end.x <= command.position.x,
			"Groups stay in one ordered horizontal row")
		check(hud.details_button.get_parent() == hud.panels[0] and hud.panels[0].get_global_rect().encloses(button),
			"System report is mounted on the identity heading")
		check(not hud.travel_boost.visible and root.get_visible_rect().encloses(utilities),
			"No turret readout and dock fits the viewport")
		check(hud._zoom_actions.is_empty() and not host.star_map.zoom_controls.visible,
			"Starfront keeps zoom gestures without separate buttons")
		check(utilities.size.y <= 66.0 * hud.dock_scale, "Thin console fits one row")
		check(hud.pressure_bar.custom_minimum_size == Vector2(244,6),"Objective uses a wider but still slim pressure instrument")
		check(not hud.homeworld_row.visible, "Legacy pressure fixture retains its pressure bar rather than the invasion HUD")
		var hull: Control = host.resource_bar.entries.hull
		var shields: Control = host.resource_bar.entries.shields
		var emp: Control = host.resource_bar.entries.jump
		check(hud.objective_panel.visible and hud.pressure_bar.get_parent() == hud.objective_column
			and hud.objective_panel.get_global_rect().end.x > root.get_visible_rect().get_center().x,
			"Mission and pressure live in an upper-right objective group")
		check(not host.jump_button.is_visible_in_tree() and not hud.panels[3].visible,
			"Locked FTL leaves the center free")
		check(hull.get_global_rect().end.x <= shields.get_global_rect().position.x
			and shields.get_global_rect().end.x <= emp.get_global_rect().position.x
			and emp.get_node("Values/Base").text.contains(str(host.state.ship().ftl_turns)),
			"Hull, Shields and actual EMP requirement share the horizontal row")
		check(not hud.pressure_gap.visible, "No obsolete spacer in the ship readout")
		check(hud.hull_instrument.get_global_rect().encloses(hud.hull_bar.get_global_rect())
			and hud.hull_instrument.get_global_rect().encloses(hull.get_global_rect()),
			"Hull bar and actual value share one instrument frame")
		check(hud.panels[0].get_theme_stylebox("panel").top_slant >= 16
			and hud.objective_panel.get_theme_stylebox("panel").top_slant >= 16,
			"Identity and objective have more pronounced angular silhouettes")
		check(host.star_map.point_is_reserved(budget.get_center()), "Map reserves the Salvage control")
		check(host.star_map.point_is_reserved(button.get_center()),"Map markers and gestures respect the moved status control")
		for ratio in [.25,.65,.9]:
			host.state.defense.pressure = ratio * host.state.defense.tuning.pressure_maximum
			host.screen.set_defense_status(host.state)
			check(is_equal_approx(hud.pressure_bar.value,ratio*100) and hud.pressure_fill.tint == (Holo.DEFAULT.friendly if ratio < .5 else (Holo.DEFAULT.warning if ratio < .8 else Holo.DEFAULT.hostile)),"Pressure retains exact values and semantic thresholds with holographic tints")
		host.state.defense.pressure = 0
		host.screen.set_defense_status(host.state)
		await settle()
		await capture("overview-%d-%d" % [dimensions.x,dimensions.y])
		var before := Save.encode(host.state)
		await activate(hud.details_button,dimensions.x == 960)
		var overlay = host.screen.system_details_overlay
		check(overlay.shade.visible and overlay.body.text.contains("SYSTEM STATUS"),"Mouse/touch globe opens objective-first status")
		check(host.star_map.report_suspended and host.star_map.viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED,
			"Opening Defense suspends background map rendering without hiding the map")
		check(host.star_map.visible and overlay.stable_report_layout, "Defense retains the mounted backdrop and stable scroll layout")
		var report_rect: Rect2 = overlay.panel.get_rect()
		await settle()
		check(report_rect.is_equal_approx(overlay.panel.get_rect()), "Report geometry settles without content-driven resizing")
		await activate(host.screen._system_tactics, dimensions.x == 960)
		check(overlay.body.text.contains("Threats and conditions") and report_rect.is_equal_approx(overlay.panel.get_rect()),
			"Switching the report tab keeps a stable scroll region")
		await activate(host.screen._system_tactics, dimensions.x == 960)
		check(overlay.body.text.contains("SYSTEM STATUS"), "Status tab remains available")
		if dimensions.x == 960: await capture("open-960-540")
		await activate(overlay.close,dimensions.x == 960)
		await WindowWait.until_closed(overlay.shade)
		check(not overlay.shade.visible and Save.encode(host.state) == before,"Closing panel leaves strategic time, RNG and save state unchanged")
		check(not host.star_map.report_suspended and host.star_map.viewport.render_target_update_mode == SubViewport.UPDATE_ALWAYS,
			"Closing Defense restores active map rendering")
	root.size = Vector2i(1280,720)
	await settle()
	var bar = host.resource_bar
	var before_caption := Save.encode(host.state)
	await activate(bar.entries.energy, true)
	check(is_instance_valid(bar._caption) and bar._caption.text == "Energy / Reactor"
		and not bar.overlay.shade.visible, "First tap reveals the colored contextual identity")
	await activate(bar.entries.energy, true)
	check(bar.overlay.shade.visible, "Second tap retains the existing detailed reserve report")
	await activate(bar.overlay.close, true)
	await WindowWait.until_closed(bar.overlay.shade)
	check(Save.encode(host.state) == before_caption, "Caption and detail do not mutate the expedition")
	if host.state.uses_skill_grid():
		hud.set_progression_counters(0,0)
		await settle()
		check(hud._command_contents.visible and hud._command_sp.text == "0 SP" and hud._command_upgrades.text == "0"
			and hud._command_card_icon.visible and hud._command_card_icon.ink == Holo.DEFAULT.muted,
			"Both zero counters remain visible in muted ink")
		hud.set_progression_counters(2,1)
		await settle()
		check(hud._command_sp.text == "2 SP" and hud._command_upgrades.text == "1"
			and hud._command_card_icon.ink == Holo.DEFAULT.reward,
			"Available upgrades are highlighted")
		host._refresh_progression_buttons()
	var before_salvage := Save.encode(host.state)
	await activate(host.resource_bar.entries.salvage, true)
	check(host.resource_bar.overlay.shade.visible, "Separate Salvage preserves the original resource detail action")
	await activate(host.resource_bar.overlay.close, true)
	await WindowWait.until_closed(host.resource_bar.overlay.shade)
	check(not host.resource_bar.overlay.shade.visible and Save.encode(host.state) == before_salvage,
		"Salvage detail remains read-only")
	host.state.salvage = host.state.defense.tuning.turret_salvage_cost
	# Docked-state purchase fixture for the HUD; real station navigation is covered separately.
	var previous_origin: int = host.state.navigation_origin
	host.state.arrive_destination(host.state.SERVICE_INDEX)
	check(host.state.purchase_turret(host.state.service_revision) and host.state.turret_inventory == 1
		and host.state.defense.turrets.is_empty(), "Purchase stores a turret without incrementing deployed count")
	host.state.navigation_origin = previous_origin
	var ship: Vector3 = Vector3(host.state.navigation.position[0], host.state.navigation.position[1], host.state.navigation.position[2])
	var at := Vector3.INF
	for distance in [5.0, 8.0, 11.0, 14.0, 18.0, 23.0]:
		for i in range(32):
			var candidate := ship + (Vector3.RIGHT * float(distance)).rotated(Vector3.UP, TAU * i / 32.0)
			if host.state.turret_placement(candidate).is_empty():
				at = candidate
				break
		if at.is_finite(): break
	check(at.is_finite(), "Valid portable construction location available")
	if at.is_finite():
		check(host.state.place_turret(at) and host.state.turret_inventory == 0
			and host.state.defense.turrets.has("portable_0"), "Portable turret is registered after deployment")
		host.star_map.sync_defense(host.state.defense_map_view())
	var parents: Array = host.resource_bar.entries.values().map(func(entry): return entry.get_parent())
	var overview_rect: Rect2 = hud.panels[4].get_global_rect()
	hud.persistent_focus = true
	hud.set_mode(hud.Mode.FOCUS)
	await settle()
	check(hud.objective_panel.visible and hud.panels[4].visible and not hud.pressure_gap.visible,
		"Optional destination focus retains the objective and command dock")
	check(host.resource_bar.entries.values().map(func(entry): return entry.get_parent()) == parents
		and hud.panels[4].get_global_rect().is_equal_approx(overview_rect),
		"Persistent focus neither reparents nor relocates the command dock")
	hud.persistent_focus = false
	hud.set_mode(hud.Mode.OVERVIEW)
	await settle()
	check(host.resource_bar.entries.salvage.get_parent() == hud.utilities,
		"Returning restores the separate currency without recreating it")
	host.map_destination = host.state.SERVICE_INDEX
	host.show_outpost()
	await create_timer(0.7).timeout
	await settle()
	check(host.screen.compact_focus and host.return_button.text == "×"
		and host.return_button.get_parent() == host.header.get_node("Overlay"),
		"Real Starfront station uses an inline red exit on the compact heading")
	check(not hud.panels[4].get_global_rect().intersects(host.screen.sidebar.get_global_rect())
		and hud.panels[4].visible, "Station window clears the persistent dock")
	check(host.screen.contextual_focus and host.outpost_screen.contextual, "Station opts into compact contextual command tiles")
	if host.state.uses_skill_grid():
		check(hud._skill_button.is_visible_in_tree(), "Station Command Center button stays visible")
		check(hud._command_contents.get_parent() == hud and hud._command_contents.is_visible_in_tree(),
			"Station Command Center counters stay visible on the stable HUD canvas")
		check(hud._skill_button.get_global_rect().grow(1.0).encloses(hud._command_contents.get_global_rect()),
			"Station counters remain inside the original command button")
		check(hud._skill_button.text == "Command Center" and hud._skill_button.get_theme_color("font_color").a > 0.9,
			"Station Command Center native title stays readable")
		check(host.outpost_screen._sections.size() == 3 and host.outpost_screen.options.visible,
			"Station separates services, research and arsenal")
		var station_before := Save.encode(host.state)
		host.outpost_screen.select_section(1)
		check(host.outpost_screen._sections[1].visible and not host.outpost_screen.options.visible,
			"Research tab changes only the presentation")
		host.outpost_screen.select_section(2)
		check(host.outpost_screen._sections[2].visible and not host.outpost_screen._sections[1].visible,
			"Arsenal tab reveals its own group")
		host.outpost_screen.select_section(0)
		check(Save.encode(host.state) == station_before, "Browsing station tabs preserves strategic state")
	await capture("station-persistent-dock")
	await activate(host.return_button, true)
	check(host.view_kind == "system", "Red close uses the original guarded departure")
	# Closing the dock for combat should restore borrowed controls directly.
	var currency: Button = host.resource_bar.entries.salvage
	var dock_box := currency.get_theme_stylebox("normal")
	var original_box: StyleBox = hud.originals[currency].normal
	var original_parent: Node = hud.originals[currency].parent.get_ref()
	var intermediate := []
	var observe := func():
		var box := currency.get_theme_stylebox("normal")
		if box != dock_box and box != original_box: intermediate.append(box)
	currency.theme_changed.connect(observe)
	hud.set_mode(hud.Mode.HIDDEN)
	currency.theme_changed.disconnect(observe)
	check(intermediate.is_empty(), "Hiding the dock skips transient map styling")
	check(currency.get_parent() == original_parent and currency.get_theme_stylebox("normal") == original_box,
		"Combat gets the original resource control and styling")
	hud.set_mode(hud.Mode.OVERVIEW)
	await settle()
	check(currency.get_parent() == hud.utilities and currency.get_theme_stylebox("normal") != original_box,
		"Returning to the dock reapplies its resource styling")
	host.free()
	await process_frame
	print("Defense HUD layout: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
