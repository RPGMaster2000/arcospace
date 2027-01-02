extends SceneTree
const WindowWait = preload("res://tests/window_transition_wait.gd")
const Preferences = preload("res://scripts/ui/menu_preferences.gd")
const Build = preload("res://scripts/build_profile.gd")
const Metrics = preload("res://scripts/ui/responsive_metrics.gd")
var failures: int = 0
var checks: int = 0


func _initialize() -> void:
	# This regression exercises the retained exploration mode.
	var regression_rules: Resource = preload("res://encounters/expedition_rules.tres")
	regression_rules.game_mode = "exploration"
	call_deferred("run")


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func settle() -> void:
	for frame in range(6):
		await process_frame


func activate(control: Control, touch: bool = false, while_pressed: Callable = Callable()) -> void:
	for pressed in [true, false]:
		var event: InputEvent
		if touch:
			event = InputEventScreenTouch.new()
			event.index = 0
		else:
			event = InputEventMouseButton.new()
			event.button_index = MOUSE_BUTTON_LEFT
		event.position = control.get_global_rect().get_center()
		event.pressed = pressed
		root.push_input(event, true)
		if pressed and while_pressed.is_valid():
			while_pressed.call()
		await process_frame
	await settle()


func capture(caption: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("res://.godot/testlogs")
	root.get_texture().get_image().save_png("res://.godot/testlogs/settings-" + caption + ".png")


func run() -> void:
	var menu = load("res://scenes/battle_setup.tscn").instantiate()
	root.add_child(menu)
	current_scene = menu
	if menu.showcase.phase in [menu.showcase.Phase.INTRO_BACKGROUND, menu.showcase.Phase.INTRO_LOGO]: menu.showcase.advance()
	menu._reveal_title_menu()
	while menu.title_reveal_running: await process_frame
	await settle()
	if "--quit-probe" in OS.get_cmdline_user_args() or "--title-exit-probe" in OS.get_cmdline_user_args():
		if "--title-exit-probe" in OS.get_cmdline_user_args():
			await activate(menu.exit_button)
		else:
			await activate(menu.title_settings_button)
			menu.settings_button.menu.quit_button.pressed.emit()
		await create_timer(0.2).timeout
		push_error("Quit Game did not terminate the process")
		quit(1)
		return
	var music: Node = root.get_node("Music")
	var original_enabled: bool = music.enabled
	check_presentation_preferences(music)
	await check_public_settings(menu.settings_button.menu)
	await check_resolution_control(menu)
	if "--public-probe" in OS.get_cmdline_user_args():
		menu.free()
		print("Public settings: %d checks, %d failures" % [checks, failures])
		quit(1 if failures else 0)
		return
	for dimensions in [Vector2i(1280,720), Vector2i(1680,720), Vector2i(960,540), Vector2i(686,384)]:
		root.size = dimensions
		await settle()
		check(menu.title_settings_button.is_visible_in_tree() and root.get_visible_rect().encloses(menu.title_settings_button.get_global_rect()), "Title Settings fits")
		await activate(menu.title_settings_button, dimensions.x == 960)
		var settings = menu.settings_button.menu
		check(settings.shade.visible and paused, "Settings opens and pauses gameplay")
		var drydock: SubViewport = menu.get_node("World/Viewport")
		check(drydock.render_target_update_mode in [SubViewport.UPDATE_ONCE, SubViewport.UPDATE_DISABLED],
			"Settings retains the last title texture without continuous submissions")
		check(not settings.main_menu_button.disabled and settings.main_menu_button.text == "Developer Testing",
			"Title settings offer Developer Testing instead of returning to the same menu")
		check(music.player.can_process(), "Music remains active while gameplay is paused")
		check(is_instance_valid(settings.extra_settings), "Future settings have a dedicated container")
		await settle()
		check(settings._settings_scroll.scroll_vertical == 0, "A fresh Settings opening restores the top of the scroll body")
		check(root.get_visible_rect().encloses(settings.panel.get_global_rect()), "Settings panel fits landscape")
		for control in [settings.close_button, settings.music_toggle, settings.main_menu_button, settings.quit_button]:
			check(settings.panel.get_global_rect().encloses(control.get_global_rect()), "Settings actions fit panel")
		var was_enabled: bool = music.enabled
		await activate(settings.music_toggle, dimensions.x == 960)
		check(music.enabled != was_enabled and settings.music_toggle.button_pressed == music.enabled, "Music toggles with mouse/touch while paused")
		await capture("menu-%d" % dimensions.x)
		var escape := InputEventAction.new()
		escape.action = "ui_cancel"
		escape.pressed = true
		root.push_input(escape, true)
		if preload("res://scripts/ui/menu_preferences.gd").ui_motion() != 0:
			check(paused and settings.shade.visible and settings.HoloMotion.window_closing(settings.shade), "Closing retains pause and input barrier")
			settings.present()
			check(paused and not settings.HoloMotion.window_closing(settings.shade), "Reopening interrupts close without losing pause ownership")
			root.push_input(escape, true)
		await WindowWait.until_closed(settings.shade)
		check(drydock.render_target_update_mode == SubViewport.UPDATE_ALWAYS, "Dismissal restores the active title viewport")
		await settle()
		check(not paused and not settings.shade.visible, "Escape closes settings and restores play")
		music.play_starmap()
	# The drydock retains its compact gear and uses the same modal/pause owner.
	# Exercise the real New Game button and the alternate Settings entry point.
	menu.showcase.skip_cinematics = true
	await activate(menu.new_game_button, true)
	var selection_deadline := Time.get_ticks_msec() + 5000
	while menu.showcase.phase != menu.showcase.Phase.SHIP_SELECTION and Time.get_ticks_msec() < selection_deadline:
		await process_frame
	check(menu.showcase.phase == menu.showcase.Phase.SHIP_SELECTION and menu.settings_button.is_visible_in_tree(), "New Game reaches the visible drydock gear")
	await activate(menu.settings_button, true)
	check(menu.settings_button.menu.shade.visible and paused, "Drydock gear opens the same settings")
	var dock_view: SubViewport = menu.get_node("World/Viewport")
	check(dock_view.render_target_update_mode in [SubViewport.UPDATE_ONCE, SubViewport.UPDATE_DISABLED], "Drydock settings parks the background")
	menu.settings_button.menu.dismiss()
	check(not paused and dock_view.render_target_update_mode == SubViewport.UPDATE_ALWAYS, "Drydock settings returns pause and viewport ownership")
	# Respect an existing pause and release our own pause if the owner is freed.
	paused = true
	menu.settings_button.menu.present()
	menu.settings_button.menu.dismiss()
	check(paused, "Closing settings preserves an earlier pause")
	paused = false
	menu.settings_button.menu.present()
	menu.free()
	check(not paused, "Freeing an open menu cannot leave gameplay paused")
	var host = load("res://scenes/expedition.tscn").instantiate()
	host.persistence_enabled = false
	host.rules = host.rules.duplicate()
	host.rules.debug_seed = 777
	root.add_child(host)
	current_scene = host
	await settle()
	host.settings_button.pressed.emit()
	check(paused and host.settings_button.menu.music_toggle.button_pressed == music.enabled, "Exploration uses the shared settings window")
	host.settings_button.menu.dismiss()
	var index: int = -1
	for slot in range(host.state.encounters.size()):
		if host.state.encounters[slot].kind == "battle":
			index = slot
			break
	host.start_battle(index)
	var board = host.battle
	await settle()
	check(not host.settings_button.is_visible_in_tree() and board.settings_button.is_visible_in_tree(), "Exactly one gear is visible in battle")
	for dimensions in [Vector2i(1280,720), Vector2i(1680,720), Vector2i(960,540), Vector2i(686,384)]:
		root.size = dimensions
		await settle()
		var gear: Rect2 = board.settings_button.get_global_rect()
		check(root.get_visible_rect().encloses(gear), "Battle gear fits landscape")
		check(not gear.intersects(board.get_node("TurnLabel").get_global_rect()), "Gear clears turn counter")
		check(not gear.intersects(board.get_node("ModeLabel").get_global_rect()), "Gear clears enemy name")
		await capture("battle-%d" % dimensions.x)
		await activate(board.settings_button, dimensions.x == 960)
		await activate(board.settings_button.settings_option, dimensions.x == 960)
		check(paused and board.settings_button.menu.shade.visible, "Battle gear is clickable")
		await capture("battle-open-%d" % dimensions.x)
		board.settings_button.menu.dismiss()
	board.enemy_timer.start(1.0)
	board.settings_button.menu.present()
	var remaining: float = board.enemy_timer.time_left
	var turn: int = board.turn_number
	await create_timer(0.15).timeout
	check(is_equal_approx(board.enemy_timer.time_left, remaining) and board.turn_number == turn, "Enemy timer and turns freeze behind settings")
	board.settings_button.menu.dismiss()
	board.enemy_timer.stop()
	# Opening effects can still be active after the menu tests paused their
	# tweens. Let the real turn settle before committing the fixture's result.
	var ready_deadline := Time.get_ticks_msec() + 30000
	while not board.card_input_ready() and Time.get_ticks_msec() < ready_deadline:
		await process_frame
	check(board.card_input_ready(), "Opening battle presentation settles before simulating victory")
	board.winner = "player"
	board.battle_effects.enabled = false
	board._record_result()
	board.refresh_display()
	var result: Control = board.get_node("MatchResult")
	result.play()
	if result.running: result.animation.pause()
	await settle()
	check(not board.get_node("MatchResult/Panel/Configure").visible, "Victory removes ship-selection button")
	check(result.running, "Victory reveal is in progress before the menu press")
	await activate(board.settings_button, false, result.skip)
	check(not result.running and board.settings_button.popup.visible, "Victory reveal completion between press and release preserves the battle menu click")
	await activate(board.settings_button.settings_option)
	check(paused and board.settings_button.menu.shade.visible, "Settings remains reachable over the victory shade")
	await activate(board.settings_button.menu.main_menu_button)
	var returned_to_setup := await WindowWait.scene_ready(self, "battle_setup.tscn")
	check(not paused and returned_to_setup, "Battle Main Menu returns to ship selection and unpauses")
	check(not is_instance_valid(host) and not is_instance_valid(board), "Leaving battle removes the expedition")
	if returned_to_setup:
		await check_exploration_main_menu()
	music.set_enabled(original_enabled)
	# Exercise real process termination in a child process, so this runner can report failures.
	var output: Array = []
	var exit_code: int = OS.execute(OS.get_executable_path(), [
		"--headless", "--path", ProjectSettings.globalize_path("res://"),
		"--script", "res://tests/settings_menu_test.gd", "--", "--quit-probe"
	], output, true)
	check(exit_code == 0, "Settings Quit Game terminates a real native game process")
	output.clear()
	exit_code = OS.execute(OS.get_executable_path(), [
		"--headless", "--path", ProjectSettings.globalize_path("res://"),
		"--script", "res://tests/settings_menu_test.gd", "--", "--title-exit-probe"
	], output, true)
	check(exit_code == 0, "Title Exit Game terminates a real native game process")
	current_scene.free()
	print("Settings: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func check_public_settings(settings: CanvasLayer) -> void:
	var was_developer := Build.developer_tools()
	Build.lock()
	var original := root.size
	settings.present()
	for dimensions in [Vector2i(686, 384), Vector2i(804, 360), Vector2i(1608, 720)]:
		root.size = dimensions
		await settle()
		var rect: Rect2 = settings.panel.get_global_rect()
		check(root.get_visible_rect().grow(0.5).encloses(rect), "Public settings fit %s" % dimensions)
		check(not settings._advanced_controls.is_visible_in_tree(), "No developer section in locked settings")
		check(settings.graphics.is_visible_in_tree() and rect.grow(0.5).encloses(settings.graphics.get_global_rect())
			and not settings._adaptive.is_visible_in_tree(), "One reachable preset with experimental controls locked")
		var rotation := settings._advanced_controls.get_node_or_null("StarfrontFreeRotation") as CheckButton
		check(rotation != null and not rotation.is_visible_in_tree(), "Free strategic rotation is hidden from playtesters")
		var metric = Metrics.from_control(settings.shade)
		for control in [settings.music_toggle, settings.music_volume, settings.sfx_volume,
			settings.cinematics_toggle, settings.battle_vfx_toggle, settings.ui_motion,
			settings.card_interaction, settings.skip_tutorials, settings.cinematic_drift_toggle,
			settings.shield_fields_toggle, settings.highlight_glow_toggle, settings._lens_toggle,
			settings.internal_resolution, settings._resolution_auto]:
			check(control.is_visible_in_tree(), "Essential public setting is visible")
			settings._settings_scroll.ensure_control_visible(control)
			await process_frame
			check(rect.grow(0.5).encloses(control.get_global_rect()), "Setting remains reachable at %s" % dimensions)
			check(control.size.y * metric.scale >= 39.5, "Public control meets physical touch target")
		settings._settings_scroll.scroll_vertical = 0
		await settle()
		print("Public settings %s: panel %s, columns %d, body scroll %s" % [dimensions, rect.size, settings._settings_rows.columns, settings._settings_scroll.get_v_scroll_bar().visible])
		if dimensions.x != 686:
			check(settings._settings_rows.columns == 2 and not settings._settings_scroll.get_h_scroll_bar().visible,
				"Public settings retain two columns without horizontal scrolling")
		for control in [settings.close_button, settings._feedback, settings._developer_button,
			settings._credits_button, settings.quit_button]:
			check(control.is_visible_in_tree() and rect.grow(0.5).encloses(control.get_global_rect()),
				"Footer or close stays reachable at %s: %s" % [dimensions, control.text])
		await capture("public-%d" % dimensions.x)
	root.size = Vector2i(686, 384)
	await settle()
	settings._settings_scroll.scroll_vertical = 0
	await settle()
	var scroll = settings._settings_scroll
	var switch: CheckButton = settings.music_toggle
	var before: bool = switch.button_pressed
	var origin: Vector2 = switch.get_global_rect().get_center()
	# Feed the real touch and emulated mouse stream through the viewport.
	touch_event(origin, true)
	mouse_emulation(origin, true)
	touch_drag(origin, origin - Vector2(0, 110))
	mouse_emulation(origin - Vector2(0, 110), false)
	touch_event(origin - Vector2(0, 110), false)
	await settle()
	check(switch.button_pressed == before and scroll.scroll_vertical > 0, "Swipe starting over a switch scrolls without changing it")
	scroll.scroll_vertical = 0
	await settle()
	origin = settings.music_volume.get_global_rect().get_center()
	var volume: float = settings.music_volume.value
	touch_event(origin, true)
	mouse_emulation(origin, true)
	touch_drag(origin, origin - Vector2(0, 100))
	touch_event(origin - Vector2(0, 100), false)
	mouse_emulation(origin - Vector2(0, 100), false)
	await settle()
	check(is_equal_approx(settings.music_volume.value, volume) and scroll.scroll_vertical > 0,
		"Vertical swipe starting on a slider scrolls without changing volume")
	scroll.scroll_vertical = 0
	await settle()
	origin = switch.get_global_rect().get_center()
	touch_event(origin, true)
	mouse_emulation(origin, true)
	touch_event(origin, false)
	mouse_emulation(origin, false)
	await settle()
	check(switch.button_pressed != before, "A stationary touch toggles exactly once after release")
	switch.set_pressed(before)
	origin = settings.music_volume.get_global_rect().get_center()
	touch_event(origin, true)
	mouse_emulation(origin, true)
	touch_drag(origin, settings.music_volume.get_global_rect().position + settings.music_volume.size * Vector2(0.1, 0.5))
	touch_event(origin, false)
	mouse_emulation(origin, false)
	await settle()
	check(settings.music_volume.value < 0.2 and scroll.scroll_vertical == 0,
		"Horizontal slider gesture still deliberately adjusts audio")
	settings.music_volume.value = volume
	settings._credits_button.pressed.emit()
	await settle()
	check(settings._credits.is_visible_in_tree() and settings._credits.get_child_count() == 9,
		"Credits, imagery and soundtrack attribution links remain accessible without developer unlock")
	settings._credits_button.pressed.emit()
	check(not settings._credits.visible, "Credits collapse out of the default menu")
	settings.dismiss()
	root.size = original
	if was_developer: Build.unlock(Build.DEVELOPER_PIN)
	await settle()


func check_resolution_control(menu: Control) -> void:
	var settings = menu.settings_button.menu
	var quality = root.get_node("DisplayProfile").quality
	var original: int = quality.resolution_percent
	check(quality.select_resolution(0) == OK, "Auto sampling baseline")
	settings.present()
	await settle()
	var view: SubViewport = menu.get_node("World/Viewport")
	var authored := view.scaling_3d_scale
	var viewport_size := view.size
	var logical := root.content_scale_size
	var control_rect: Rect2 = settings.panel.get_global_rect()
	for percent in [33, 87, 150, 100]:
		settings.internal_resolution.value = percent
		await settle()
		check(quality.resolution_percent == percent and is_equal_approx(view.scaling_3d_scale, percent / 100.0)
			and is_equal_approx(root.scaling_3d_scale, percent / 100.0), "Absolute setting updates real drydock and root")
		check(view.size == viewport_size and root.content_scale_size == logical and control_rect == settings.panel.get_global_rect(),
			"Internal resolution never changes layout or input coordinates")
		var config := ConfigFile.new()
		check(config.load(Preferences.PATH) == OK and config.get_value("presentation", "internal_resolution_percent") == percent,
			"Exact scale persisted")
	settings.internal_resolution.value = 67
	var hero := preload("res://scripts/presentation/star_system/poi_miniature.gd").new()
	root.add_child(hero)
	hero.present("incoming_missile", 42)
	await settle()
	check(is_equal_approx(hero.viewport.scaling_3d_scale, 0.67), "New PoI miniature inherits manual scale")
	var blur := SubViewport.new()
	blur.disable_3d = true
	root.add_child(blur)
	settings.internal_resolution.value = 89
	await settle()
	check(is_equal_approx(hero.viewport.scaling_3d_scale, 0.89) and is_equal_approx(blur.scaling_3d_scale, 1.0),
		"Existing hero updates; 2D blur stays native")
	settings._resolution_auto.pressed.emit()
	check(quality.resolution_percent == 0 and is_equal_approx(view.scaling_3d_scale, authored)
		and is_equal_approx(hero.viewport.scaling_3d_scale, 1.0), "Auto restores authored sampling across worlds")
	hero.free()
	blur.free()
	var original_size := root.size
	root.size = Vector2i(686, 384)
	await settle()
	settings._settings_scroll.ensure_control_visible(settings.internal_resolution)
	await settle()
	var origin: Vector2 = settings.internal_resolution.get_global_rect().get_center()
	touch_event(origin, true)
	mouse_emulation(origin, true)
	touch_drag(origin, origin - Vector2(0, 100))
	touch_event(origin - Vector2(0, 100), false)
	mouse_emulation(origin - Vector2(0, 100), false)
	await settle()
	check(quality.resolution_percent == 0, "Swipe over resolution slider does not change rendering")
	settings._settings_scroll.ensure_control_visible(settings.internal_resolution)
	await settle()
	origin = settings.internal_resolution.get_global_rect().get_center()
	var dest: Vector2 = settings.internal_resolution.get_global_rect().position + settings.internal_resolution.size * Vector2(0.13, 0.5)
	touch_event(origin, true)
	mouse_emulation(origin, true)
	touch_drag(origin, dest)
	check(quality.resolution_percent == 0, "Resolution drag does not reallocate before release")
	touch_event(dest, false)
	mouse_emulation(dest, false)
	await settle()
	check(quality.resolution_percent in range(46, 51), "Horizontal touch commits exact slider value upon release")
	settings._resolution_auto.pressed.emit()
	settings.dismiss()
	root.size = original_size
	quality.select_resolution(original)
	await settle()


func touch_event(at: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 0
	event.position = at
	event.pressed = down
	root.push_input(event, true)


func touch_drag(origin: Vector2, at: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = 0
	event.position = at
	event.relative = at - origin
	root.push_input(event, true)


func mouse_emulation(at: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.device = InputEvent.DEVICE_ID_EMULATION
	event.position = at
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	root.push_input(event, true)


func check_presentation_preferences(music: Node) -> void:
	var original: bool = music.enabled
	var config := ConfigFile.new()
	config.load(Preferences.PATH)
	for entry in [["cinematic_drift", Preferences.cinematic_drift()], ["highlight_glow", Preferences.highlight_glow()], ["shield_fields", Preferences.shield_fields()], ["lens_effects", Preferences.lens_effects()]]:
		if not config.has_section_key("presentation", entry[0]): check(entry[1], "Fresh default on: " + entry[0])
	if not config.has_section_key("presentation", "ui_motion"): check(Preferences.ui_motion() == 2, "Fresh interface motion is Cinematic")
	if not config.has_section_key("presentation", "command_presentation"): check(Preferences.command_presentation() == Vector2i(2, 0), "Fresh choreography is Cinematic at 1x")
	var lens := Preferences.lens_effects()
	check(Preferences.set_lens_effects(not lens) == OK and Preferences.lens_effects() == not lens, "Public lens setting persists")
	check(Preferences.set_lens_effects(lens) == OK, "Restore lens choice")
	var preferences := [
		["battle_vfx", Preferences.battle_vfx, Preferences.set_battle_vfx, Preferences.events.battle_vfx_changed],
		["shield_fields", Preferences.shield_fields, Preferences.set_shield_fields, Preferences.events.shield_fields_changed],
		["highlight_glow", Preferences.highlight_glow, Preferences.set_highlight_glow, Preferences.events.highlight_glow_changed],
		["cinematic_drift", Preferences.cinematic_drift, Preferences.set_cinematic_drift, Preferences.events.cinematic_drift_changed],
	]
	var original_values: Array[bool] = []
	for entry: Array in preferences: original_values.append(entry[1].call())
	music.set_enabled(not original)
	for index in preferences.size():
		var entry: Array = preferences[index]
		var current := original_values[index]
		var notified: Array[bool] = []
		var observer := func(value: bool):
			notified.append(value)
			check(entry[1].call() == value, "%s is current inside the change signal" % entry[0])
		var changed: Signal = entry[3]
		changed.connect(observer)
		check(entry[2].call(not current) == OK, "Save " + entry[0])
		var persisted := ConfigFile.new()
		check(persisted.load(Preferences.PATH) == OK and persisted.get_value("presentation", entry[0]) == (not current),
			"Persist the exact value for " + entry[0])
		check(persisted.get_value("music", "enabled") == (not original), "A presentation write preserves the current audio preference")
		check(notified == [not current], "Emit the notification exactly once for " + entry[0])
		changed.disconnect(observer)
		check(entry[2].call(current) == OK, "Restore " + entry[0])
	music.set_enabled(original)


func check_exploration_main_menu() -> void:
	current_scene.showcase.skip_cinematics = true
	current_scene.showcase._stop_tween()
	current_scene.showcase._finish_intro()
	current_scene.showcase.logo.modulate.a = 0.0
	current_scene.showcase.phase = current_scene.showcase.Phase.SHIP_SELECTION
	current_scene._selection_ready()
	current_scene.white_fade_duration = 0.001
	current_scene.map_reveal_duration = 0.001
	current_scene._start()
	if not await WindowWait.scene_ready(self, "expedition.tscn"):
		check(false, "Start reaches the ready exploration scene")
		return
	var exploration = current_scene
	await create_timer(exploration.star_system_settings.introduction_duration*1.1).timeout
	await activate(exploration.settings_button)
	await activate(exploration.settings_button.menu.main_menu_button)
	var returned_to_setup := await WindowWait.scene_ready(self, "battle_setup.tscn")
	check(not paused and returned_to_setup, "Exploration Main Menu returns to ship selection")
