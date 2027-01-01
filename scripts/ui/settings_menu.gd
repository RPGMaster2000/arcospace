extends CanvasLayer

const BuildProfile = preload("res://scripts/build_profile.gd")

const Holo = preload("res://scripts/ui/holographic/skin.gd")
const HoloMotion = preload("res://scripts/ui/holographic/motion.gd")
const Metrics = preload("res://scripts/ui/responsive_metrics.gd")

# RESPONSIBILITY: Present audio/settings controls and pause gameplay while open.
# DOES NOT: Reset an expedition; the owning screen handles main_menu_requested.
signal cinematics_changed(enabled: bool)
signal main_menu_requested
signal developer_settings_changed
const SunLensEffects = preload("res://scripts/presentation/star_system/sun_lens_effects.gd")
const Preferences = preload("res://scripts/ui/menu_preferences.gd")
const Presentation = preload("res://scripts/ui/encounter_presentation.gd")
var is_main_menu: bool = false
var save_quit_action: Callable
var battle_restart_notice: bool = false
var _quit_after_save: bool = false
var save_quit_confirmation: Control
var shade: ColorRect
var panel: PanelContainer
var close_button: Button
var music_volume: HSlider
var sfx_volume: HSlider
var music_toggle: CheckButton
var cinematics_toggle: CheckButton
var battle_vfx_toggle: CheckButton
var shield_fields_toggle: CheckButton
var cinematic_drift_toggle: CheckButton
var highlight_glow_toggle: CheckButton
var strategic_time_toggle: CheckButton
var ui_motion: OptionButton
var _paused_view: SubViewport
var graphics: OptionButton
var internal_resolution: HSlider
var _resolution_label: Label
var _resolution_auto: Button
var _resolution_dragging := false
var _adaptive: CheckButton
var card_interaction: OptionButton
const TutorialProfile = preload("res://scripts/tutorial/tutorial_profile.gd")
var skip_tutorials: CheckButton
var main_menu_button: Button
var quit_button: Button
# Future settings belong here; the body already scrolls on compact displays.
var extra_settings: VBoxContainer
var build_label: Label
var _settings_scroll: ScrollContainer
var _touch_index := -1
var _touch_origin := Vector2.ZERO
var _touch_scroll_start := 0
var _touch_gesture := 0 # 0 pending, 1 vertical scroll, 2 slider drag
var _touch_slider: HSlider
var _developer_button: Button
var _force_ftue_button: Button
var _unlock_fleet_button: Button
var _lens_toggle: CheckButton
var _grade_button: Button
var _overdrive_toggle: CheckButton
var _titania_hull_toggle: CheckButton
var _qvantor_toggle: CheckButton
var _space_toggle: CheckButton
var _ground_toggle: CheckButton
var _interface_toggle: CheckButton
var _starfront_toggle: CheckButton
var _music_preview_toggle: CheckButton
var _sound_test_button: Button
var _sound_test: Control
var _pin: VBoxContainer
var _actions: HBoxContainer
var _header: HBoxContainer
var _footer: HFlowContainer
var _advanced_controls: VBoxContainer
var _credits: VBoxContainer
var _credits_button: Button
var _volume_labels: Dictionary = {}
var _feedback: Button
var _launch_test: Callable
var _feedback_details: Callable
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
	var dialog := Holo.frame("dialog")
	dialog.frame_texture = null
	dialog.background_texture = null
	dialog.ornament = null
	dialog.bg_color = Color(0.055, 0.105, 0.16, 0.98)
	dialog.details = 1
	panel.add_theme_stylebox_override("panel", dialog)
	shade.add_child(panel)
	_margin = MarginContainer.new()
	panel.add_child(_margin)
	_column = VBoxContainer.new()
	_column.add_theme_constant_override("separation", 10)
	_margin.add_child(_column)
	_header = HBoxContainer.new()
	_column.add_child(_header)
	var title := Label.new()
	title.text = "Settings"
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_font_override("font", Presentation.UI_FONT)
	title.add_theme_color_override("font_color", Holo.DEFAULT.text)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header.add_child(title)
	var quality = get_node("/root/DisplayProfile").quality
	graphics = OptionButton.new()
	graphics.name = "Graphics"
	graphics.accessibility_name = "Graphics quality"
	graphics.tooltip_text = "Manual 3D resolution overrides preset sampling. Mobile limits 3D sampling and targets 60 or 30 FPS. High restores supersampling. Scene detail changes on next load."
	graphics.custom_minimum_size.y = Holo.DEFAULT.touch_height
	for choice in quality.TITLES: graphics.add_item("Graphics · " + choice)
	Presentation.action(graphics)
	graphics.item_selected.connect(func(value: int):
		quality.select(value)
		_sync_graphics())
	_header.add_child(graphics)
	close_button = _button("Close")
	close_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	_header.add_child(close_button)
	close_button.pressed.connect(_request_dismiss)
	_settings_scroll = ScrollContainer.new()
	_settings_scroll.follow_focus = true
	_settings_scroll.scroll_deadzone = 8
	_settings_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_settings_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_column.add_child(_settings_scroll)
	_settings_rows = GridContainer.new()
	_settings_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_settings_rows.add_theme_constant_override("h_separation", Holo.DEFAULT.section_gap)
	_settings_rows.add_theme_constant_override("v_separation", Holo.DEFAULT.section_gap)
	_settings_scroll.add_child(_settings_rows)
	_audio_controls = VBoxContainer.new()
	_audio_controls.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_audio_controls.add_theme_constant_override("separation", Holo.DEFAULT.related_gap)
	_settings_rows.add_child(_audio_controls)
	_section(_audio_controls, "Audio")
	music_toggle = CheckButton.new()
	music_toggle.text = "Music"
	music_toggle.custom_minimum_size.y = 52
	music_toggle.add_theme_font_size_override("font_size", 22)
	extra_settings = VBoxContainer.new()
	extra_settings.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	extra_settings.add_theme_constant_override("separation", Holo.DEFAULT.related_gap)
	_settings_rows.add_child(extra_settings)
	_advanced_controls = VBoxContainer.new()
	_advanced_controls.name = "DeveloperAdjustments"
	_advanced_controls.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_advanced_controls.add_theme_constant_override("separation", Holo.DEFAULT.related_gap)
	_section(_advanced_controls, "Developer adjustments")
	music_volume = _volume_slider("Music volume", _music.volume, _music.set_volume, music_toggle)
	sfx_volume = _volume_slider("Sound effects", _sfx.volume, _sfx.set_volume)
	_build_resolution_controls()
	_section(extra_settings, "Gameplay & accessibility")
	cinematics_toggle = CheckButton.new()
	cinematics_toggle.text = "Skip cinematics"
	cinematics_toggle.custom_minimum_size.y = 52
	cinematics_toggle.add_theme_font_size_override("font_size", 22)
	cinematics_toggle.set_pressed_no_signal(Preferences.skip_cinematics())
	extra_settings.add_child(cinematics_toggle)
	cinematics_toggle.toggled.connect(func(enabled: bool):
		if Preferences.set_skip_cinematics(enabled) == OK:
			cinematics_changed.emit(enabled)
		else:
			cinematics_toggle.set_pressed_no_signal(not enabled)
			_preference_error("Skip cinematics"))
	battle_vfx_toggle = CheckButton.new()
	battle_vfx_toggle.text = "Battle effects"
	battle_vfx_toggle.tooltip_text = "Disable for lower graphics load; combat rules are unchanged."
	battle_vfx_toggle.custom_minimum_size.y = 52
	battle_vfx_toggle.add_theme_font_size_override("font_size", 22)
	battle_vfx_toggle.set_pressed_no_signal(Preferences.battle_vfx())
	extra_settings.add_child(battle_vfx_toggle)
	battle_vfx_toggle.toggled.connect(func(value: bool):
		if Preferences.set_battle_vfx(value) != OK:
			battle_vfx_toggle.set_pressed_no_signal(Preferences.battle_vfx())
			_preference_error("Battle effects"))
	strategic_time_toggle = CheckButton.new()
	strategic_time_toggle.text = "Show timed map actions"
	strategic_time_toggle.custom_minimum_size.y = 52
	strategic_time_toggle.add_theme_font_size_override("font_size", 22)
	strategic_time_toggle.tooltip_text = "Watch timed map actions unfold in real time"
	strategic_time_toggle.set_pressed_no_signal(Preferences.strategic_time_overview())
	_advanced_controls.add_child(strategic_time_toggle)
	_adaptive = CheckButton.new()
	_adaptive.text = "Adaptive battle 3D · Mobile"
	_adaptive.custom_minimum_size.y = Holo.DEFAULT.touch_height
	_adaptive.toggled.connect(func(enabled: bool):
		quality.set_adaptive(enabled)
		_sync_graphics())
	_advanced_controls.add_child(_adaptive)
	strategic_time_toggle.toggled.connect(func(value: bool):
		if Preferences.set_strategic_time_overview(value) != OK:
			strategic_time_toggle.set_pressed_no_signal(Preferences.strategic_time_overview())
			_preference_error("Show timed map actions"))
	var motion_heading := Label.new()
	motion_heading.text = "Interface motion"
	motion_heading.add_theme_font_size_override("font_size", 20)
	motion_heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var motion_row := HBoxContainer.new()
	motion_row.add_theme_constant_override("separation", 10)
	_audio_controls.add_child(motion_row)
	motion_row.add_child(motion_heading)
	ui_motion = OptionButton.new()
	ui_motion.name = "UIMotion"
	ui_motion.accessibility_name = "Interface Motion"
	ui_motion.tooltip_text = "Reduced minimizes UI animation and removes decorative pulses."
	ui_motion.custom_minimum_size.y = Holo.DEFAULT.touch_height
	for profile in ["Reduced", "Standard", "Cinematic"]: ui_motion.add_item(profile)
	Presentation.action(ui_motion)
	ui_motion.select(Preferences.ui_motion())
	ui_motion.item_selected.connect(func(profile: int):
		if Preferences.set_ui_motion(profile) != OK: ui_motion.select(Preferences.ui_motion()))
	motion_row.add_child(ui_motion)
	var command = preload("res://scripts/presentation/command_presentation_director.gd")
	var pacing := OptionButton.new()
	pacing.accessibility_name = "Battle choreography"
	pacing.tooltip_text = "Battle choreography"
	pacing.custom_minimum_size.y = Holo.DEFAULT.touch_height
	for profile in command.PROFILES: pacing.add_item(profile)
	Presentation.action(pacing)
	var playback := OptionButton.new()
	playback.accessibility_name = "Battle choreography playback speed"
	playback.tooltip_text = "Battle choreography playback speed"
	playback.custom_minimum_size.y = Holo.DEFAULT.touch_height
	for speed in command.SPEED_LABELS: playback.add_item(speed)
	Presentation.action(playback)
	var command_label := Label.new()
	command_label.text = "Battle choreography"
	extra_settings.add_child(command_label)
	var choreography_row := HBoxContainer.new()
	extra_settings.add_child(choreography_row)
	pacing.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	choreography_row.add_child(pacing)
	choreography_row.add_child(playback)
	var saved := Preferences.command_presentation()
	pacing.select(saved.x)
	playback.select(saved.y)
	var save := func(_index: int):
		if Preferences.set_command_presentation(Vector2i(pacing.selected, playback.selected)) != OK:
			var previous := Preferences.command_presentation()
			pacing.select(previous.x)
			playback.select(previous.y)
	pacing.item_selected.connect(save)
	playback.item_selected.connect(save)
	cinematic_drift_toggle = CheckButton.new()
	cinematic_drift_toggle.name = "CinematicDrift"
	cinematic_drift_toggle.text = "Camera Drift"
	cinematic_drift_toggle.tooltip_text = "Slow battlefield camera motion. Reduced Interface Motion pauses it."
	cinematic_drift_toggle.custom_minimum_size.y = Holo.DEFAULT.touch_height
	cinematic_drift_toggle.set_pressed_no_signal(Preferences.cinematic_drift())
	cinematic_drift_toggle.toggled.connect(func(enabled: bool):
		if Preferences.set_cinematic_drift(enabled) != OK:
			cinematic_drift_toggle.set_pressed_no_signal(Preferences.cinematic_drift()))
	_audio_controls.add_child(cinematic_drift_toggle)
	shield_fields_toggle = CheckButton.new()
	shield_fields_toggle.name = "ShieldFields"
	shield_fields_toggle.text = "Static Shield Visuals"
	shield_fields_toggle.tooltip_text = "Show a faint field around operational shields. Weapon impacts retain their feedback."
	shield_fields_toggle.custom_minimum_size.y = Holo.DEFAULT.touch_height
	shield_fields_toggle.set_pressed_no_signal(Preferences.shield_fields())
	shield_fields_toggle.toggled.connect(func(enabled: bool):
		if Preferences.set_shield_fields(enabled) != OK:
			shield_fields_toggle.set_pressed_no_signal(Preferences.shield_fields()))
	_audio_controls.add_child(shield_fields_toggle)
	highlight_glow_toggle = CheckButton.new()
	highlight_glow_toggle.name = "HighlightGlow"
	highlight_glow_toggle.text = "Bloom"
	highlight_glow_toggle.tooltip_text = "Optical glow around bright battlefield highlights. Android uses a restrained preset."
	highlight_glow_toggle.custom_minimum_size.y = Holo.DEFAULT.touch_height
	highlight_glow_toggle.set_pressed_no_signal(Preferences.highlight_glow())
	highlight_glow_toggle.toggled.connect(func(enabled: bool):
		if Preferences.set_highlight_glow(enabled) != OK:
			highlight_glow_toggle.set_pressed_no_signal(Preferences.highlight_glow()))
	_audio_controls.add_child(highlight_glow_toggle)
	var free_rotation := CheckButton.new()
	free_rotation.name = "StarfrontFreeRotation"
	free_rotation.text = "Free Starfront camera rotation"
	free_rotation.tooltip_text = "Allow two-finger twist and tilt of the Starfront overview. Off by default. Zoom and pan always work."
	free_rotation.custom_minimum_size.y = Holo.DEFAULT.touch_height
	Presentation.action(free_rotation)
	free_rotation.set_pressed_no_signal(Preferences.starfront_free_rotation())
	free_rotation.toggled.connect(func(enabled: bool):
		if Preferences.set_starfront_free_rotation(enabled) != OK:
			free_rotation.set_pressed_no_signal(Preferences.starfront_free_rotation()))
	_advanced_controls.add_child(free_rotation)
	var card_heading := Label.new()
	card_heading.text = "Card input"
	card_heading.add_theme_font_size_override("font_size", 20)
	card_heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var card_row := HBoxContainer.new()
	card_row.add_theme_constant_override("separation", 10)
	extra_settings.add_child(card_row)
	card_row.add_child(card_heading)
	card_interaction = OptionButton.new()
	card_interaction.name = "CardInteraction"
	card_interaction.accessibility_name = "Card Interaction"
	card_interaction.tooltip_text = "Tactical Selection opens a forecast before committing. Direct Play uses the existing tap and hold controls."
	card_interaction.custom_minimum_size.y = Holo.DEFAULT.touch_height
	for choice in ["Tactical Selection", "Direct Play"]: card_interaction.add_item(choice)
	Presentation.action(card_interaction)
	card_interaction.select(Preferences.card_interaction())
	card_interaction.item_selected.connect(func(value: int):
		if Preferences.set_card_interaction(value) != OK: card_interaction.select(Preferences.card_interaction()))
	card_row.add_child(card_interaction)
	skip_tutorials = CheckButton.new()
	skip_tutorials.text = "Skip Tutorials"
	skip_tutorials.custom_minimum_size.y = Holo.DEFAULT.touch_height
	skip_tutorials.tooltip_text = "Turn off guided lessons and make all six ships available."
	Presentation.action(skip_tutorials)
	skip_tutorials.set_pressed_no_signal(TutorialProfile.skipped())
	skip_tutorials.toggled.connect(func(skip_enabled: bool): TutorialProfile.skip(skip_enabled))
	extra_settings.add_child(skip_tutorials)
	_lens_toggle = CheckButton.new()
	_lens_toggle.text = "Lens Effects"
	_lens_toggle.custom_minimum_size.y = Holo.DEFAULT.touch_height
	_lens_toggle.add_theme_font_size_override("font_size", 22)
	_lens_toggle.disabled = not SunLensEffects.supported()
	_lens_toggle.toggled.connect(func(value: bool):
		if Preferences.set_lens_effects(value) == OK:
			SunLensEffects.requested = value
		else:
			_lens_toggle.set_pressed_no_signal(Preferences.lens_effects()))
	_audio_controls.add_child(_lens_toggle)
	_overdrive_toggle = CheckButton.new()
	_overdrive_toggle.text = "Resource Overdrive"
	_overdrive_toggle.custom_minimum_size.y = Holo.DEFAULT.touch_height
	_overdrive_toggle.toggled.connect(func(value: bool):
		BuildProfile.set_overdrive(value)
		developer_settings_changed.emit())
	_advanced_controls.add_child(_overdrive_toggle)
	if is_main_menu:
		_titania_hull_toggle = CheckButton.new()
		_titania_hull_toggle.name = "TitaniaHullPreview"
		_titania_hull_toggle.text = "Test Titania: Original Hull Doctrine"
		_titania_hull_toggle.tooltip_text = "Select Titania and launch an unsaved Developer Test with 40 Hull and 3-Hull Reclamation. Fresh normal expeditions use 34 Hull and 2-Hull Reclamation."
		_titania_hull_toggle.custom_minimum_size.y = Holo.DEFAULT.touch_height
		Presentation.action(_titania_hull_toggle)
		_titania_hull_toggle.toggled.connect(func(value: bool): BuildProfile.set_titania_hull(value))
		_advanced_controls.add_child(_titania_hull_toggle)
	_qvantor_toggle = CheckButton.new()
	_qvantor_toggle.name = "QvantorAudioPreview"
	_qvantor_toggle.text = "Experimental sound effects"
	_qvantor_toggle.tooltip_text = "Compare curated Qvantor sound effects with the original audio. Music and sound effect volume are unchanged."
	_qvantor_toggle.custom_minimum_size.y = Holo.DEFAULT.touch_height
	Presentation.action(_qvantor_toggle)
	_qvantor_toggle.toggled.connect(func(value: bool):
		if _sfx.set_qvantor_preview(value) != OK:
			_qvantor_toggle.set_pressed_no_signal(_sfx.qvantor_preview_requested()))
	_advanced_controls.add_child(_qvantor_toggle)
	_space_toggle = CheckButton.new()
	_space_toggle.name = "GDCSpacePreview"
	_space_toggle.text = "GDC Space Combat SFX"
	_space_toggle.tooltip_text = "Developer A/B: disable the standard space battle bank to compare stock sounds."
	_space_toggle.custom_minimum_size.y = Holo.DEFAULT.touch_height
	Presentation.action(_space_toggle)
	_space_toggle.toggled.connect(func(value: bool):
		if _sfx.set_space_preview(value) != OK:
			_space_toggle.set_pressed_no_signal(_sfx.space_requested()))
	_advanced_controls.add_child(_space_toggle)
	_ground_toggle = CheckButton.new()
	_ground_toggle.name = "GDCGroundPreview"
	_ground_toggle.text = "GDC Planetary Assault SFX"
	_ground_toggle.tooltip_text = "Developer A/B: compare stock ground combat sounds."
	_ground_toggle.custom_minimum_size.y = Holo.DEFAULT.touch_height
	Presentation.action(_ground_toggle)
	_ground_toggle.toggled.connect(func(value: bool):
		if _sfx.set_ground_preview(value) != OK:
			_ground_toggle.set_pressed_no_signal(_sfx.ground_requested()))
	_advanced_controls.add_child(_ground_toggle)
	_interface_toggle = CheckButton.new()
	_interface_toggle.name = "GDCInterfacePreview"
	_interface_toggle.text = "GDC User Interface SFX"
	_interface_toggle.tooltip_text = "Developer A/B: compare stock interface audio."
	_interface_toggle.custom_minimum_size.y = Holo.DEFAULT.touch_height
	Presentation.action(_interface_toggle)
	_interface_toggle.toggled.connect(func(value: bool):
		if _sfx.set_interface_preview(value) != OK:
			_interface_toggle.set_pressed_no_signal(_sfx.interface_requested()))
	_advanced_controls.add_child(_interface_toggle)
	_starfront_toggle = CheckButton.new()
	_starfront_toggle.name = "GDCStarfrontPreview"
	_starfront_toggle.text = "GDC Starfront Interaction SFX"
	_starfront_toggle.tooltip_text = "Developer A/B: compare stock Starfront audio."
	_starfront_toggle.custom_minimum_size.y = Holo.DEFAULT.touch_height
	Presentation.action(_starfront_toggle)
	_starfront_toggle.toggled.connect(func(value: bool):
		if _sfx.set_starfront_preview(value) != OK:
			_starfront_toggle.set_pressed_no_signal(_sfx.starfront_requested()))
	_advanced_controls.add_child(_starfront_toggle)
	_music_preview_toggle = CheckButton.new()
	_music_preview_toggle.name = "LicensedMusicPreview"
	_music_preview_toggle.text = "Owner Boss Music Audition"
	_music_preview_toggle.tooltip_text = "Audition the unapproved separate boss track on the owner device only. Standard music is always available when installed."
	_music_preview_toggle.custom_minimum_size.y = Holo.DEFAULT.touch_height
	Presentation.action(_music_preview_toggle)
	_music_preview_toggle.toggled.connect(func(value: bool):
		if _music.set_preview(value) != OK:
			_music_preview_toggle.set_pressed_no_signal(_music.preview_requested()))
	_music.preview_changed.connect(func(value: bool): _music_preview_toggle.set_pressed_no_signal(value))
	_advanced_controls.add_child(_music_preview_toggle)
	_sound_test_button = _button("Sound Test")
	_sound_test_button.name = "SoundTest"
	_sound_test_button.tooltip_text = "Listen to each installed mapped sound and soundtrack take without changing gameplay or preferences."
	_sound_test_button.pressed.connect(_open_sound_test)
	_advanced_controls.add_child(_sound_test_button)
	_grade_button = _button("Cinematic Grade Lab")
	_grade_button.tooltip_text = "Live scene-only color grading, local presets and before/after captures."
	_grade_button.pressed.connect(func():
		dismiss()
		get_node("/root/CinematicGrade").open_panel())
	_advanced_controls.add_child(_grade_button)
	_force_ftue_button = _button("Force FTUE (Reset Tutorials)")
	_force_ftue_button.tooltip_text = "Reset tutorial history and lock the fleet to Endeavour. Start a new expedition to test onboarding. Existing expedition saves are not changed by this button."
	_force_ftue_button.pressed.connect(_force_ftue)
	_advanced_controls.add_child(_force_ftue_button)
	if is_main_menu:
		_unlock_fleet_button = _button("Unlock All Ships")
		_unlock_fleet_button.name = "UnlockTestFleet"
		_unlock_fleet_button.tooltip_text = "Unlock all six ships without skipping lessons or marking the opening complete. Force FTUE locks the fleet again."
		_unlock_fleet_button.pressed.connect(_unlock_test_fleet)
		_advanced_controls.add_child(_unlock_fleet_button)
	extra_settings.add_child(_advanced_controls)
	if is_main_menu:
		_credits = VBoxContainer.new()
		_credits.name = "Credits"
		_credits.add_theme_constant_override("separation", 5)
		_audio_controls.add_child(_credits)
		_credits.hide()
		_section(_credits, "Credits")
		var credit := Label.new()
		credit.text = "Tarantula Reach and Iris Veil imagery\nNASA, ESA, CSA, and STScI · CC BY 4.0"
		credit.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_credits.add_child(credit)
		var source := LinkButton.new()
		source.text = "Tarantula Nebula source"
		source.uri = "https://esawebb.org/images/weic2212a/"
		source.custom_minimum_size.y = Holo.DEFAULT.touch_height
		_credits.add_child(source)
		var cliffs := LinkButton.new()
		cliffs.text = "Cosmic Cliffs source"
		cliffs.uri = "https://esawebb.org/images/weic2205a/"
		cliffs.custom_minimum_size.y = Holo.DEFAULT.touch_height
		_credits.add_child(cliffs)
		var music_credit := Label.new()
		music_credit.text = "Music by alkakrab · Chris (Torone) CB · Zhanko. Torone Sci-Fi loops: CC BY 4.0; gain adjusted and encoded to Vorbis."
		music_credit.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_credits.add_child(music_credit)
		for entry in [
			["Alkakrab soundtrack", "https://alkakrab.itch.io/free-sci-fi-game-music-pack"],
			["Torone soundtrack", "https://torone.itch.io/music-loops-pack-2-sci-fi"],
			["Creative Commons Attribution 4.0", "https://creativecommons.org/licenses/by/4.0/"],
			["Zhanko soundtrack", "https://zhankoepic.itch.io/epic-battle-music-pack-customizable-stems-for-game-devs"]
		]:
			var music_link := LinkButton.new()
			music_link.text = entry[0]
			music_link.uri = entry[1]
			music_link.custom_minimum_size.y = Holo.DEFAULT.touch_height
			_credits.add_child(music_link)
	_pin = preload("res://scripts/ui/developer_pin.gd").new()
	_column.add_child(_pin)
	_pin.hide()
	_pin.cancelled.connect(_close_pin)
	_pin.unlocked.connect(func():
		_close_pin()
		developer_settings_changed.emit())
	_footer = HFlowContainer.new()
	_footer.name = "SettingsFooter"
	_footer.add_theme_constant_override("h_separation", 8)
	_footer.add_theme_constant_override("v_separation", 5)
	_column.add_child(_footer)
	build_label = Label.new()
	build_label.add_theme_font_size_override("font_size", 15)
	build_label.size_flags_horizontal = Control.SIZE_SHRINK_END
	build_label.text = "Build " + BuildProfile.identification()
	build_label.add_theme_color_override("font_color", Color("9ab9cd"))
	build_label.tooltip_text = "Include this build, your device and the steps to reproduce when reporting feedback."
	_header.add_child(build_label)
	_header.move_child(build_label, 1)
	_feedback = _footer_button("Copy Feedback")
	_feedback.accessibility_name = "Copy Feedback Details"
	_feedback.tooltip_text = "Copy build, platform and current run details for a bug report."
	_feedback.pressed.connect(func():
		var details := "Build " + BuildProfile.identification()
		if _feedback_details.is_valid(): details += "\n" + str(_feedback_details.call())
		DisplayServer.clipboard_set(details)
		_feedback.text = "Details Copied")
	_footer.add_child(_feedback)
	if is_main_menu:
		_credits_button = _footer_button("Credits")
		_footer.add_child(_credits_button)
		_credits_button.pressed.connect(func():
			_credits.visible = not _credits.visible
			_credits_button.text = "Close Credits" if _credits.visible else "Credits"
			_fit())
	_developer_button = _footer_button("Developer Access")
	_developer_button.pressed.connect(_toggle_developer_access)
	_footer.add_child(_developer_button)
	_actions = HBoxContainer.new()
	_actions.add_theme_constant_override("separation", 8)
	_actions.size_flags_horizontal = Control.SIZE_SHRINK_END
	_footer.add_child(_actions)
	main_menu_button = _button("Main Menu")
	main_menu_button.disabled = is_main_menu
	main_menu_button.visible = not is_main_menu
	main_menu_button.tooltip_text = "Already in the main menu" if is_main_menu else "Return to ship selection"
	_actions.add_child(main_menu_button)
	main_menu_button.pressed.connect(_request_main_menu)
	quit_button = _button("Quit Game")
	quit_button.disabled = OS.has_feature("web")
	quit_button.visible = not quit_button.disabled
	_actions.add_child(quit_button)
	quit_button.pressed.connect(_request_quit)
	music_toggle.toggled.connect(_music.set_enabled)
	_music.enabled_changed.connect(_sync_music)
	_sync_music(_music.enabled)
	shade.resized.connect(_fit)
	get_window().size_changed.connect(_fit)
	_refresh_developer_controls()
	_fit()
	shade.hide()


func _section(parent: Control, caption: String) -> void:
	var heading := Label.new()
	heading.text = caption.to_upper()
	heading.add_theme_font_override("font", Presentation.UI_FONT)
	heading.add_theme_color_override("font_color", Holo.DEFAULT.edge)
	heading.add_theme_font_size_override("font_size", 20)
	parent.add_child(heading)


func _build_resolution_controls() -> void:
	_section(_audio_controls, "Graphics")
	var row := HBoxContainer.new()
	_audio_controls.add_child(row)
	var caption := Label.new()
	caption.text = "Internal 3D resolution"
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	caption.add_theme_font_size_override("font_size", 20)
	row.add_child(caption)
	_resolution_label = Label.new()
	_resolution_label.add_theme_color_override("font_color", Holo.DEFAULT.edge)
	_resolution_label.add_theme_font_size_override("font_size", 20)
	row.add_child(_resolution_label)
	_resolution_auto = _button("Auto")
	_resolution_auto.custom_minimum_size.x = 70
	_resolution_auto.size_flags_horizontal = Control.SIZE_SHRINK_END
	_resolution_auto.tooltip_text = "Restore the original scene and graphics preset sampling"
	row.add_child(_resolution_auto)
	_resolution_auto.pressed.connect(func(): _choose_resolution(0))
	internal_resolution = HSlider.new()
	internal_resolution.name = "InternalResolution"
	internal_resolution.accessibility_name = "Internal 3D resolution"
	internal_resolution.min_value = 33
	internal_resolution.max_value = 150
	internal_resolution.step = 1
	internal_resolution.scrollable = false
	internal_resolution.custom_minimum_size = Vector2(220, Holo.DEFAULT.touch_height)
	internal_resolution.tooltip_text = "33–150% of the 3D viewport resolution; menus and HUD are unchanged. Apply on release."
	_audio_controls.add_child(internal_resolution)
	internal_resolution.drag_started.connect(func(): _resolution_dragging = true)
	internal_resolution.drag_ended.connect(func(_changed: bool):
		_resolution_dragging = false
		_choose_resolution(roundi(internal_resolution.value)))
	internal_resolution.value_changed.connect(func(value: float):
		_resolution_label.text = "%d%%" % roundi(value)
		if not _resolution_dragging and _touch_slider != internal_resolution:
			_choose_resolution(roundi(value)))

func _sync_resolution() -> void:
	var quality = get_node("/root/DisplayProfile").quality
	var percent: int = quality.resolution_percent
	internal_resolution.set_value_no_signal(100 if percent == 0 else percent)
	_resolution_label.text = "Auto" if percent == 0 else "%d%%" % percent
	_resolution_auto.disabled = percent == 0

func _choose_resolution(percent: int) -> void:
	var quality = get_node("/root/DisplayProfile").quality
	if quality.select_resolution(percent) != OK: _preference_error("Internal 3D resolution")
	_sync_graphics()


func _volume_slider(caption: String, value: float, change: Callable, toggle: CheckButton = null) -> HSlider:
	var row := HBoxContainer.new()
	_audio_controls.add_child(row)
	if toggle != null:
		toggle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(toggle)
	else:
		var label := Label.new()
		label.text = caption
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.add_theme_font_size_override("font_size", 20)
		row.add_child(label)
	var percentage := Label.new()
	percentage.add_theme_color_override("font_color", Holo.DEFAULT.edge)
	percentage.add_theme_font_size_override("font_size", 20)
	row.add_child(percentage)
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.01
	slider.value = value
	slider.custom_minimum_size = Vector2(220, 40)
	slider.tooltip_text = caption
	slider.value_changed.connect(change)
	slider.value_changed.connect(func(v: float): percentage.text = "%d%%" % roundi(v * 100.0))
	percentage.text = "%d%%" % roundi(value * 100.0)
	_volume_labels[slider] = percentage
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


func _footer_button(caption: String) -> Button:
	var button := _button(caption)
	button.size_flags_horizontal = Control.SIZE_SHRINK_END
	button.custom_minimum_size = Vector2(0, 40)
	button.add_theme_font_size_override("font_size", 16)
	var quiet := Holo.frame("compact")
	quiet.bg_color = Color(0.06, 0.12, 0.18, 0.55)
	quiet.border_color = Color(Holo.DEFAULT.edge, 0.28)
	quiet.shadow_size = 0
	quiet.details = 0
	button.add_theme_stylebox_override("normal", quiet)
	return button


func _fit() -> void:
	# A deferred fit/resize can arrive after this menu's scene is detached.
	if not is_instance_valid(shade) or not shade.is_inside_tree() or not is_instance_valid(shade.get_window()): return
	var layout = preload("res://scripts/ui/battle_layout.gd")
	var metrics = Metrics.from_control(shade)
	var safe: Rect2 = layout.safe_bounds(shade.size, layout.safe_insets(shade)).grow(-24)
	# Scale typography and touch areas against the physical output, not merely
	# the logical 1280x720 canvas. Keep developer PIN's own layout separate.
	for control in [_header, _settings_rows, _footer]:
		for child in control.find_children("*", "Control", true, false):
			if child is Label or child is BaseButton or child is LinkButton:
				if not child.has_meta("settings_font"):
					child.set_meta("settings_font", child.get_theme_font_size("font_size"))
				var preferred: int = child.get_meta("settings_font")
				var minimum := 13.0 if child == build_label else Metrics.ESSENTIAL_PIXELS
				child.add_theme_font_size_override("font_size", metrics.font_pixels(preferred, minimum))
				child.add_theme_font_override("font", Presentation.UI_FONT)
			if child is BaseButton or child is LinkButton or child is HSlider:
				child.custom_minimum_size.y = metrics.action_height(42.0)
	var padding := roundi(Holo.DEFAULT.padding.y) if metrics.mode == Metrics.Mode.COMPACT else Holo.DEFAULT.section_gap
	var frame_size := panel.get_theme_stylebox("panel").get_minimum_size()
	var required_width := _audio_controls.get_combined_minimum_size().x + extra_settings.get_combined_minimum_size().x
	required_width += Holo.DEFAULT.section_gap + frame_size.x + 2 * padding + 18
	panel.size.x = minf(1180.0 if metrics.mode == Metrics.Mode.COMPACT else 940.0, safe.size.x)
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
	if _pin.visible: rows_height = 0.0
	panel.size.y = minf(safe.size.y, chrome_height + rows_height + 12)
	panel.position = safe.get_center() - panel.size * 0.5


func present() -> void:
	if shade.visible:
		if HoloMotion.window_closing(shade):
			HoloMotion.open_window(shade)
			close_button.grab_focus()
		return
	if BuildProfile.developer_tools(): get_node("/root/DisplayProfile").capture.configure(self)
	_previous_focus = get_viewport().gui_get_focus_owner()
	_was_paused = get_tree().paused
	_owns_pause = true
	get_tree().paused = true
	_park_background()
	_refresh_developer_controls()
	_feedback.text = "Copy Feedback"
	if is_instance_valid(_credits):
		_credits.hide()
		_credits_button.text = "Credits"
	_sync_music(_music.enabled)
	cinematics_toggle.set_pressed_no_signal(Preferences.skip_cinematics())
	battle_vfx_toggle.set_pressed_no_signal(Preferences.battle_vfx())
	shield_fields_toggle.set_pressed_no_signal(Preferences.shield_fields())
	cinematic_drift_toggle.set_pressed_no_signal(Preferences.cinematic_drift())
	highlight_glow_toggle.set_pressed_no_signal(Preferences.highlight_glow())
	strategic_time_toggle.set_pressed_no_signal(Preferences.strategic_time_overview())
	card_interaction.select(Preferences.card_interaction())
	skip_tutorials.set_pressed_no_signal(TutorialProfile.skipped())
	music_volume.set_value_no_signal(_music.volume)
	sfx_volume.set_value_no_signal(_sfx.volume)
	for slider in _volume_labels:
		_volume_labels[slider].text = "%d%%" % roundi(slider.value * 100.0)
	HoloMotion.open_window(shade)
	_fit()
	close_button.grab_focus()
	# Reopen on the audio section even after scrolling to a lower slider.
	# An interrupted close above preserves the current reading position.
	_settings_scroll.scroll_vertical = 0


func _request_dismiss() -> void:
	if is_instance_valid(_sound_test):
		_sound_test.close()
		return
	if _save_confirmation_open():
		save_quit_confirmation.cancel()
		return
	if _pin.visible:
		_close_pin()
		return
	HoloMotion.close_window(shade, dismiss)


func dismiss() -> void:
	if is_instance_valid(_sound_test): _sound_test.close()
	_touch_index = -1
	_touch_slider = null
	_resolution_dragging = false
	_sync_resolution()
	if _save_confirmation_open(): save_quit_confirmation.cancel()
	if _pin.visible: _close_pin()
	HoloMotion.reset_window(shade)
	shade.hide()
	_restore_pause()
	if is_instance_valid(_previous_focus) and _previous_focus.is_visible_in_tree():
		_previous_focus.grab_focus()


# Tree pause stops simulation but UPDATE_ALWAYS still submits the entire
# battlefield. Keep the last frame and repaint once on resize or resampling.
# Never acquire an already parked map, hit-stop or preview viewport.
func _park_background() -> void:
	var scene := get_tree().current_scene
	if not is_instance_valid(scene) or not scene.has_method("profile_target"): return
	var target: Dictionary = scene.profile_target()
	var view: SubViewport = target.get("viewport")
	if not is_instance_valid(view) or view.render_target_update_mode != SubViewport.UPDATE_ALWAYS: return
	_paused_view = view
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	view.size_changed.connect(_refresh_background)
	get_node("/root/DisplayProfile").quality.changed.connect(_refresh_background)


func _refresh_background() -> void:
	if is_instance_valid(_paused_view):
		_paused_view.render_target_update_mode = SubViewport.UPDATE_ONCE


func _restore_pause() -> void:
	if is_instance_valid(_paused_view):
		_paused_view.size_changed.disconnect(_refresh_background)
		_paused_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_paused_view = null
	var display := get_node_or_null("/root/DisplayProfile")
	if display != null and display.quality.changed.is_connected(_refresh_background):
		display.quality.changed.disconnect(_refresh_background)
	if _owns_pause:
		get_tree().paused = _was_paused
		_owns_pause = false


func _exit_tree() -> void:
	_restore_pause()


func _sync_music(enabled: bool) -> void:
	music_toggle.set_pressed_no_signal(enabled)


func _preference_error(setting: String) -> void:
	var notice := Presentation.storage_notice()
	notice.dialog_text = "Could not save the change to %s. Try again." % setting
	add_child(notice)
	notice.visibility_changed.connect(func():
		if not notice.visible: notice.queue_free())
	notice.popup_centered(Vector2i(520, 180))


func configure_save_quit(action: Callable, in_battle: bool = false) -> void:
	save_quit_action = action
	battle_restart_notice = in_battle
	main_menu_button.text = "Save & Quit"
	main_menu_button.tooltip_text = "Return to the main menu after saving expedition progress"
	close_button.text = "Resume"


func configure_developer_testing(action: Callable) -> void:
	_launch_test = action
	main_menu_button.text = "Developer Testing"
	main_menu_button.tooltip_text = "Set up an unsaved expedition test"
	_refresh_developer_controls()


func configure_feedback(details: Callable) -> void:
	_feedback_details = details
	_feedback.show()
	if is_instance_valid(panel): _fit.call_deferred()


func _sync_graphics() -> void:
	var quality = get_node("/root/DisplayProfile").quality
	graphics.select(quality.preset)
	_adaptive.disabled = not quality.mobile() or quality.resolution_percent != 0
	_adaptive.set_pressed_no_signal(quality.adaptive)
	_sync_resolution()


func _refresh_developer_controls() -> void:
	if not BuildProfile.developer_tools() and is_instance_valid(_sound_test): _sound_test.close()
	if not BuildProfile.developer_tools(): get_node("/root/DisplayProfile").quality.set_adaptive(false)
	_sync_graphics()
	var enabled := BuildProfile.developer_tools()
	_advanced_controls.visible = enabled
	_grade_button.visible = enabled
	get_node("/root/CinematicGrade").settings_access_changed()
	highlight_glow_toggle.set_pressed_no_signal(Preferences.highlight_glow())
	_lens_toggle.set_pressed_no_signal(Preferences.lens_effects())
	_sfx.refresh_qvantor_access()
	_space_toggle.visible = enabled
	_space_toggle.set_pressed_no_signal(_sfx.space_requested())
	_ground_toggle.visible = enabled
	_ground_toggle.set_pressed_no_signal(_sfx.ground_requested())
	_interface_toggle.visible = enabled
	_interface_toggle.set_pressed_no_signal(_sfx.interface_requested())
	_starfront_toggle.visible = enabled
	_starfront_toggle.set_pressed_no_signal(_sfx.starfront_requested())
	_music.refresh_preview_access()
	_music_preview_toggle.visible = enabled
	_music_preview_toggle.set_pressed_no_signal(_music.preview_requested())
	_qvantor_toggle.visible = enabled
	_qvantor_toggle.set_pressed_no_signal(_sfx.qvantor_preview_requested())
	_overdrive_toggle.visible = enabled
	_overdrive_toggle.set_pressed_no_signal(BuildProfile.overdrive_enabled())
	if is_instance_valid(_titania_hull_toggle):
		_titania_hull_toggle.set_pressed_no_signal(BuildProfile.titania_hull_enabled())
	_developer_button.text = "Lock Developer Settings" if enabled else "Developer Access"
	_force_ftue_button.visible = enabled and is_main_menu and not "--playtest" in OS.get_cmdline_user_args()
	if is_instance_valid(_unlock_fleet_button):
		_unlock_fleet_button.visible = enabled
		_refresh_fleet_button()
	if _launch_test.is_valid():
		main_menu_button.visible = enabled
		main_menu_button.disabled = not enabled


func _open_sound_test() -> void:
	if not BuildProfile.developer_tools() or not shade.visible or is_instance_valid(_sound_test): return
	_sound_test = preload("res://scripts/ui/sound_test.gd").new()
	_sound_test.closed.connect(_close_sound_test)
	panel.hide()
	shade.add_child(_sound_test)


func _close_sound_test() -> void:
	_sound_test = null
	if is_instance_valid(panel):
		panel.show()
		_fit()
		if _sound_test_button.is_visible_in_tree(): _sound_test_button.grab_focus()


func _force_ftue() -> void:
	if not BuildProfile.developer_tools() or not is_main_menu or "--playtest" in OS.get_cmdline_user_args(): return
	if TutorialProfile.reset_for_testing() != OK:
		_force_ftue_button.text = "FTUE reset failed — retry"
		return
	skip_tutorials.set_pressed_no_signal(false)
	_force_ftue_button.text = "FTUE reset — start new expedition"
	_refresh_fleet_button()


func _refresh_fleet_button() -> void:
	if not is_instance_valid(_unlock_fleet_button): return
	_unlock_fleet_button.disabled = TutorialProfile.fleet_unlocked()
	_unlock_fleet_button.text = "All Ships Unlocked" if _unlock_fleet_button.disabled else "Unlock All Ships"


func _unlock_test_fleet() -> void:
	if not BuildProfile.developer_tools() or not is_main_menu: return
	if TutorialProfile.unlock_fleet_for_testing() != OK:
		_unlock_fleet_button.text = "Fleet unlock could not save — retry"
		return
	_refresh_fleet_button()


func _toggle_developer_access() -> void:
	if BuildProfile.developer_tools():
		BuildProfile.lock()
		get_node("/root/DisplayProfile").capture.lock()
		_refresh_developer_controls()
		developer_settings_changed.emit()
		_fit()
		return
	_header.hide()
	_settings_scroll.hide()
	_actions.hide()
	_footer.hide()
	_pin.begin()
	_fit()


func _close_pin() -> void:
	if BuildProfile.developer_tools(): get_node("/root/DisplayProfile").capture.configure(self)
	_pin.hide()
	_pin.entry.clear()
	_header.show()
	_settings_scroll.show()
	_actions.show()
	_footer.show()
	_feedback.show()
	_refresh_developer_controls()
	_fit()
	_developer_button.grab_focus()


func configure_test_exit(action: Callable) -> void:
	configure_save_quit(action)
	main_menu_button.text = "Exit Developer Test"
	main_menu_button.tooltip_text = "Return to the main menu without saving"


func _save_confirmation_open() -> bool:
	return is_instance_valid(save_quit_confirmation) and save_quit_confirmation.is_visible_in_tree()


func _request_main_menu() -> void:
	if _save_confirmation_open(): return
	if _launch_test.is_valid():
		if BuildProfile.developer_tools() and not _pin.visible:
			dismiss()
			_launch_test.call()
		return
	if save_quit_action.is_valid():
		if battle_restart_notice:
			if not is_instance_valid(save_quit_confirmation):
				save_quit_confirmation = preload("res://scripts/ui/replace_expedition_dialog.gd").new()
				shade.add_child(save_quit_confirmation)
				save_quit_confirmation.confirmed.connect(_run_save_quit)
				save_quit_confirmation.canceled.connect(func(): _quit_after_save = false)
			save_quit_confirmation.present_save_quit(_quit_after_save)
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
	if _save_confirmation_open(): return
	if save_quit_action.is_valid():
		_quit_after_save = true
		_request_main_menu()
	else:
		get_tree().quit()


# Delay touch activation until release. A vertical swipe beginning on a
# switch, option or slider belongs to the scroll body, never to the setting.
func _route_settings_touch(event: InputEvent) -> bool:
	if not _settings_scroll.is_visible_in_tree() or _pin.visible:
		return false
	var body_rect := _settings_scroll.get_global_rect()
	if event is InputEventMouseButton or event is InputEventMouseMotion:
		if event.device == InputEvent.DEVICE_ID_EMULATION and (_touch_index >= 0 or body_rect.has_point(event.position)):
			get_viewport().set_input_as_handled()
			return true
		return false
	if event is InputEventScreenTouch:
		if event.pressed and _touch_index < 0 and body_rect.has_point(event.position):
			_touch_index = event.index
			_touch_origin = event.position
			_touch_scroll_start = _settings_scroll.scroll_vertical
			_touch_gesture = 0
			_touch_slider = null
			for slider in [music_volume, sfx_volume, internal_resolution]:
				if slider.is_visible_in_tree() and slider.get_global_rect().has_point(event.position):
					_touch_slider = slider
			get_viewport().set_input_as_handled()
			return true
		if event.index == _touch_index and not event.pressed:
			var tap: bool = _touch_gesture == 0 and not event.canceled and event.position.distance_to(_touch_origin) < 10.0 and body_rect.has_point(event.position)
			var adjust_resolution := _touch_slider == internal_resolution and _touch_gesture == 2
			_touch_index = -1
			_touch_slider = null
			get_viewport().set_input_as_handled()
			if adjust_resolution:
				if event.canceled: _sync_resolution()
				else: _choose_resolution(roundi(internal_resolution.value))
			if tap: _dispatch_settings_tap.call_deferred(event.position)
			return true
	elif event is InputEventScreenDrag and event.index == _touch_index:
		var delta: Vector2 = event.position - _touch_origin
		if _touch_gesture == 0 and delta.length() >= 10.0:
			_touch_gesture = 2 if _touch_slider != null and absf(delta.x) > absf(delta.y) * 1.4 else 1
		if _touch_gesture == 1:
			_settings_scroll.scroll_vertical = _touch_scroll_start - roundi(delta.y)
		elif _touch_gesture == 2 and is_instance_valid(_touch_slider):
			var rect := _touch_slider.get_global_rect()
			_touch_slider.value = lerpf(_touch_slider.min_value, _touch_slider.max_value,
				clampf((event.position.x - rect.position.x) / maxf(rect.size.x, 1.0), 0.0, 1.0))
		get_viewport().set_input_as_handled()
		return true
	return false


func _dispatch_settings_tap(at: Vector2) -> void:
	if not shade.visible or not _settings_scroll.is_visible_in_tree() or _save_confirmation_open(): return
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.position = at
		click.global_position = at
		click.pressed = pressed
		get_viewport().push_input(click, true)


func _input(event: InputEvent) -> void:
	if not shade.visible:
		return
	# The checkpoint modal owns cancellation and keyboard focus while visible.
	# Its two focus neighbours trap Tab/arrow navigation instead of Settings.
	if _save_confirmation_open() or is_instance_valid(_sound_test): return
	if HoloMotion.window_closing(shade):
		get_viewport().set_input_as_handled()
		return
	if _route_settings_touch(event): return
	if event.is_action_pressed("ui_cancel"):
		_request_dismiss()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_TAB:
		var controls: Array[Control] = []
		if close_button.is_visible_in_tree(): controls.append(close_button)
		var focus_group: Control = _pin if _pin.visible else _settings_rows
		for control in focus_group.find_children("*", "Control", true, false):
			if control.is_visible_in_tree() and control.focus_mode == Control.FOCUS_ALL:
				if not control is BaseButton or not control.disabled:
					controls.append(control)
		if not _pin.visible:
			for control in _footer.find_children("*", "Control", true, false):
				if control.is_visible_in_tree() and control.focus_mode == Control.FOCUS_ALL:
					if not control is BaseButton or not control.disabled: controls.append(control)

		if controls.is_empty(): return
		var current: int = controls.find(get_viewport().gui_get_focus_owner())
		controls[posmod(current + (-1 if event.shift_pressed else 1), controls.size())].grab_focus()
		get_viewport().set_input_as_handled()
