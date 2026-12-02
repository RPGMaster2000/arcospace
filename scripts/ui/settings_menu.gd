extends CanvasLayer

const BuildProfile = preload("res://scripts/build_profile.gd")

const Holo = preload("res://scripts/ui/holographic/skin.gd")
const HoloMotion = preload("res://scripts/ui/holographic/motion.gd")

# RESPONSIBILITY: Present audio/settings controls and pause gameplay while open.
# DOES NOT: Reset an expedition; the owning screen handles main_menu_requested.
signal cinematics_changed(enabled: bool)
signal main_menu_requested
const SunLensEffects = preload("res://scripts/presentation/star_system/sun_lens_effects.gd")
const Preferences = preload("res://scripts/ui/menu_preferences.gd")
const Presentation = preload("res://scripts/ui/encounter_presentation.gd")
var is_main_menu: bool = false
var save_quit_action: Callable
var battle_restart_notice: bool = false
var _quit_after_save: bool = false
var shade: ColorRect
var panel: PanelContainer
var close_button: Button
var music_volume: HSlider
var sfx_volume: HSlider
var music_toggle: CheckButton
var cinematics_toggle: CheckButton
var battle_vfx_toggle: CheckButton
var strategic_time_toggle: CheckButton
var ui_motion: OptionButton
var main_menu_button: Button
var quit_button: Button
# Future settings belong here; the body already scrolls on compact displays.
var extra_settings: VBoxContainer
var build_label: Label
var _margin: MarginContainer
var _column: VBoxContainer
var _settings_rows: GridContainer
var _audio_controls: VBoxContainer
var _previous_focus: Control
var _was_paused: bool = false
var _owns_pause: bool = false
var _music: Node
var _sfx: Node


func _ready() -> void:
	layer = 220
	process_mode = Node.PROCESS_MODE_ALWAYS
	_music = get_node("/root/Music")
	_sfx = get_node("/root/Sfx")
	shade = ColorRect.new()
	shade.color = Color(0, 0, 0, 0.8)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	panel = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Holo.frame("dialog"))
	shade.add_child(panel)
	_margin = MarginContainer.new()
	panel.add_child(_margin)
	_column = VBoxContainer.new()
	_column.add_theme_constant_override("separation", 14)
	_margin.add_child(_column)
	var header := HBoxContainer.new()
	_column.add_child(header)
	var title := Label.new()
	title.text = "Settings"
	title.add_theme_font_size_override("font_size", 28)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	close_button = _button("Close")
	close_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	header.add_child(close_button)
	close_button.pressed.connect(_request_dismiss)
	var scroll := ScrollContainer.new()
	scroll.follow_focus = true
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_column.add_child(scroll)
	_settings_rows = GridContainer.new()
	_settings_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_settings_rows.add_theme_constant_override("h_separation", Holo.DEFAULT.section_gap)
	_settings_rows.add_theme_constant_override("v_separation", Holo.DEFAULT.section_gap)
	scroll.add_child(_settings_rows)
	_audio_controls = VBoxContainer.new()
	_audio_controls.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_audio_controls.add_theme_constant_override("separation", Holo.DEFAULT.related_gap)
	_settings_rows.add_child(_audio_controls)
	_section(_audio_controls, "Audio")
	music_toggle = CheckButton.new()
	music_toggle.text = "Music"
	music_toggle.custom_minimum_size.y = 52
	music_toggle.add_theme_font_size_override("font_size", 22)
	_audio_controls.add_child(music_toggle)
	extra_settings = VBoxContainer.new()
	extra_settings.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	extra_settings.add_theme_constant_override("separation", Holo.DEFAULT.related_gap)
	_settings_rows.add_child(extra_settings)
	music_volume = _volume_slider("Music Volume", _music.volume, _music.set_volume)
	sfx_volume = _volume_slider("Sound Effects Volume", _sfx.volume, _sfx.set_volume)
	_section(extra_settings, "Graphics & Presentation")
	cinematics_toggle = CheckButton.new()
	cinematics_toggle.text = "Skip Cinematics"
	cinematics_toggle.custom_minimum_size.y = 52
	cinematics_toggle.add_theme_font_size_override("font_size", 22)
	cinematics_toggle.set_pressed_no_signal(Preferences.skip_cinematics())
	extra_settings.add_child(cinematics_toggle)
	cinematics_toggle.toggled.connect(func(enabled: bool):
		if Preferences.set_skip_cinematics(enabled) == OK:
			cinematics_changed.emit(enabled)
		else:
			cinematics_toggle.set_pressed_no_signal(not enabled)
			var notice := AcceptDialog.new()
			notice.dialog_text = "Could not save the cinematic preference."
			notice.process_mode = Node.PROCESS_MODE_ALWAYS
			add_child(notice)
			notice.confirmed.connect(notice.queue_free)
			notice.popup_centered(Vector2i(460, 160)))
	battle_vfx_toggle = CheckButton.new()
	battle_vfx_toggle.text = "Battle effects"
	battle_vfx_toggle.custom_minimum_size.y = 52
	battle_vfx_toggle.add_theme_font_size_override("font_size", 22)
	battle_vfx_toggle.set_pressed_no_signal(Preferences.battle_vfx())
	extra_settings.add_child(battle_vfx_toggle)
	battle_vfx_toggle.toggled.connect(func(value: bool):
		if Preferences.set_battle_vfx(value) != OK:
			battle_vfx_toggle.set_pressed_no_signal(Preferences.battle_vfx())
			var notice := AcceptDialog.new()
			notice.dialog_text = "Could not save the Battle VFX preference."
			notice.process_mode = Node.PROCESS_MODE_ALWAYS
			add_child(notice)
			notice.confirmed.connect(notice.queue_free)
			notice.popup_centered(Vector2i(460, 160)))
	strategic_time_toggle = CheckButton.new()
	strategic_time_toggle.text = "Show timed map actions"
	strategic_time_toggle.custom_minimum_size.y = 52
	strategic_time_toggle.add_theme_font_size_override("font_size", 22)
	strategic_time_toggle.tooltip_text = "Watch timed map actions unfold in real time"
	strategic_time_toggle.set_pressed_no_signal(Preferences.strategic_time_overview())
	extra_settings.add_child(strategic_time_toggle)
	strategic_time_toggle.toggled.connect(func(value: bool):
		if Preferences.set_strategic_time_overview(value) != OK:
			strategic_time_toggle.set_pressed_no_signal(Preferences.strategic_time_overview())
			var notice := AcceptDialog.new()
			notice.dialog_text = "Could not save the Strategic Time Overview preference."
			notice.process_mode = Node.PROCESS_MODE_ALWAYS
			add_child(notice)
			notice.confirmed.connect(notice.queue_free)
			notice.popup_centered(Vector2i(460, 160)))
	var motion_heading := Label.new()
	motion_heading.text = "Interface Motion"
	motion_heading.add_theme_font_size_override("font_size", Holo.DEFAULT.heading_size)
	extra_settings.add_child(motion_heading)
	ui_motion = OptionButton.new()
	ui_motion.name = "UIMotion"
	ui_motion.accessibility_name = "Interface Motion"
	ui_motion.tooltip_text = "Minimal reduces UI animation and removes decorative pulses."
	ui_motion.custom_minimum_size.y = Holo.DEFAULT.touch_height
	for profile in ["Minimal", "Standard", "Cinematic"]: ui_motion.add_item(profile)
	Presentation.action(ui_motion)
	ui_motion.select(Preferences.ui_motion())
	ui_motion.item_selected.connect(func(profile: int):
		if Preferences.set_ui_motion(profile) != OK: ui_motion.select(Preferences.ui_motion()))
	extra_settings.add_child(ui_motion)
	var lens_toggle := CheckButton.new()
	lens_toggle.text = "Experimental lens effects"
	lens_toggle.custom_minimum_size.y = 52
	lens_toggle.add_theme_font_size_override("font_size", 22)
	lens_toggle.disabled = not SunLensEffects.supported()
	lens_toggle.set_pressed_no_signal(SunLensEffects.requested and not lens_toggle.disabled)
	lens_toggle.tooltip_text = "Session only; disable to compare performance." if not lens_toggle.disabled else "Unavailable with this renderer; the sun remains visible."
	lens_toggle.toggled.connect(func(value: bool): SunLensEffects.requested = value)
	if BuildProfile.developer_tools():
		extra_settings.add_child(lens_toggle)
	else:
		lens_toggle.free()
	build_label = Label.new()
	build_label.text = "Build " + BuildProfile.version()
	build_label.add_theme_color_override("font_color", Color("9ab9cd"))
	_column.add_child(build_label)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 12)
	_column.add_child(actions)
	main_menu_button = _button("Main Menu")
	main_menu_button.disabled = is_main_menu
	main_menu_button.visible = not is_main_menu
	main_menu_button.tooltip_text = "Already in the main menu" if is_main_menu else "Return to ship selection"
	actions.add_child(main_menu_button)
	main_menu_button.pressed.connect(_request_main_menu)
	quit_button = _button("Quit Game")
	quit_button.disabled = OS.has_feature("web")
	if quit_button.disabled:
		quit_button.tooltip_text = "Close the browser tab to quit."
	actions.add_child(quit_button)
	quit_button.pressed.connect(_request_quit)
	music_toggle.toggled.connect(_music.set_enabled)
	_music.enabled_changed.connect(_sync_music)
	_sync_music(_music.enabled)
	shade.resized.connect(_fit)
	_fit()
	shade.hide()


func _section(parent: Control, caption: String) -> void:
	var heading := Label.new()
	heading.text = caption
	heading.add_theme_font_size_override("font_size", Holo.DEFAULT.heading_size)
	parent.add_child(heading)


func _volume_slider(caption: String, value: float, change: Callable) -> HSlider:
	var label := Label.new()
	label.text = caption
	label.add_theme_font_size_override("font_size", 20)
	_audio_controls.add_child(label)
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.01
	slider.value = value
	slider.custom_minimum_size = Vector2(220, 40)
	slider.tooltip_text = caption
	slider.value_changed.connect(change)
	_audio_controls.add_child(slider)
	return slider


func _button(caption: String) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size = Vector2(100, 52)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", 21)
	Presentation.action(button)
	return button


func _fit() -> void:
	var layout = preload("res://scripts/ui/battle_layout.gd")
	var safe: Rect2 = layout.safe_bounds(shade.size, layout.safe_insets(shade)).grow(-24)
	var padding := roundi(Holo.DEFAULT.padding.y) if shade.size.y < 480 else Holo.DEFAULT.section_gap
	var frame_size := panel.get_theme_stylebox("panel").get_minimum_size()
	var required_width := _audio_controls.get_combined_minimum_size().x + extra_settings.get_combined_minimum_size().x
	required_width += Holo.DEFAULT.section_gap + frame_size.x + 2 * padding + 18
	panel.size.x = minf(720, safe.size.x)
	_settings_rows.columns = 2 if panel.size.x >= required_width else 1
	for edge in ["left", "right", "top", "bottom"]:
		_margin.add_theme_constant_override("margin_" + edge, padding)
	var rows_height := _audio_controls.get_combined_minimum_size().y
	var extra_height := extra_settings.get_combined_minimum_size().y
	if _settings_rows.columns == 2:
		rows_height = maxf(rows_height, extra_height)
	else:
		rows_height += extra_height + Holo.DEFAULT.section_gap
	var chrome_height := _column.get_combined_minimum_size().y + 2 * padding + frame_size.y
	panel.size.y = minf(safe.size.y, chrome_height + rows_height + 12)
	panel.position = safe.get_center() - panel.size * 0.5


func present() -> void:
	if shade.visible:
		if HoloMotion.window_closing(shade):
			HoloMotion.open_window(shade)
			close_button.grab_focus()
		return
	_previous_focus = get_viewport().gui_get_focus_owner()
	_was_paused = get_tree().paused
	_owns_pause = true
	get_tree().paused = true
	_sync_music(_music.enabled)
	cinematics_toggle.set_pressed_no_signal(Preferences.skip_cinematics())
	battle_vfx_toggle.set_pressed_no_signal(Preferences.battle_vfx())
	strategic_time_toggle.set_pressed_no_signal(Preferences.strategic_time_overview())
	music_volume.set_value_no_signal(_music.volume)
	sfx_volume.set_value_no_signal(_sfx.volume)
	HoloMotion.open_window(shade)
	_fit()
	close_button.grab_focus()


func _request_dismiss() -> void:
	HoloMotion.close_window(shade, dismiss)


func dismiss() -> void:
	HoloMotion.reset_window(shade)
	shade.hide()
	_restore_pause()
	if is_instance_valid(_previous_focus) and _previous_focus.is_visible_in_tree():
		_previous_focus.grab_focus()


func _restore_pause() -> void:
	if _owns_pause:
		get_tree().paused = _was_paused
		_owns_pause = false


func _exit_tree() -> void:
	_restore_pause()


func _sync_music(enabled: bool) -> void:
	music_toggle.set_pressed_no_signal(enabled)


func configure_save_quit(action: Callable, in_battle: bool = false) -> void:
	save_quit_action = action
	battle_restart_notice = in_battle
	main_menu_button.text = "Save & Quit"
	main_menu_button.tooltip_text = "Return to the main menu after saving expedition progress"
	close_button.text = "Resume"


func configure_developer_testing(action: Callable) -> void:
	if not BuildProfile.developer_tools(): return
	main_menu_button.show()
	main_menu_button.disabled = false
	main_menu_button.text = "Developer Testing"
	main_menu_button.tooltip_text = "Set up an unsaved expedition test"
	main_menu_button.pressed.disconnect(_request_main_menu)
	main_menu_button.pressed.connect(func():
		dismiss()
		action.call())


func configure_test_exit(action: Callable) -> void:
	configure_save_quit(action)
	main_menu_button.text = "Exit Developer Test"
	main_menu_button.tooltip_text = "Return to the main menu without saving"


func _request_main_menu() -> void:
	if save_quit_action.is_valid():
		if battle_restart_notice:
			var notice := ConfirmationDialog.new()
			notice.dialog_text = "Your current battle will restart when you continue."
			notice.ok_button_text = "Save & Quit"
			notice.process_mode = Node.PROCESS_MODE_ALWAYS
			add_child(notice)
			notice.confirmed.connect(func(): _run_save_quit(); notice.queue_free())
			notice.canceled.connect(func(): _quit_after_save = false; notice.queue_free())
			notice.popup_centered(Vector2i(460, 160))
		else:
			_run_save_quit()
		return
	if main_menu_button.disabled:
		return
	dismiss()
	main_menu_requested.emit()


func _run_save_quit() -> void:
	var quit_after: bool = _quit_after_save
	_quit_after_save = false
	if save_quit_action.call() and quit_after:
		get_tree().quit()


func _request_quit() -> void:
	if save_quit_action.is_valid():
		_quit_after_save = true
		_request_main_menu()
	else:
		get_tree().quit()


func _input(event: InputEvent) -> void:
	if not shade.visible:
		return
	if HoloMotion.window_closing(shade):
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_cancel"):
		_request_dismiss()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_TAB:
		var controls: Array[Control] = [close_button]
		for control in _settings_rows.find_children("*", "Control", true, false):
			if control.is_visible_in_tree() and control.focus_mode == Control.FOCUS_ALL:
				if not control is BaseButton or not control.disabled:
					controls.append(control)
		if not main_menu_button.disabled:
			controls.append(main_menu_button)
		if not quit_button.disabled:
			controls.append(quit_button)
		var current: int = controls.find(get_viewport().gui_get_focus_owner())
		controls[posmod(current + (-1 if event.shift_pressed else 1), controls.size())].grab_focus()
		get_viewport().set_input_as_handled()
