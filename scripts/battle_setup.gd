extends Control

const BuildProfile = preload("res://scripts/build_profile.gd")
const DisplayPolicy = preload("res://scripts/presentation/display_profile.gd")

const Holo = preload("res://scripts/ui/holographic/skin.gd")
const HoloMotion = preload("res://scripts/ui/holographic/motion.gd")

const Sound = preload("res://scripts/audio/sfx.gd")
const Cinematic = preload("res://scripts/presentation/opening/cinematic_transition.gd")
const LoadingCover = preload("res://scripts/presentation/opening/loading_cover.gd")
const EXPEDITION_SCENE := "res://scenes/expedition.tscn"
# RESPONSIBILITY: Select a profile and use the existing new-run/Continue pathways.
# Presentation owns camera and cinematic timing; persistence owns disk data.
const Preferences = preload("res://scripts/ui/menu_preferences.gd")
const TutorialProfile = preload("res://scripts/tutorial/tutorial_profile.gd")
const TutorialProgress = preload("res://scripts/tutorial/tutorial_progress.gd")
const Save = preload("res://scripts/persistence/expedition_save.gd")
const Ships = preload("res://scripts/ships/ship_library.gd")
const Presentation = preload("res://scripts/ui/encounter_presentation.gd")
const SkillProgress = preload("res://scripts/expedition/skill_progression.gd")
@export_group("Gameplay transition")
@export_range(0.05, 3) var white_fade_duration: float = 0.26
@export_range(0.05, 3) var map_reveal_duration: float = 0.44
@export_range(0.05, 12) var opening_arrival_duration := 6.5
@export_range(0.05, 1) var continue_fade_duration: float = 0.18
var transition_tween: Tween
var launch_data: Dictionary = {}
var save_store = Save.new()
var saved_run: Dictionary = {}
var initial_settings: Dictionary = {}
var selected_ship: int = 0
var overwrite_confirmation: Control
var save_notice: AcceptDialog
const Telemetry = preload("res://scripts/ui/ship_telemetry.gd")
const Responsive = preload("res://scripts/ui/responsive_metrics.gd")
var ship_stats: Dictionary = {}
var _stat_captions: Array[Label] = []
var _stat_values: Array[Label] = []
var _stat_headers: Array[Label] = []
var deck_viewer: CanvasLayer
var info_overlay: CanvasLayer
var settings_button: Button
var developer_menu: CanvasLayer
var presentation_lab: CanvasLayer
var skip_button: Button
const BuildBudget = preload("res://scripts/presentation/opening/build_budget.gd")
var expedition_prefetch: BuildBudget
var expedition_scene: PackedScene
@onready var showcase = $World/Viewport/MainMenu3D
@onready var deck_button: Button = $Selection/Actions/ViewDeck
@onready var begin_button: Button = $Selection/Actions/Begin
@onready var previous_ship: Button = $Selection/Previous
@onready var next_ship: Button = $Selection/Next
@onready var start_button: Button = $Selection/Actions/Start


func _enter_tree() -> void:
	$World/Viewport/MainMenu3D.skip_cinematics = Preferences.skip_cinematics()


func profile_section() -> String:
	return "drydock" if showcase.phase == showcase.Phase.SHIP_SELECTION else "opening"


func profile_target() -> Dictionary:
	return {"viewport": $World/Viewport}


func _ready() -> void:
	TutorialProfile.initialize()
	get_node("/root/Music").play_title()
	settings_button = preload("res://scripts/ui/settings_button.gd").new()
	settings_button.is_main_menu = true
	settings_button.style = Holo.STRATEGIC
	add_child(settings_button)
	settings_button.menu.configure_developer_testing(_open_developer_testing)
	settings_button.menu.cinematics_changed.connect(func(enabled: bool):
		showcase.skip_cinematics = enabled
		if enabled and showcase.phase in [showcase.Phase.INTRO_BACKGROUND, showcase.Phase.INTRO_LOGO]: showcase.advance())
	info_overlay = preload("res://scripts/ui/info_overlay.gd").new()
	add_child(info_overlay)
	$Legend.pressed.connect(info_overlay.show_legend)
	deck_viewer = preload("res://scripts/ui/deck_viewer.gd").new()
	add_child(deck_viewer)
	deck_button.pressed.connect(func(): deck_viewer.show_ship(Ships.PLAYERS[selected_ship]))
	_build_ship_stats()
	showcase.populate(Ships.PLAYERS)
	showcase.phase_changed.connect(_update_chrome)
	showcase.selection_ready.connect(_selection_ready)
	showcase.hangar_entered.connect(_prepare_expedition)
	showcase.departure_finished.connect(_finish_opening)
	skip_button = Button.new()
	skip_button.name = "SkipLaunch"
	skip_button.text = "Skip Launch"
	skip_button.custom_minimum_size = Vector2(148, 48)
	Presentation.action(skip_button, false, Holo.STRATEGIC)
	skip_button.pressed.connect(showcase.skip_departure)
	add_child(skip_button)
	skip_button.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	skip_button.offset_left = -170
	skip_button.offset_right = -22
	skip_button.offset_top = -68
	skip_button.offset_bottom = -20
	selected_ship = clampi(int(initial_settings.get("player_ship", 0)), 0, Ships.PLAYERS.size() - 1)
	_select(selected_ship)
	previous_ship.pressed.connect(_navigate.bind(-1))
	next_ship.pressed.connect(_navigate.bind(1))
	saved_run = save_store.load_run()
	TutorialProfile.events.changed.connect(_selection_availability)
	_selection_availability()
	overwrite_confirmation = preload("res://scripts/ui/replace_expedition_dialog.gd").new()
	add_child(overwrite_confirmation)
	overwrite_confirmation.confirmed.connect(_start)
	save_notice = Presentation.storage_notice()
	add_child(save_notice)
	if not save_store.error.is_empty() or not save_store.warning.is_empty():
		save_notice.dialog_text = save_store.error if not save_store.error.is_empty() else save_store.warning
		save_notice.popup_centered.call_deferred(Vector2i(520, 180))
	begin_button.visible = not saved_run.is_empty()
	begin_button.pressed.connect(_request_new)
	start_button.pressed.connect(_primary_action)
	for button in [deck_button, begin_button, start_button, $Legend, previous_ship, next_ship]: Presentation.action(button, button == start_button, Holo.STRATEGIC)
	$Selection/Information.add_theme_stylebox_override("panel", Holo.frame("compact", Color.TRANSPARENT, "", Holo.STRATEGIC))
	$Selection.hide()
	_update_chrome()
	get_node("/root/DisplayProfile").quality.changed.connect(_fit_density)
	resized.connect(_layout)
	_layout()


func _update_chrome() -> void:
	if showcase.phase == showcase.Phase.CAMERA_TRANSITION:
		get_node("/root/Music").crossfade_to("shipselect", 0.08 if showcase.reduced_motion() else showcase.camera_transition_duration)
	skip_button.visible = showcase.phase == showcase.Phase.LAUNCHING and not showcase.reduced_motion()
	var interactive: bool = showcase.phase in [showcase.Phase.PRESS_TO_PLAY, showcase.Phase.SHIP_SELECTION]
	settings_button.visible = interactive
	$Legend.visible = interactive


func _selection_ready() -> void:
	get_node("/root/Music").play_ship_selection()
	$Selection.show()
	HoloMotion.reveal($Selection, Holo.DEFAULT.transition_seconds)
	showcase.select_ship(selected_ship, true)
	start_button.grab_focus()


func _fit_density() -> void:
	var quality = get_node("/root/DisplayProfile").quality
	quality.apply_viewport_density($World/Viewport, quality.density(DisplayPolicy.render_scale(get_window(), 1.0, 1.0)))


func _layout() -> void:
	_fit_density()
	var compact: bool = Responsive.from_control(self).mode == Responsive.Mode.COMPACT
	var heading_size := 21 if compact else 27
	# One aligned instrument strip: identity/summary, survivability, economy.
	# A wider phone gets real space for the data rather than a 16:9 panel
	# floating in empty margins. The remaining height belongs to the ship.
	var info_width := minf(size.x * 0.90, size.y * 2.12)
	var info_height := clampf(size.y * (0.26 if compact else 0.235), 125.0, 188.0 if compact else 170.0)
	var action_height := 48.0 if compact else 56.0
	var footer := action_height + 24.0
	var info: Control = $Selection/Information
	info.anchor_top = 1.0
	info.anchor_bottom = 1.0
	info.offset_top = -footer - info_height
	info.offset_bottom = -footer
	info.anchor_left = 0.5
	info.anchor_right = 0.5
	info.offset_left = -info_width / 2.0
	info.offset_right = info_width / 2.0
	var actions: Control = $Selection/Actions
	actions.anchor_left = 0.5
	actions.anchor_right = 0.5
	actions.offset_left = -info_width / 2.0
	actions.offset_right = info_width / 2.0
	actions.offset_top = -action_height - 12.0
	actions.offset_bottom = -12.0
	var showcase_bottom := 1.0 - (footer + info_height) / maxf(size.y, 1.0)
	showcase.set_showcase_bottom(showcase_bottom)
	for arrow in [previous_ship, next_ship]:
		arrow.anchor_top = 0.12
		arrow.anchor_bottom = showcase_bottom - 0.025
	previous_ship.anchor_left = 0.02
	previous_ship.anchor_right = 0.085
	next_ship.anchor_left = 0.915
	next_ship.anchor_right = 0.98
	$Selection/Heading.add_theme_font_size_override("font_size", heading_size)
	$Selection/Heading.add_theme_font_override("font", Holo.DISPLAY_FONT)
	var columns: HBoxContainer = $Selection/Information/Margin/Scroll/Column
	columns.add_theme_constant_override("separation", 12 if compact else 22)
	var identity: Control = columns.get_node("Identity")
	var stats: Control = columns.get_node("Stats")
	identity.size_flags_stretch_ratio = 1.43 if compact else 1.10
	stats.size_flags_stretch_ratio = 2.05
	var metrics = Responsive.from_control(self)
	var name_label: Label = identity.get_node("Name")
	name_label.add_theme_font_override("font", Holo.DISPLAY_FONT)
	name_label.add_theme_font_size_override("font_size", metrics.font_pixels(25 if compact else 33, 17.0))
	identity.get_node("Role").add_theme_font_size_override("font_size", metrics.font_pixels(15 if compact else 18, 12.0))
	identity.get_node("Description").add_theme_font_size_override("font_size", metrics.font_pixels(14 if compact else 16, 11.0))
	for label in _stat_headers:
		label.add_theme_font_size_override("font_size", metrics.font_pixels(13 if compact else 15, 10.0))
	for label in _stat_captions:
		label.add_theme_font_size_override("font_size", metrics.font_pixels(15 if compact else 17, 11.0))
	for label in _stat_values:
		label.add_theme_font_size_override("font_size", metrics.font_pixels(21 if compact else 25, 14.0))
	for button in [deck_button, begin_button, start_button]:
		button.add_theme_font_size_override("font_size", (14 if size.x < 800 else 16) if compact else 21)
	settings_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	settings_button.offset_left = -62
	settings_button.offset_right = -14
	settings_button.offset_top = 12
	settings_button.offset_bottom = 60
	# The caption's themed minimum width exceeds its old fixed 94-pixel slot.
	var reference: Button = $Legend
	reference.text = "REFERENCE" if compact else "GAME REFERENCE"
	reference.add_theme_font_size_override("font_size", 16 if compact else 18)
	reference.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	reference.offset_right = settings_button.offset_left - 12
	reference.offset_left = reference.offset_right - reference.get_combined_minimum_size().x
	reference.offset_top = 12
	reference.offset_bottom = 60
	var heading: Label = $Selection/Heading
	heading.anchor_left = 0.0 if compact else 0.2
	heading.anchor_right = 1.0 if compact else 0.8
	heading.offset_left = 20.0 if compact else 0.0
	heading.offset_right = reference.offset_left - 16.0 if compact else 0.0
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if compact else HORIZONTAL_ALIGNMENT_CENTER


func _select(index: int) -> void:
	selected_ship = clampi(index, 0, Ships.PLAYERS.size() - 1)
	var data: Resource = Ships.PLAYERS[selected_ship]
	$Selection/Heading.text = "LAUNCH BAY %02d / %02d" % [selected_ship + 1, Ships.PLAYERS.size()]
	var column: HBoxContainer = $Selection/Information/Margin/Scroll/Column
	column.get_node("Identity/Name").text = data.ship_name.to_upper()
	column.get_node("Identity/Role").text = data.subtitle + " · " + data.role
	ship_stats.hull[1].text = str(data.hull_capacity)
	ship_stats.shields[1].text = str(data.shields)
	ship_stats.emp[1].text = "%d turns" % data.ftl_turns
	ship_stats.emp[2].text = "%d%% resist" % roundi(data.ftl_resistance * 100)
	for family in Telemetry.RESOURCES:
		var producer: String = Telemetry.RESOURCES[family]
		ship_stats[family][1].text = str(data.get(family))
		ship_stats[family][2].text = "+%d/t" % data.get(producer)
	deck_button.tooltip_text = data.ship_name + " · Starting deck"
	showcase.select_ship(selected_ship)
	_selection_availability()
	if deck_viewer.shade.visible: deck_viewer.show_ship(data)


func _ship_available() -> bool:
	return TutorialProfile.available(Ships.PLAYERS[selected_ship].resource_path)


func _selection_availability() -> void:
	var allowed := _ship_available()
	var ship: Resource = Ships.PLAYERS[selected_ship]
	var name_label: Label = $Selection/Information/Margin/Scroll/Column/Identity/Name
	name_label.text = ship.ship_name.to_upper() + ("" if allowed else " · LOCKED")
	var requirement := "Complete System 1 aboard the Endeavour or enable Skip Tutorials."
	var description: Label = $Selection/Information/Margin/Scroll/Column/Identity/Description
	description.text = ship.summary
	description.tooltip_text = requirement if not allowed else ""
	# Preserve the full doctrine description in the fixed-height dossier.
	# Put the actual unlock condition on the action the player cannot use.
	begin_button.text = "NEW EXPEDITION" if allowed else "UNLOCK: ENDEAVOUR SYSTEM 1"
	start_button.text = "CONTINUE EXPEDITION" if not saved_run.is_empty() else (
		"BEGIN EXPEDITION" if allowed else "UNLOCK: ENDEAVOUR SYSTEM 1")
	start_button.disabled = saved_run.is_empty() and not allowed
	begin_button.disabled = not allowed
	start_button.tooltip_text = requirement if start_button.disabled else ""
	begin_button.tooltip_text = requirement if not allowed else ""


func _build_ship_stats() -> void:
	var stats: HBoxContainer = $Selection/Information/Margin/Scroll/Column/Stats
	var defense := _stat_section(stats, "SURVIVABILITY")
	var economy := _stat_section(stats, "RESERVES / INCOME")
	ship_stats.hull = _stat_readout(defense, "Hull", "hull", Holo.family("hull"))
	ship_stats.shields = _stat_readout(defense, "Shields", "shields", Holo.family("shields"))
	ship_stats.emp = _stat_readout(defense, "EMP", "energy", Telemetry.EMP, true)
	for family in Telemetry.RESOURCES:
		var tint := Holo.family(family)
		var producer: String = Telemetry.RESOURCES[family]
		ship_stats[family] = _stat_readout(economy, family.capitalize(), family, tint, true)
		ship_stats[family][2].tooltip_text = producer.capitalize() + " income per turn"


func _stat_section(parent: HBoxContainer, title: String) -> VBoxContainer:
	var bar := ColorRect.new()
	bar.color = Color(Holo.STRATEGIC.edge, 0.48)
	bar.custom_minimum_size.x = 1.0
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(bar)
	var group := VBoxContainer.new()
	group.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	group.add_theme_constant_override("separation", 1)
	parent.add_child(group)
	_stat_headers.append(Telemetry.caption(group, title, 15, Holo.STRATEGIC.muted, true))
	return group


func _stat_readout(parent: VBoxContainer, title: String, icon: String, tint: Color, extra := false) -> Array[Label]:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)
	Telemetry.icon(row, icon, tint, 18)
	var caption := Telemetry.caption(row, title, 17, Holo.STRATEGIC.text)
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var value := Telemetry.caption(row, "", 25, tint, true)
	_stat_captions.append(caption)
	_stat_values.append(value)
	var result: Array[Label] = [caption, value]
	if extra:
		var detail := Telemetry.caption(row, "", 16, tint)
		detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_stat_captions.append(detail)
		result.append(detail)
	return result


func _navigate(direction: int) -> void:
	if showcase.phase == showcase.Phase.SHIP_SELECTION:
		var previous: int = selected_ship
		_select(posmod(selected_ship + direction, Ships.PLAYERS.size()))
		if selected_ship != previous:
			Sound.play(&"ui_select", self)


func _input(event: InputEvent) -> void:
	if showcase.phase == showcase.Phase.LAUNCHING and event.is_action_pressed("ui_cancel") and not event.is_echo():
		get_viewport().set_input_as_handled()
		showcase.skip_departure()
		return
	if showcase.phase != showcase.Phase.SHIP_SELECTION: return
	if get_tree().paused or is_instance_valid(presentation_lab) or deck_viewer.shade.visible or info_overlay.shade.visible or overwrite_confirmation.visible or save_notice.visible: return
	if event is InputEventKey and event.echo: return
	if event is InputEventJoypadMotion and not Input.is_action_just_pressed("ui_left") and not Input.is_action_just_pressed("ui_right"): return
	if event.is_action_pressed("ui_left"): _navigate(-1)
	elif event.is_action_pressed("ui_right"): _navigate(1)
	else: return
	get_viewport().set_input_as_handled()


static func _title_system_key(event: InputEvent) -> bool:
	if not event is InputEventKey: return false
	for code in [event.keycode, event.physical_keycode]:
		if code in [KEY_VOLUMEUP, KEY_VOLUMEDOWN, KEY_VOLUMEMUTE, KEY_MEDIAPLAY,
				KEY_MEDIASTOP, KEY_MEDIAPREVIOUS, KEY_MEDIANEXT, KEY_MEDIARECORD]:
			return true
	return false


func _unhandled_input(event: InputEvent) -> void:
	if is_instance_valid(presentation_lab) or _title_system_key(event): return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		return
	if get_tree().paused or deck_viewer.shade.visible or info_overlay.shade.visible or overwrite_confirmation.visible or save_notice.visible: return
	if event is InputEventKey and event.echo: return
	if event is InputEventJoypadMotion and not Input.is_action_just_pressed("ui_left") and not Input.is_action_just_pressed("ui_right"): return
	if event is InputEventMouseButton and event.device == InputEvent.DEVICE_ID_EMULATION: return
	var pressed: bool = (event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton or event is InputEventScreenTouch) and event.pressed
	if showcase.phase in [showcase.Phase.INTRO_BACKGROUND, showcase.Phase.INTRO_LOGO, showcase.Phase.PRESS_TO_PLAY]:
		if pressed:
			showcase.advance()
			get_viewport().set_input_as_handled()


func read_settings() -> Dictionary:
	return {"player_ship": selected_ship, "modifier": 0}


func _primary_action() -> void:
	if saved_run.is_empty(): _request_new()
	else: _continue_expedition()


func _set_actions_enabled(enabled: bool) -> void:
	for button in [start_button, begin_button, deck_button, previous_ship, next_ship, settings_button, $Legend]: button.disabled = not enabled
	if enabled: _selection_availability()


func _request_new() -> void:
	if showcase.phase != showcase.Phase.SHIP_SELECTION or not _ship_available(): return
	if not saved_run.is_empty() or FileAccess.file_exists(save_store.path):
		overwrite_confirmation.present()
	else:
		_start()


func _start() -> void:
	if showcase.phase != showcase.Phase.SHIP_SELECTION or not _ship_available(): return
	var candidate = preload("res://scripts/expedition_state.gd").new()
	var guided := not TutorialProfile.skipped() and not TutorialProfile.opening_complete()
	candidate.start(selected_ship, preload("res://encounters/expedition_rules.tres"), 88115 if guided else 0, {}, SkillProgress.GRID)
	candidate.guided = TutorialProgress.create(guided and candidate.is_defense())
	if not save_store.save_run(candidate):
		save_notice.dialog_text = "Could not save the new expedition. Check your storage and try again."
		if not saved_run.is_empty() and FileAccess.file_exists(save_store.path):
			save_notice.dialog_text = "Could not start a new expedition. Your previous save is still on disk."
		save_notice.popup_centered(Vector2i(520, 180))
		return
	_present_hangar_launch(candidate)


func _present_hangar_launch(candidate: Resource) -> void:
	launch_data = {"state": candidate, "battle": {}, "opening_launch": true}
	_set_actions_enabled(false)
	showcase.select_ship(selected_ship, true)
	HoloMotion.stop($Selection, &"panel")
	if showcase.reduced_motion():
		$Selection.hide()
	else:
		var retract := create_tween().set_trans(Tween.TRANS_SINE).set_parallel()
		retract.tween_property($Selection, "position:y", $Selection.position.y + 24, 0.23)
		retract.tween_property($Selection, "modulate:a", 0.0, 0.18)
		retract.chain().tween_callback($Selection.hide)
	showcase.depart()


func _finish_opening() -> void:
	if launch_data.is_empty() or showcase.phase != showcase.Phase.LAUNCHING: return
	var shortened: bool = showcase.launch_shortened
	launch_data["arrival_duration"] = 0.0 if shortened else opening_arrival_duration
	var color := Cinematic.NIGHT if shortened else Cinematic.SKY
	_fade_to_game(launch_data, white_fade_duration if shortened else 0.06, color)


func _open_developer_testing() -> void:
	if not BuildProfile.developer_tools() or is_instance_valid(developer_menu):
		return
	developer_menu = preload("res://scripts/ui/developer_test_menu.gd").new()
	developer_menu.ship_name = Ships.PLAYERS[selected_ship].ship_name
	developer_menu.ship_index = selected_ship
	developer_menu.launch_requested.connect(_launch_developer_test)
	developer_menu.presentation_lab_requested.connect(_open_presentation_lab)
	developer_menu.planetary_assault_requested.connect(_open_planetary_assault)
	add_child(developer_menu)


func _open_planetary_assault(profile: Resource, pool: Array[Resource], map_index: int) -> void:
	if not BuildProfile.developer_tools(): return
	preload("res://scripts/prototypes/planetary_assault.gd").launch(self, profile, pool, map_index)


func _open_presentation_lab() -> void:
	if not BuildProfile.developer_tools() or is_instance_valid(presentation_lab): return
	presentation_lab = load("res://scripts/ui/combat_presentation_lab.gd").new()
	presentation_lab.profile = Ships.PLAYERS[selected_ship]
	add_child(presentation_lab)


func _launch_developer_test(configuration: Dictionary) -> void:
	if not BuildProfile.developer_tools(): return
	var candidate = preload("res://scripts/expedition_state.gd").new()
	var options := configuration.duplicate(true)
	options["titania_hull"] = BuildProfile.titania_hull_enabled() and selected_ship == Ships.TITANIA_INDEX
	candidate.start(selected_ship, preload("res://encounters/expedition_rules.tres"), 0, options, SkillProgress.GRID)
	if configuration.get("replay_opening", false) and showcase.phase == showcase.Phase.SHIP_SELECTION:
		_present_hangar_launch(candidate)
	else:
		_fade_to_game({"state": candidate, "battle": {}}, continue_fade_duration)


func _continue_expedition() -> void:
	if showcase.phase != showcase.Phase.SHIP_SELECTION: return
	var loaded: Dictionary = save_store.load_run()
	if loaded.is_empty():
		save_notice.dialog_text = save_store.error if not save_store.error.is_empty() else "No active expedition remains."
		save_notice.popup_centered(Vector2i(520, 180))
		return
	if loaded.state.guided.is_empty():
		loaded.state.guided = TutorialProgress.create(false)
	_fade_to_game(loaded, continue_fade_duration)


func _fade_to_game(data: Dictionary, seconds: float, color := Cinematic.NIGHT) -> void:
	if showcase.phase == showcase.Phase.LOADING: return
	_set_actions_enabled(false)
	showcase.phase = showcase.Phase.LOADING
	if data.get("battle", {}).is_empty():
		get_node("/root/Music").crossfade_to("starsystem", 0.44)
	$Transition.show()
	$Transition.modulate.a = 1.0
	$Transition.color = color if color == Cinematic.SKY else Color(color, 0.0)
	transition_tween = create_tween()
	Cinematic.tint(transition_tween, $Transition, color, minf(seconds, 0.12) if showcase.reduced_motion() else seconds)
	transition_tween.tween_callback(_launch.bind(data, color))


func _prepare_expedition() -> void:
	if DisplayServer.get_name() == "headless":
		if expedition_scene == null: expedition_scene = load(EXPEDITION_SCENE)
	elif expedition_prefetch == null:
		expedition_prefetch = BuildBudget.new(self)
		expedition_prefetch.prefetch([EXPEDITION_SCENE])


func _launch(data: Dictionary, color: Color) -> void:
	var cover := LoadingCover.mount(self, "RESUMING EXPEDITION" if not data.get("battle", {}).is_empty() else "ENTERING STAR SYSTEM", "Preparing expedition resources")
	await cover.painted()
	if not is_inside_tree() or is_queued_for_deletion(): return
	# The opaque loading plate has painted. This scene now only waits for
	# resources and hands off the cover, so the drydock can stop drawing.
	$World/Viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_prepare_expedition()
	if expedition_prefetch and not await expedition_prefetch.assets_ready(): return
	if expedition_scene == null: expedition_scene = load(EXPEDITION_SCENE)
	cover.advance("Preparing battlefield" if not data.get("battle", {}).is_empty() else "Building star system")
	await cover.painted()
	if not is_inside_tree() or is_queued_for_deletion(): return
	var expedition = expedition_scene.instantiate()
	expedition.opening_arrival_duration = float(data.get("arrival_duration", 0.0))
	expedition.opening_launch = bool(data.get("opening_launch", false))
	expedition.selected_ship = data.state.player_ship
	expedition.resume_data = data
	expedition.save_store = save_store
	var tree: SceneTree = get_tree()
	var was_paused: bool = tree.paused
	var seconds := minf(map_reveal_duration, 0.12) if showcase.reduced_motion() else map_reveal_duration
	# Retiring the title during a staged launch must not strand a paused tree
	# or an unowned destination. Disconnect only when the handoff commits.
	var abort := func():
		tree.paused = was_paused
		if is_instance_valid(expedition): expedition.queue_free()
	tree_exiting.connect(abort, CONNECT_ONE_SHOT)
	tree.paused = true
	expedition.staged = DisplayServer.get_name() != "headless"
	get_parent().add_child(expedition)
	if expedition.staged:
		await expedition.prepare_covered()
		if not is_instance_valid(expedition) or not expedition.is_inside_tree() or expedition.is_queued_for_deletion():
			tree.paused = was_paused
			return
	cover.reparent(expedition, false)
	cover.advance("Aligning chart and instruments" if data.get("battle", {}).is_empty() else "Preparing battlefield display")
	await expedition.prepare_map_reveal()
	if not is_instance_valid(expedition) or not expedition.is_inside_tree() or expedition.is_queued_for_deletion():
		tree.paused = was_paused
		return
	tree_exiting.disconnect(abort)
	tree.current_scene = expedition
	Cinematic.release_scene(expedition, color, seconds, was_paused, expedition.prime_map_frame)
	cover.release()
	queue_free()


func _exit_tree() -> void:
	if transition_tween != null: transition_tween.kill()
