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
	host.rules.game_mode = "defense"
	host.rules.debug_seed = 42
	root.add_child(host)
	await settle()
	var hud = host.screen.overview_hud
	check(hud.details_button.text.is_empty() and hud.details_button.icon != null and hud.details_button.tooltip_text == "System Status","Compact native globe retains its identifying tooltip")
	check(hud.panels[1].get_theme_stylebox("panel") is StyleBoxEmpty,"Counter group has no panel background")
	for dimensions in [Vector2i(1920,1080),Vector2i(1280,720),Vector2i(960,540),Vector2i(1280,573),Vector2i(686,384)]:
		root.size = dimensions
		await settle()
		var button: Rect2 = hud.details_button.get_global_rect()
		var counter: Rect2 = hud.turret_count.get_global_rect()
		var utilities: Rect2 = hud.panels[4].get_global_rect()
		check(button.size.x >= 44 and button.size.y >= 44,"Globe retains comfortable touch target")
		var salvage: Button = host.resource_bar.entries.salvage
		var budget: Rect2 = salvage.get_global_rect()
		check(hud.resources.get_child_count() == 3 and salvage.get_parent() == hud.status_actions,
			"Salvage is separate from the three battle reserves")
		check(is_equal_approx(budget.end.x,counter.end.x) and is_equal_approx(budget.end.x,utilities.end.x),
			"Salvage and turret count align with the command dock")
		check(counter.end.y <= budget.position.y and budget.end.y + 8 <= utilities.position.y,
			"Salvage is pinned above the utility row")
		check(hud.details_button.get_parent() == hud.utilities and utilities.encloses(button),
			"System status globe belongs to the utility row")
		check(root.get_visible_rect().encloses(hud.panels[1].get_global_rect()),"Status controls fit viewport")
		check(not hud.panels[1].get_global_rect().intersects(hud.panels[2].get_global_rect()),"Left and right HUD groups do not overlap")
		check(hud.pressure_bar.custom_minimum_size == Vector2(244,6),"Objective uses a wider but still slim pressure instrument")
		var hull: Control = host.resource_bar.entries.hull
		var shields: Control = host.resource_bar.entries.shields
		var emp: Control = host.resource_bar.entries.jump
		check(hud.objective_panel.visible and hud.pressure_bar.get_parent() == hud.objective_column
			and hud.objective_panel.get_global_rect().end.x > root.get_visible_rect().get_center().x,
			"Mission and pressure live in an upper-right objective group")
		check(not host.jump_button.is_visible_in_tree() and not hud.panels[3].visible,
			"Locked FTL leaves the center free")
		check(hull.get_global_rect().end.x <= shields.get_global_rect().position.x
			and emp.get_global_rect().position.y >= hull.get_global_rect().end.y
			and emp.get_node("Values/Base").get_theme_font_size("font_size") < hull.get_node("Values/Base").get_theme_font_size("font_size"),
			"Hull and Shields share a horizontal row; compact EMP sits below")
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
	var before_salvage := Save.encode(host.state)
	await activate(host.resource_bar.entries.salvage, true)
	check(host.resource_bar.overlay.shade.visible, "Separate Salvage preserves the original resource detail action")
	await activate(host.resource_bar.overlay.close, true)
	await WindowWait.until_closed(host.resource_bar.overlay.shade)
	check(not host.resource_bar.overlay.shade.visible and Save.encode(host.state) == before_salvage,
		"Salvage detail remains read-only")
	var sites: Array = host.state.defense.construction_sites.keys()
	check(not sites.is_empty(),"Valid construction site available")
	if not sites.is_empty():
		host.state.salvage = host.state.defense.tuning.turret_salvage_cost
		check(host._deploy_turret(sites[0]) and hud.turret_count.text.begins_with("Turrets: 1"),"Moved counter updates after actual deployment")
	hud.set_mode(hud.Mode.FOCUS)
	check(not hud.panels[1].visible and not hud.pressure_gap.visible and not hud.objective_panel.visible,
		"Strategic controls and spacing stay out of tactical focus")
	check(host.resource_bar.entries.salvage.get_parent() == hud.resources and hud.resources.get_child_count() == 4,
		"Focus restores the existing four-value strip, including Salvage")
	hud.set_mode(hud.Mode.OVERVIEW)
	await settle()
	check(host.resource_bar.entries.salvage.get_parent() == hud.status_actions,
		"Returning restores the separate currency without recreating it")
	host.free()
	await process_frame
	print("Defense HUD layout: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
