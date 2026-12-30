extends SceneTree

const Holo = preload("res://scripts/ui/holographic/skin.gd")
const Motion = preload("res://scripts/ui/holographic/motion.gd")
const Meter = preload("res://scripts/ui/holographic/segmented_meter.gd")
const Preferences = preload("res://scripts/ui/menu_preferences.gd")
const State = preload("res://scripts/expedition_state.gd")
const Save = preload("res://scripts/persistence/expedition_save.gd")
const Rules = preload("res://encounters/expedition_rules.tres")
var failures := 0
var checks := 0
var activations := 0


func _initialize() -> void:
	call_deferred("run")


func check(condition: bool, description: String) -> void:
	checks += 1
	if condition: return
	failures += 1
	push_error(description)


func frames() -> void:
	for i in 5: await process_frame


func mouse_click(point: Vector2) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = point
		event.pressed = pressed
		root.push_input(event, true)
		await process_frame


func run() -> void:
	var original := Preferences.ui_motion()
	Preferences.set_ui_motion(1)
	var scene := preload("res://scenes/tools/holographic_showcase.tscn").instantiate()
	root.size = Vector2i(940, 530)
	root.add_child(scene)
	await frames()
	check(scene.is_visible_in_tree() and scene._section.get_child_count() == 6, "Independent showcase renders all panel variants")
	var replacement := Holo.DEFAULT.duplicate(true) as Holo.Settings
	var image := Image.create_empty(96, 48, false, Image.FORMAT_RGBA8)
	image.fill(Color("82dcf7"))
	var texture := ImageTexture.create_from_image(image)
	replacement.frames["panel"] = texture
	replacement.frames["button.pressed"] = texture
	replacement.slice_margins = Vector4(8, 10, 11, 9)
	var frame := Holo.frame("panel", Color.TRANSPARENT, "", replacement)
	check(frame.frame_texture != null and frame.frame_texture.texture == texture, "Panel uses assigned artwork")
	check(frame.frame_texture.get_texture_margin(SIDE_RIGHT) == 11 and frame.get_margin(SIDE_LEFT) == 16,
		"Nine-slice cuts and content margins are independent")
	check(Holo.frame("panel").frame_texture == null, "Default Resource retains procedural drawing")

	var button := Button.new()
	button.text = "Intercept"
	button.position = Vector2(25, 38)
	button.size = Vector2(150, 50)
	root.add_child(button)
	Holo.action(button, Color.TRANSPARENT, false, replacement)
	Motion.bind_button(button)
	Motion.bind_button(button)
	button.pressed.connect(func(): activations += 1)
	check(button.get_theme_stylebox("pressed").frame_texture.texture == texture and
		button.get_theme_stylebox("normal").frame_texture == null, "Missing button states use procedural fallback")
	var flare: Panel = button.get_node("HolographicResponse")
	await frames()
	await mouse_click(button.get_global_rect().get_center())
	check(activations == 1 and flare.mouse_filter == Control.MOUSE_FILTER_IGNORE, "Decorative overlay leaves native mouse input available")
	button.button_down.emit()
	var press: Tween = flare.get_meta("holo_response")
	button.button_up.emit()
	check(not press.is_running() and flare.get_meta("holo_response") != press, "Release replaces the interrupted press tween")
	button.hide()
	check(not flare.has_meta("holo_response") and flare.self_modulate.a == 0.0, "Hidden button cancels and clears feedback")

	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.position = Vector2(25, 130)
	bar.size = Vector2(180, 10)
	var meter := Meter.attach(bar, Holo.DEFAULT.shield)
	root.add_child(bar)
	bar.value = 40
	var first: Tween = meter.get_meta("holo_meter")
	bar.value = 40
	check(meter.get_meta("holo_meter") == first, "A repeated gauge value keeps its existing tween")
	bar.value = 78
	check(bar.value == 78 and not first.is_running(), "A new gauge target replaces presentation independently of exact status")
	var latest: Tween = meter.get_meta("holo_meter")
	latest.custom_step(1.0)
	check(is_equal_approx(meter.display_ratio, bar.ratio), "Animated gauge lands exactly on the latest value")
	Preferences.set_ui_motion(0)
	bar.value = 26
	Motion.reveal(scene)
	check(is_equal_approx(meter.display_ratio, 0.26) and not meter.has_meta("holo_meter"), "Minimal snaps gauges and removes pending motion")
	check(scene.modulate.a == 1.0 and not scene.has_meta("holo_panel"), "Minimal leaves modal contents immediately available")
	var emp := preload("res://scenes/ftl_panel.tscn").instantiate()
	root.add_child(emp)
	emp.present({"emp": {"charge": 14, "charge_target": 14, "disabled_turns": 0, "can_warp": true},
		"escaped_by_ftl": false, "winner": "", "current_actor": "player", "resolving_card": false, "effects_busy": false})
	check(emp.fill == 1.0 and emp.sweep == 1.0 and not emp.has_meta("holo_charge"),
		"Reduced motion keeps ready EMP readable without pulsing")
	emp.free()
	Preferences.set_ui_motion(2)
	check(Motion.duration(0.2, true) > Motion.duration(0.2), "Cinematic strengthens decorative motion only")

	var state := State.new()
	state.start(0, Rules, 42)
	var saved := Save.encode(state)
	var overlay := preload("res://scripts/ui/info_overlay.gd").new()
	root.add_child(overlay)
	overlay.show_text("Systems ready")
	var opening: Tween = overlay.shade.get_meta("holo_window")
	overlay.dismiss()
	check(not opening.is_running() and not overlay.shade.visible, "Dialog closes immediately during its opening")
	overlay.show_text("Systems ready")
	check(overlay.shade.visible and overlay.shade.has_meta("holo_window"), "Dialog reopens with independent feedback")
	# User-initiated close retains the barrier until the final frame; teardown is still immediate.
	overlay.close.pressed.emit()
	check(overlay.shade.visible and Motion.window_closing(overlay.shade), "Closing modal retains input barrier")
	var closing: Tween = overlay.shade.get_meta("holo_window")
	overlay.show_text("Reopened")
	check(not closing.is_running() and overlay.shade.visible and not Motion.window_closing(overlay.shade), "Reopening cancels stale close")
	overlay.close.pressed.emit()
	var finish: Tween = overlay.shade.get_meta("holo_window")
	finish.custom_step(1.0)
	check(not overlay.shade.visible and not Motion.window_closing(overlay.shade), "Fade completes with exact teardown")
	var reveal_type := preload("res://scripts/ui/holographic/screen_reveal.gd")
	var previous_skip := Preferences.skip_cinematics()
	Preferences.set_skip_cinematics(false)
	Preferences.set_ui_motion(1)
	# Real report/ending layouts used to opt in solely because they were major.
	var report := preload("res://scripts/ui/info_overlay.gd").new()
	report.stable_report_layout = true
	root.add_child(report)
	report.show_text("Strategic Report")
	verify_plain_fade(report.shade, "Strategic report")
	report.close.pressed.emit()
	check(Motion.window_closing(report.shade) and report.shade.get_node_or_null(reveal_type.NODE_NAME) == null,
		"Report closes with the ordinary fade and input barrier")
	report.shade.get_meta("holo_window").custom_step(Motion.WINDOW_CLOSE_SECONDS + 0.02)
	check(not report.shade.visible, "Ordinary report fade completes promptly")
	report.free()
	var milestone := preload("res://scripts/ui/playtest_milestone.gd").new()
	root.add_child(milestone)
	milestone.present(true)
	verify_plain_fade(milestone.shade, "Expedition milestone")
	milestone.dismiss()
	milestone.free()
	var settings := preload("res://scripts/ui/settings_menu.gd").new()
	settings.is_main_menu = true
	root.add_child(settings)
	settings.present()
	verify_plain_fade(settings.shade, "Settings")
	settings.dismiss()
	settings.free()
	var grid := preload("res://scripts/ui/skill_grid_screen.gd").new()
	root.add_child(grid)
	grid.present(state)
	verify_plain_fade(grid.shade, "Standalone engineering")
	grid.dismiss()
	grid.free()
	var deck := preload("res://scripts/ui/deck_viewer.gd").new()
	root.add_child(deck)
	deck.show_ship(state.ship())
	verify_plain_fade(deck.shade, "Standalone card archive")
	deck.dismiss()
	deck.free()
	var cards := preload("res://scripts/ui/card_management_screen.gd").new()
	root.add_child(cards)
	cards.present("card", state.ship().starting_cards.slice(0, 2))
	check(cards.shade.visible and cards.shade.get_node_or_null(reveal_type.NODE_NAME) == null
		and cards.shade.modulate.a < 1.0, "Card acquisition uses only its existing fade")
	cards.dismiss(true)
	cards.free()
	var developer := preload("res://scripts/ui/developer_test_menu.gd").new()
	root.add_child(developer)
	verify_plain_fade(developer.shade, "Developer Testing")
	developer.close()
	Motion.open_window(overlay.shade, true)
	var veil: ColorRect = overlay.shade.get_node(reveal_type.NODE_NAME)
	check(veil.visible and veil.progress == 0.0 and veil.mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"Explicitly opted-in full-screen sweep does not intercept focus or pointer input")
	var reveal_animation: Tween = veil.animation
	reveal_animation.custom_step(0.20)
	check(veil.progress > 0.0 and veil.progress < 1.0, "Scan reveals gradually rather than flashing the whole screen")
	check(veil.material.get_shader_parameter("progress") == veil.progress, "Shader uses actual transition progress")
	Motion.close_window(overlay.shade, overlay.dismiss, true)
	check(not reveal_animation.is_running() and Motion.window_closing(overlay.shade),
		"Closing during a reveal cancels the previous scan and retains the modal input barrier")
	var closing_veil: Tween = veil.animation
	Motion.open_window(overlay.shade, true)
	check(not closing_veil.is_running() and not Motion.window_closing(overlay.shade)
		and overlay.shade.get_node(reveal_type.NODE_NAME) == veil, "Rapid reopen reuses one veil")
	veil.animation.custom_step(2.0)
	check(not veil.visible and veil.progress == 1.0, "Completed scan is transparent and no longer drawn")
	overlay.dismiss()
	Preferences.set_skip_cinematics(true)
	Motion.open_window(overlay.shade, true)
	check(not veil.visible, "Skip Cinematics does not run the large reveal")
	overlay.dismiss()
	Preferences.set_skip_cinematics(false)
	Preferences.set_ui_motion(0)
	Motion.open_window(overlay.shade, true)
	check(not veil.visible and overlay.shade.modulate.a == 1.0, "Reduced Motion presents opted-in windows immediately")
	overlay.dismiss()
	Preferences.set_skip_cinematics(previous_skip)
	Preferences.set_ui_motion(0)
	overlay.show_text("Minimal")
	check(overlay.shade.modulate.a == 1.0 and not overlay.shade.has_meta("holo_window"), "Minimal opens immediately")
	overlay.close.pressed.emit()
	check(not overlay.shade.visible and not Motion.window_closing(overlay.shade), "Minimal closes immediately")
	check(Save.encode(state) == saved, "Motion and asset selection do not affect expedition state or RNG")
	overlay.free()
	bar.free()
	button.free()
	scene.free()
	Preferences.set_ui_motion(original)
	await process_frame
	print("Holographic skin: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))

func verify_plain_fade(shade: Control, label: String) -> void:
	check(shade.visible and shade.get_node_or_null(Motion.ScreenReveal.NODE_NAME) == null
		and shade.has_meta("holo_window") and shade.modulate.a < 1.0, label + " opens with a plain fade")
	if shade.has_meta("holo_window"):
		shade.get_meta("holo_window").custom_step(Motion.WINDOW_OPEN_SECONDS + 0.02)
	check(shade.modulate.a == 1.0 and not shade.has_meta("holo_window"), label + " settles at ordinary fade duration")
