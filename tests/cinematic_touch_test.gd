extends SceneTree
var failures: int = 0
func check(value: bool, message: String) -> void:
	if not value:
		failures += 1
		push_error(message)
func _initialize() -> void: call_deferred("run")
func touch(point: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.position = point
	event.pressed = pressed
	root.push_input(event, true)
	await process_frame
func run() -> void:
	root.size = Vector2i(1280, 720)
	preload("res://scripts/ui/menu_preferences.gd").set_skip_cinematics(false)
	var menu = load("res://scenes/battle_setup.tscn").instantiate()
	menu.save_store.path = "user://cinematic_touch.json"
	root.add_child(menu)
	current_scene = menu
	await process_frame
	check(root.get_node("Music").current_track == "title", "Title screen plays title music")
	var center := Vector2(1150, 350)
	await touch(center, true)
	check(menu.showcase.phase == menu.showcase.Phase.PRESS_TO_PLAY, "Android tap finishes fades without double advance")
	await touch(center, false)
	check(is_equal_approx(menu.showcase.logo.anchor_top, 0.37) and menu.showcase.logo.modulate.a == 1.0 and menu.showcase.prompt.visible, "Original left-aligned title wordmark and prompt appear before actions")
	check(not menu.get_node("TitleActions").visible, "Initial touch does not reveal or activate title actions")
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		DirAccess.make_dir_recursive_absolute("res://.godot/testlogs/title-menu")
		root.get_texture().get_image().save_webp("res://.godot/testlogs/title-menu/title-wordmark.webp", false)
	# Reveal with an actual touch at the future New Game hit target. Neither
	# this press nor release may activate the newly appearing action.
	var reveal_point: Vector2 = menu.new_game_button.get_global_rect().get_center()
	await touch(reveal_point, true)
	await touch(reveal_point, false)
	while menu.title_reveal_running: await process_frame
	check(menu.showcase.phase == menu.showcase.Phase.PRESS_TO_PLAY and menu.get_node("TitleActions").visible and is_zero_approx(menu.showcase.logo.modulate.a) and not menu.showcase.prompt.visible, "One deliberate tap replaces the wordmark with the menu but does not open drydock")
	await touch(menu.database_button.get_global_rect().get_center(), true)
	await touch(menu.database_button.get_global_rect().get_center(), false)
	check(menu.info_overlay.shade.visible and menu.showcase.phase == menu.showcase.Phase.PRESS_TO_PLAY, "Database tap is not consumed by intro")
	menu.info_overlay.dismiss()
	menu.showcase.camera_transition_duration = 0.05
	await touch(center, true)
	await touch(center, false)
	check(menu.showcase.phase == menu.showcase.Phase.PRESS_TO_PLAY, "Empty title area cannot start a new game")
	var new_game_point: Vector2 = menu.new_game_button.get_global_rect().get_center()
	await touch(new_game_point, true)
	await touch(new_game_point, false)
	check(root.get_node("Music").current_track == "shipselect" and root.get_node("Music").current_context == "title" and root.get_node("Music").fade_tween == null, "Tap leaving title preserves the opening music without a fade")
	await create_timer(0.7).timeout
	check(menu.showcase.phase == menu.showcase.Phase.SHIP_SELECTION, "New Game opens selection through viewport GUI")
	check(root.get_node("Music").current_track == "shipselect" and root.get_node("Music").current_context == "title", "Arrival at fleet retains the opening music context")
	var overlay = menu.info_overlay
	overlay.show_text("Long reference topic\n".repeat(60))
	await process_frame
	await process_frame
	var scroll: ScrollContainer = overlay.body.get_parent()
	var origin: Vector2 = scroll.get_global_rect().get_center()
	await touch(origin, true)
	for step in range(1, 9):
		var drag := InputEventScreenDrag.new()
		drag.position = origin - Vector2(0, step * 18)
		drag.relative = Vector2(0, -18)
		drag.velocity = Vector2(0, -900)
		root.push_input(drag, true)
		# Release immediately after the final drag; a slow rendered CI frame can
		# otherwise exceed the production 120 ms stale-gesture cutoff.
		if step < 8:
			await create_timer(0.02).timeout
	var released: int = scroll.scroll_vertical
	await touch(origin - Vector2(0, 144), false)
	await create_timer(0.12).timeout
	check(released > 0, "Legend scrolls when dragging over text")
	check(scroll.scroll_vertical > released, "Legend continues with kinetic scrolling after release")
	await touch(origin, true)
	var stopped: int = scroll.scroll_vertical
	await create_timer(0.06).timeout
	check(scroll.scroll_vertical == stopped, "A new touch stops momentum")
	await touch(origin, false)
	overlay.dismiss()
	for dimensions in [Vector2i(1280,720), Vector2i(960,540), Vector2i(1560,720), Vector2i(1680,720), Vector2i(686,384)]:
		root.size = dimensions
		for frame in range(4): await process_frame
		var info: Control = menu.get_node("Selection/Information")
		check(info.size.x <= menu.size.x * 0.90 + 1 and info.size.x <= menu.size.y * 2.12 + 1, "Instrument strip fits the responsive screen width " + str(dimensions))
		var left: Control = menu.get_node("Selection/Information/Margin/Scroll/Column/Identity")
		var right: Control = menu.get_node("Selection/Information/Margin/Scroll/Column/Identity/Description")
		var info_scroll: ScrollContainer = menu.get_node("Selection/Information/Margin/Scroll")
		check(info_scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_SHOW_NEVER, "Ship selection does not scroll")
		check(info_scroll.scroll_vertical == 0, "Ship selection remains positioned at top")
		var stats: Control = menu.get_node("Selection/Information/Margin/Scroll/Column/Stats")
		check(left.get_global_rect().encloses(right.get_global_rect()), "Description belongs to its ship identity")
		check(left.get_global_rect().end.x <= stats.get_global_rect().position.x, "Identity and telemetry do not overlap")
		var profile: Resource = preload("res://scripts/ships/ship_library.gd").PLAYERS[menu.selected_ship]
		check(menu.ship_stats.hull[1].text == str(profile.hull_capacity) and menu.ship_stats.shields[1].text == str(profile.shields),
			"Defense shows the selected ship’s actual Hull and Shields")
		check(menu.ship_stats.emp[1].text == "%d turns" % profile.ftl_turns and menu.ship_stats.emp[2].text == "%d%% resist" % roundi(profile.ftl_resistance * 100),
			"EMP shows its actual charge time and resistance")
		for family in menu.Telemetry.RESOURCES:
			var producer: String = menu.Telemetry.RESOURCES[family]
			check(menu.ship_stats[family][1].text == str(profile.get(family))
				and menu.ship_stats[family][2].text == "+%d/t" % profile.get(producer),
				"Reserve and producer income reflect the selected ship")
		check(stats.get_global_rect().end.y <= info.get_global_rect().end.y + 1.0, "All ship telemetry fits vertically")
		var actions: Control = menu.get_node("Selection/ActionBox")
		check(info.get_global_rect().end.x <= actions.get_global_rect().position.x and root.get_visible_rect().encloses(actions.get_global_rect()), "Action panel is beside statistics and inside screen")
		check(actions.get_global_rect().encloses(menu.start_button.get_global_rect()) and actions.get_global_rect().encloses(menu.deck_button.get_global_rect()), "Both actions fit their own panel")
		check(menu.start_button.size.y > menu.deck_button.size.y and menu.start_button.get_global_rect().end.y <= menu.deck_button.get_global_rect().position.y, "Select Ship is the larger upper action")
		check(not menu.back_button.get_global_rect().intersects(menu.previous_ship.get_global_rect()) and not menu.settings_button.get_global_rect().intersects(menu.next_ship.get_global_rect()), "Upper corner controls remain separate from ship navigation")
	menu._select(1)
	await process_frame
	check(menu.get_node("Selection/Information/Margin/Scroll").scroll_vertical == 0, "Changing ships preserves top alignment")
	var ship: Resource = preload("res://scripts/ships/ship_library.gd").PLAYERS[1]
	check(menu.ship_stats.hull[1].text == str(ship.hull_capacity) and menu.ship_stats.shields[1].text == str(ship.shields),
		"Changing ships updates the defense figures")
	menu.deck_button.pressed.emit()
	await process_frame
	check(menu.deck_viewer.shade.visible and ship.signature_card in menu.deck_viewer.gallery.cards, "Starting Deck retains the ship signature")
	menu.deck_viewer.dismiss()
	check(not menu.deck_viewer.shade.visible, "Starting Deck closes without changing the selection")
	check(menu.showcase.hangar.visible and not menu.showcase.orbit.visible, "Hangar lights are active while the orbital stage is hidden")
	check(menu.showcase.hangar.docking_lights[1].emission_energy_multiplier > menu.showcase.hangar.docking_lights[0].emission_energy_multiplier, "Bay selection illuminates its own dock")
	var old_ship: int = menu.selected_ship
	var save_before := FileAccess.get_file_as_string(menu.save_store.path) if FileAccess.file_exists(menu.save_store.path) else ""
	await touch(menu.back_button.get_global_rect().get_center(), true)
	await touch(menu.back_button.get_global_rect().get_center(), false)
	await create_timer(0.7).timeout
	check(menu.showcase.phase == menu.showcase.Phase.PRESS_TO_PLAY and menu.get_node("TitleActions").visible and not menu.get_node("Selection").visible, "Back icon restores the title without a launch")
	check(not menu.showcase.hangar.visible and menu.showcase.orbit.visible and menu.showcase.camera.fov == menu.showcase._title_fov, "Return restores orbital scene and title lens")
	check(root.get_node("Music").current_track == "title" and root.get_node("Music").current_context == "title", "Back preserves title music")
	check(save_before == (FileAccess.get_file_as_string(menu.save_store.path) if FileAccess.file_exists(menu.save_store.path) else ""), "Browsing and returning never overwrites checkpoint")
	for dimensions in [Vector2i(1280,720), Vector2i(804,360), Vector2i(686,384), Vector2i(2048,917)]:
		root.size = dimensions
		for frame in range(4): await process_frame
		var previous: Button
		for button in [menu.continue_button, menu.new_game_button, menu.title_settings_button, menu.database_button, menu.exit_button]:
			check(button.is_visible_in_tree() and root.get_visible_rect().encloses(button.get_global_rect()), "Title action within viewport: " + button.text)
			if previous != null: check(previous.get_global_rect().end.y <= button.get_global_rect().position.y, "Title buttons remain ordered and separated")
			previous = button
		check(menu.continue_button.disabled, "Continue disabled with no saved expedition")
		var amber: Color = menu.continue_button.get_theme_color("font_color")
		check(amber.r > 0.9 and amber.b < 0.5, "Continue uses orange text")
		for button in menu.get_node("TitleActions").get_children():
			for state in ["normal", "hover", "pressed", "disabled", "focus"]:
				check(button.get_theme_stylebox(state) is StyleBoxEmpty, "Title buttons are text-only in all states")
			check(button.alignment == HORIZONTAL_ALIGNMENT_LEFT and button.size.y >= 44, "Left-aligned text maintains a touch target")
		check(absf(menu.get_node("TitleActions").position.x - menu.size.x * 0.072) < 2.0, "Actions occupy the original wordmark column")
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			DirAccess.make_dir_recursive_absolute("res://.godot/testlogs/title-menu")
			root.get_texture().get_image().save_webp("res://.godot/testlogs/title-menu/title-%dx%d.webp" % [dimensions.x, dimensions.y], false)
	menu.new_game_button.pressed.emit()
	await create_timer(0.7).timeout
	check(menu.showcase.phase == menu.showcase.Phase.SHIP_SELECTION and menu.selected_ship == old_ship, "Re-entering drydock retains highlighted ship")
	menu.queue_free()
	await process_frame
	print("Cinematic touch: %d failures" % failures)
	quit(1 if failures else 0)
