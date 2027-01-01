extends Control
## Quick graybox: stock card faces, separate SubViewport, no expedition mutations.
const Model = preload("res://scripts/prototypes/planetary_lanes.gd")
const CardScene = preload("res://scenes/card.tscn")
const Ships = preload("res://scripts/ships/ship_library.gd")
const Presentation = preload("res://scripts/ui/encounter_presentation.gd")
const Persistent = preload("res://scripts/combat/persistent_effects.gd")
const CardEffects = preload("res://scripts/cards/card_effects.gd")
const Traps = preload("res://scripts/combat/traps.gd")
const Sound = preload("res://scripts/audio/sfx.gd")
const Feedback = preload("res://scripts/prototypes/planetary_feedback.gd")
const TacticalView = preload("res://scripts/prototypes/planetary_tactical_view.gd")
const BattleLayout = preload("res://scripts/ui/battle_layout.gd")
const BattleDesign = preload("res://resources/presentation/battle_interface.tres")
const CommandConsole = preload("res://scripts/ui/command_console.gd")
const CardPreferences = preload("res://scripts/ui/menu_preferences.gd")
const FormationVisuals = preload("res://scripts/prototypes/planetary_formation_visuals.gd")
const FormationInstrument = preload("res://scripts/prototypes/planetary_formation_instrument.gd")
const LANE_STAGGER := 2.0
const CONQUEST_HOLD := 1.0
const Holo = preload("res://scripts/ui/holographic/skin.gd")
const Glyph = preload("res://scripts/ui/holographic/system_glyph.gd")
const Typography = preload("res://scripts/ui/holographic/typography.gd")
const Names = preload("res://scripts/presentation/star_system/astronomical_names.gd")
signal assault_finished(won: bool, secured_lanes: int)
const Environments = preload("res://scripts/prototypes/planetary_environments.gd")
const ValleyAtmosphere=preload("res://scripts/prototypes/planetary_valley_atmosphere.gd")
const ValleyThemes = preload("res://scripts/prototypes/planetary_valley_themes.gd")
const ValleyQuality = preload("res://scripts/prototypes/planetary_valley_quality.gd")
const ValleyLaunch = preload("res://scripts/prototypes/planetary_valley_launch_options.gd")
const BakedShadows = preload("res://scripts/prototypes/planetary_valley_baked_shadows.gd")
const MobileValleyQuality = preload("res://resources/planetary_valley_mobile.tres")
@export var valley_quality: ValleyQuality
var _valley_shadow_atlas_override := false
var environment_index := 0
var daylight_override:=-1
var valley_shadow_override: int = ValleyLaunch.Shadows.AUTO
var valley_shadow_mode: int = ValleyLaunch.Shadows.REALTIME
var daylight_controller:Node3D
var daylight_button:Button
var expedition_mode := false
# Explicit override also lets the real rendered regression exercise the phone presentation.
var mobile_engagement_view := OS.has_feature("mobile")
var overview_button: Button
var isometric_button: Button
var enemy_profile: Resource = Ships.ENEMIES[0]
var opening_relief := false
var command_collapse := false
var assault_seed := 0
var terrain_seed_override := 0
var player_values := {}
var identity_weights := {}
var result_sent := false
var planet_name := ""
var resource_rows := {}
var top_shadows: Dictionary = {}
var _parts := FormationVisuals.Parts.new()
var settings_button: Button
var allocation_button: Button
var allocation_popup
const ADVANCE_TIME := 1.65
const ALLY = Color("6dcbd5")
const HOSTILE = Color("d67b70")
const STONE = Color("555761")
const Terrain = preload("res://scripts/prototypes/planetary_battlefield.gd")
var player_profile: Resource = Ships.PLAYERS[0]
var player_pool: Array[Resource] = []
var model: Model
var selected := 1
var busy := false
var revision := 0
var status: Label
var notice: Label
var help_button: Button
var help_overlay: CanvasLayer
var lane_buttons: Array[Button] = []
var cards: Array[Control] = []
var tray: Control
var pass_button: Button
var restart_button: Button
var exit_button: Button
var map_container: SubViewportContainer
var world: Node3D
var camera: Camera3D
var groups: Array[Dictionary] = []
var terrain: Node3D
var top_hud: VBoxContainer
var stats_row: HBoxContainer
var hud_margin: MarginContainer
var footer: HBoxContainer
var command_row: HBoxContainer
var lane_stack: HBoxContainer
var left_commands: HBoxContainer
var discard_button: Button
var discard_mode := false
var card_motion: Control
var discard_glyph: Control
var turn_title: Label
var hand_console: Control
var action_stack: VBoxContainer
var hand_retracted := false
var bottom_veil: TextureRect
var feedback: Feedback
var tactical: TacticalView
var phase_text := ""
var cue_lane := -1
var cue_color := Color.WHITE
const Bookends = preload("res://scripts/prototypes/planetary_bookends.gd")
const LoadingCover = preload("res://scripts/presentation/opening/loading_cover.gd")
var bookends: Bookends
var offer_assault_tutorial := false
var assault_tutorial: Node
const AssaultTutorial = preload("res://scripts/tutorial/assault_tutorial.gd")

static func launch(host: Node, profile: Resource, pool: Array = [], map_index := 0) -> void:
	if host.has_node("SceneLoadingCover"): return
	var tree := host.get_tree()
	var old := tree.current_scene
	var cover := LoadingCover.mount(host, "PLANETARY ASSAULT", "Preparing terrain and ground forces")
	await cover.painted()
	if not is_instance_valid(host) or not host.is_inside_tree() or host.is_queued_for_deletion(): return
	var scene = load("res://scenes/prototypes/planetary_assault.tscn").instantiate()
	scene.environment_index = clampi(map_index, 0, Environments.LAST_VALLEY_TRIAL)
	if scene.environment_index >= Environments.VALLEY_TRIAL:
		var options := ValleyLaunch.selected()
		scene.terrain_seed_override = options.seed
		scene.daylight_override = options.phase
		scene.valley_shadow_override = options.shadows
	scene.player_profile = profile
	scene.player_pool.assign(pool)
	scene.staged = DisplayServer.get_name() != "headless"
	tree.root.add_child(scene)
	if scene.staged:
		# Leave the barrier with the source until construction succeeds.
		host.tree_exiting.connect(scene.queue_free, CONNECT_ONE_SHOT)
		await scene.prepare_covered()
		if not is_instance_valid(scene) or not scene.is_inside_tree(): return
		if not is_instance_valid(host) or not host.is_inside_tree():
			scene.queue_free()
			return
		host.tree_exiting.disconnect(scene.queue_free)
	tree.current_scene = scene
	cover.reparent(scene, false)
	cover.release()
	if is_instance_valid(old): old.queue_free()

func profile_section() -> String:
	return "planetary"


func profile_target() -> Dictionary:
	return {"viewport": camera.get_viewport() if is_instance_valid(camera) else null, "seed": assault_seed}


const Budget = preload("res://scripts/presentation/opening/build_budget.gd")
var staged := false

func _ready() -> void:
	if staged:
		process_mode = Node.PROCESS_MODE_DISABLED
		return
	_construct(null)


func prepare_covered() -> void:
	var budget := Budget.new(self)
	await _construct(budget)
	if budget.current():
		process_mode = Node.PROCESS_MODE_INHERIT
		staged = false


func _construct(budget: Budget) -> void:
	set_meta(&"ground_audio_board", true)
	var background := ColorRect.new()
	background.color = Color("0d1822")
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await _build_map(self, budget)
	if budget and not budget.current(): return
	map_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bottom_veil = _add_gradient(self, 0.0, 240.0, true)
	var margin := MarginContainer.new()
	hud_margin = margin
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preload("res://scripts/ui/card_screen_margins.gd").fit(margin, 8)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 2)
	margin.add_child(column)
	top_hud = VBoxContainer.new()
	top_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_hud.add_theme_constant_override("separation", 2)
	column.add_child(top_hud)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_hud.add_child(top)
	status = _label(top, "MOUNTAIN PASS · PLANETARY ASSAULT", 16)
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var stats := HBoxContainer.new()
	stats_row = stats
	stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_hud.add_child(stats)
	_build_resources(stats, "player", ALLY)
	var gap := Control.new()
	gap.name = "LaneGap"
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats.add_child(gap)
	_build_resources(stats, "enemy", HOSTILE)
	_add_top_shadow(status)
	_add_top_shadow(resource_rows.player.heading.get_parent())
	_add_top_shadow(resource_rows.enemy.heading.get_parent())
	var spacer := Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(spacer)
	tactical = TacticalView.new()
	add_child(tactical)
	tactical.explore_canyon = _canyon_trial() or _valley_trial()
	tactical.explore_valley = _valley_trial()
	tactical.mobile_engagement = _valley_trial() and mobile_engagement_view
	tactical.setup(map_container, camera, groups, _select_lane, terrain)
	lane_buttons = tactical.buttons
	# The lane strip remains visible while the hand retracts for combat.
	lane_stack = HBoxContainer.new()
	lane_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lane_stack.alignment = BoxContainer.ALIGNMENT_CENTER
	lane_stack.add_theme_constant_override("separation", 4)
	top_hud.add_child(lane_stack)
	top_hud.move_child(lane_stack, 1)
	tactical.mount_minimap(lane_stack)
	feedback = Feedback.new()
	feedback.setup(self, world, groups, map_container, CardScene)
	footer = HBoxContainer.new()
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(footer)
	if tactical.mobile_engagement:
		overview_button = _button(footer, "MAP", tactical.toggle_engagement)
		overview_button.custom_minimum_size = Vector2(56,44)
		overview_button.tooltip_text = "Switch between the selected engagement and battlefield overview"
		overview_button.accessibility_name = overview_button.tooltip_text
	else:
		var header_balance := Control.new()
		header_balance.mouse_filter = Control.MOUSE_FILTER_IGNORE
		header_balance.custom_minimum_size.x = 44
		footer.add_child(header_balance)
	if tactical.explore_valley:
		isometric_button = _button(footer, "ISO", tactical.toggle_isometric)
		isometric_button.toggle_mode = true
		isometric_button.custom_minimum_size = Vector2(48, 44)
		isometric_button.tooltip_text = "Toggle the near-isometric tactical camera"
		isometric_button.accessibility_name = isometric_button.tooltip_text
	var turn_column := VBoxContainer.new()
	turn_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	turn_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(turn_column)
	turn_title = _label(turn_column, "", 18)
	turn_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	turn_title.add_theme_font_override("font", Typography.face(Typography.Heading))
	notice = _label(turn_column, "", 14)
	notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	notice.custom_minimum_size.y = 32
	notice.max_lines_visible = 2
	notice.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	notice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	help_overlay = preload("res://scripts/ui/info_overlay.gd").new()
	add_child(help_overlay)
	help_button = _button(footer, "?", help_overlay.show_reference.bind("assault"))
	help_button.custom_minimum_size = Vector2(44, 44)
	help_button.tooltip_text = "Planetary Assault help"
	help_button.accessibility_name = help_button.tooltip_text
	command_row = HBoxContainer.new()
	command_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	command_row.add_theme_constant_override("separation", 6)
	column.add_child(command_row)
	left_commands = HBoxContainer.new()
	left_commands.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_commands.alignment = BoxContainer.ALIGNMENT_END
	left_commands.add_theme_constant_override("separation", 4)
	command_row.add_child(left_commands)
	settings_button = preload("res://scripts/ui/settings_button.gd").new()
	left_commands.add_child(settings_button)
	settings_button.size_flags_vertical = Control.SIZE_SHRINK_END
	CommandConsole.style_key(settings_button, Color("#d7e8f4"), BattleDesign.command_console)
	settings_button.main_menu_requested.connect(_exit)
	_setup_allocation(left_commands)
	allocation_button.size_flags_vertical = Control.SIZE_SHRINK_END
	discard_button = _button(left_commands, "", _toggle_discard)
	discard_button.toggle_mode = true
	discard_button.custom_minimum_size = Vector2(48, 70)
	discard_button.size_flags_vertical = Control.SIZE_SHRINK_END
	discard_button.tooltip_text = "Choose a card to recover its listed resources."
	CommandConsole.style_key(discard_button, Color("#f09389"), BattleDesign.command_console)
	discard_glyph = Glyph.new()
	discard_glyph.kind = "discard"
	discard_glyph.ink = Color("#f09389")
	discard_glyph.glyph_scale = 0.62
	discard_glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	discard_button.add_child(discard_glyph)
	discard_glyph.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tray = Control.new()
	tray.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tray.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	command_row.add_child(tray)
	action_stack = VBoxContainer.new()
	action_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	action_stack.alignment = BoxContainer.ALIGNMENT_END
	action_stack.add_theme_constant_override("separation", 0)
	command_row.add_child(action_stack)
	if not expedition_mode and _valley_trial() and valley_shadow_mode != ValleyLaunch.Shadows.BAKED:
		daylight_button=_button(action_stack,"LIGHT · "+ValleyAtmosphere.NAMES[daylight_controller.phase].to_upper(),_cycle_daylight)
		daylight_button.custom_minimum_size=Vector2(0,28)
		daylight_button.tooltip_text="Developer preview: cycle morning, midday and dusk without regenerating the battlefield."
	var actions := HBoxContainer.new()
	actions.mouse_filter = Control.MOUSE_FILTER_IGNORE
	actions.add_theme_constant_override("separation", 2)
	action_stack.add_child(actions)
	restart_button = _icon_button(actions, "restart", "Restart assault", _restart)
	exit_button = _icon_button(actions, "exit", "Withdraw to Starfront" if expedition_mode else "Exit to title", _request_exit)
	restart_button.visible = not expedition_mode
	pass_button = _icon_button(actions, "pass", "Pass turn", _pass)
	pass_button.tooltip_text = "Pass turn and resolve combat across the lanes."
	feedback.set_reveal_area(tray)
	hand_console = CommandConsole.new()
	tray.add_child(hand_console)
	for i in range(6):
		var card = CardScene.instantiate()
		tray.add_child(card)
		card.inspection_enabled = false
		card.pressed.connect(_choose_card.bind(i))
		card.discard_requested.connect(_player_order.bind(i, true))
		cards.append(card)
	resized.connect(_fit_hand)
	tray.resized.connect(_fit_hand)
	CardPreferences.events.ui_motion_changed.connect(_refresh_hand_faces.unbind(1))
	_restart()
	_fit_hand.call_deferred()
	bookends = Bookends.new()
	add_child(bookends)
	bookends.arrive(self)
	if AssaultTutorial.eligible(expedition_mode and offer_assault_tutorial):
		assault_tutorial = AssaultTutorial.new()
		assault_tutorial.host = self
		add_child(assault_tutorial)

func _setup_allocation(parent: Control) -> void:
	allocation_popup = preload("res://scripts/ui/power_allocation_popup.gd").new()
	add_child(allocation_popup)
	allocation_button = Button.new()
	allocation_button.name = "PowerAllocation"
	allocation_button.custom_minimum_size = Vector2(56, 44)
	allocation_button.toggle_mode = true
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		var frame := Holo.frame("focus" if state == "focus" else "status.allocation", Holo.DEFAULT.friendly,
			"pressed" if state == "hover_pressed" else state)
		frame.set_content_margin_all(Holo.DEFAULT.compact_padding)
		allocation_button.add_theme_stylebox_override(state, frame)
	parent.add_child(allocation_button)
	CommandConsole.style_key(allocation_button, Color("#6be5fd"), BattleDesign.command_console)
	allocation_popup.vertical = true
	allocation_popup.bind_anchor(allocation_button)
	allocation_popup._main_icon.vertical_launcher = true
	allocation_popup.mode_selected.connect(_select_allocation)
	allocation_button.pressed.connect(_toggle_allocation)


func _allocation_usable() -> bool:
	return is_instance_valid(model) and not busy and model.current_actor == "player" and model.outcome.is_empty()


func _toggle_allocation() -> void:
	if not _allocation_usable():
		allocation_button.set_pressed_no_signal(false)
		return
	allocation_popup.fit()
	allocation_popup.toggle(model.hands.player.allocation_mode, model.hands.player._allocation_multiplier)


func _select_allocation(mode: String) -> void:
	if not _allocation_usable() or not model.select_allocation(mode): return
	allocation_popup.set_mode(model.hands.player.allocation_mode)


func _label(parent: Control, caption: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = caption
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	parent.add_child(label)
	return label

func _button(parent: Control, caption: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size.y = 40
	Presentation.action(button)
	parent.add_child(button)
	button.pressed.connect(action)
	return button

# Shadows are siblings behind the HUD, so they never affect container sizing.
func _add_top_shadow(target: Control) -> void:
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color(0.015, 0.025, 0.045, 0.82), Color(0.015, 0.025, 0.045, 0.55), Color(0.015, 0.025, 0.045, 0.0)])
	gradient.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	var shadow := TextureRect.new()
	shadow.name = "TopHudShadow"
	shadow.texture = texture
	shadow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shadow)
	move_child(shadow, hud_margin.get_index())
	top_shadows[target] = shadow

func _update_top_shadows() -> void:
	for target in top_shadows:
		var shadow: TextureRect = top_shadows[target]
		var bounds: Rect2 = target.get_global_rect()
		if target == status:
			var width: float = minf(bounds.size.x, status.get_theme_font("font").get_string_size(status.text, HORIZONTAL_ALIGNMENT_LEFT, -1, status.get_theme_font_size("font_size")).x)
			bounds.position.x += (bounds.size.x - width) * 0.5
			bounds.size.x = width
		bounds = bounds.grow_individual(24.0, 13.0, 24.0, 13.0)
		shadow.position = bounds.position - global_position
		shadow.size = bounds.size
		shadow.visible = target.is_visible_in_tree()

func _add_gradient(parent: Control, top: float, height: float, bottom := false) -> TextureRect:
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color("040913"), Color("040913e8"), Color("04091300")])
	gradient.offsets = PackedFloat32Array([0.0, 0.58 if not bottom else 0.30, 1.0])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_from = Vector2(0, 1) if bottom else Vector2(0, 0)
	texture.fill_to = Vector2(0, 0) if bottom else Vector2(0, 1)
	var veil := TextureRect.new()
	veil.texture = texture
	veil.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(veil)
	veil.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE if bottom else Control.PRESET_TOP_WIDE)
	veil.offset_top = -height if bottom else top
	veil.offset_bottom = 0.0 if bottom else top + height
	return veil


func _icon_button(parent: Control, kind: String, description: String, action: Callable) -> Button:
	var button := _button(parent, "", action)
	button.custom_minimum_size = Vector2(44, 44)
	button.tooltip_text = description
	button.accessibility_name = description
	button.draw.connect(_draw_action_icon.bind(button, kind))
	return button


func _draw_action_icon(button: Button, kind: String) -> void:
	var at := button.size * 0.5
	var ink := Color("7a8897") if button.disabled else Color("d7f0ff")
	match kind:
		"restart":
			button.draw_arc(at, 10.0, -PI * 0.8, PI * 0.88, 24, ink, 2.2, true)
			button.draw_colored_polygon(PackedVector2Array([at + Vector2(-11, -11), at + Vector2(-11, 0), at + Vector2(-1, -8)]), ink)
		"exit":
			if not button.text.is_empty(): return
			button.draw_rect(Rect2(at + Vector2(-11, -11), Vector2(13, 22)), ink, false, 2.0)
			button.draw_line(at + Vector2(-4, 0), at + Vector2(13, 0), ink, 2.2, true)
			button.draw_polyline(PackedVector2Array([at + Vector2(7, -6), at + Vector2(13, 0), at + Vector2(7, 6)]), ink, 2.2, true)
		"pass":
			button.draw_colored_polygon(PackedVector2Array([at + Vector2(-10, -9), at + Vector2(3, 0), at + Vector2(-10, 9)]), ink)
			button.draw_line(at + Vector2(7, -10), at + Vector2(7, 10), ink, 3.0, true)


func _fit_hand() -> void:
	if not is_instance_valid(tray): return
	# Match the regular battle interface's six-card sizing and gap policy.
	preload("res://scripts/ui/card_screen_margins.gd").fit(hud_margin, 8)
	var bounds := BattleLayout.safe_bounds(size, BattleLayout.safe_insets(self))
	var lane_gap: Control = stats_row.get_node("LaneGap")
	var reserve_width := clampf(bounds.size.x * 0.075, 64.0, 105.0)
	var strip_width := 3.0 * reserve_width + 10.0
	for side in ["player", "enemy"]:
		var panel: Dictionary = resource_rows[side]
		panel.heading.add_theme_font_size_override("font_size", 22 if bounds.size.y < 420.0 else (33 if strip_width >= 285.0 else 25))
		for count in panel.values.values():
			var tile: Control = count.get_parent()
			if not is_equal_approx(tile.custom_minimum_size.x, reserve_width):
				tile.custom_minimum_size.x = reserve_width
	# Take the same responsive reserve dimensions as regular combat, then
	# put lanes between the two readouts only if all three groups fit.
	var inline := bounds.size.x >= 2.0 * strip_width + 680.0
	if inline and lane_stack.get_parent() != lane_gap:
		lane_stack.reparent(lane_gap, false)
		lane_stack.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	elif not inline and lane_stack.get_parent() != top_hud:
		lane_stack.reparent(top_hud, false)
		top_hud.move_child(lane_stack, 1)
	if inline: lane_gap.custom_minimum_size = Vector2(656, 60)
	else: lane_gap.custom_minimum_size = Vector2.ZERO
	allocation_popup.vertical_left = bounds.position.x + 8.0
	allocation_popup.vertical_right = tray.get_global_rect().position.x - 6.0
	var scale_factor := BattleLayout.hand_scale(bounds, BattleDesign.streamlined_hand, BattleDesign)
	# Symmetric rails keep one centered physical hand and vanishing point.
	var key_width := clampf((bounds.size.x * 0.168 - 24.0) / 3.0 - 4.0, 48.0, 63.0)
	var key_size := Vector2(key_width, 54.0 if bounds.size.y < 420.0 else 70.0)
	for key in [settings_button, allocation_button, discard_button]:
		if not key.custom_minimum_size.is_equal_approx(key_size): key.custom_minimum_size = key_size
	var rail := maxf(3.0 * key_width + 8.0, action_stack.get_combined_minimum_size().x)
	if not is_equal_approx(left_commands.custom_minimum_size.x, rail):
		left_commands.custom_minimum_size.x = rail
	if not is_equal_approx(action_stack.custom_minimum_size.x, rail):
		action_stack.custom_minimum_size.x = rail
	var available := bounds.size.x - 16.0 - rail * 2.0 - 12.0
	scale_factor = minf(scale_factor, maxf(0.1, (available - 5.0 * BattleLayout.CARD_GAP) / (6.0 * BattleLayout.CARD_SIZE.x)))
	var card_size := BattleLayout.CARD_SIZE * scale_factor
	var height := ceilf(card_size.y)
	if not is_equal_approx(tray.custom_minimum_size.y, height):
		tray.custom_minimum_size.y = height
	var span := 6.0 * card_size.x + 5.0 * BattleLayout.CARD_GAP
	var start := maxf(0.0, (tray.size.x - span) * 0.5)
	for i in cards.size():
		cards[i].fit_battle_hand_card(scale_factor, Vector2(start + i * (card_size.x + BattleLayout.CARD_GAP), 0), tray.size.x * 0.5)
	_fit_hand_console()
	_fit_camera()

func _fit_hand_console() -> void:
	if not is_instance_valid(hand_console) or cards.is_empty(): return
	var hand := Rect2(cards.front().position, Vector2(cards.back().position.x - cards.front().position.x + cards.back().size.x * cards.back().scale.x, cards.front().size.y * cards.front().scale.y))
	hand_console.fit_hand_only(hand.grow(5.0), hand, BattleDesign.hand_lean if CardPreferences.ui_motion() > 0 and not discard_mode else 0.0)

func _build_map(parent: Control, budget: Budget) -> void:
	map_container = SubViewportContainer.new()
	map_container.stretch = true
	map_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_container.custom_minimum_size.y = 160
	parent.add_child(map_container)
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	map_container.add_child(viewport)
	if budget: viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var mobile_budget: bool = get_node("/root/DisplayProfile").quality.mobile(OS.has_feature("mobile"))
	if _valley_trial():
		# High on phones must never implicitly re-enable realtime shadows.
		valley_shadow_mode = ValleyLaunch.mode(valley_shadow_override, mobile_budget or OS.has_feature("mobile"))
	if _valley_trial() and valley_quality == null and mobile_budget:
		valley_quality = MobileValleyQuality
	if _valley_trial() and valley_quality != null:
		get_node("/root/DisplayProfile").quality.apply_viewport_density(viewport, valley_quality.render_scale)
		if valley_shadow_mode == ValleyLaunch.Shadows.REALTIME:
			_apply_valley_shadow_atlas()
	world = Node3D.new()
	viewport.add_child(world)
	var environment := WorldEnvironment.new()
	var env := Environment.new()
	var palette := Environments.palette(environment_index)
	var landscape:Dictionary=ValleyThemes.profile(_terrain_theme()) if _valley_trial() else {}
	env.background_mode = Environment.BG_COLOR
	env.background_color = palette.sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = palette.ambient
	env.ambient_light_energy = 0.22 if environment_index == 4 else 0.50
	if environment_index in [1, 2, 5] or _canyon_trial():
		env.fog_enabled = true
		env.fog_light_color = palette.sky
		env.fog_density = 0.012 if _canyon_trial() else 0.006

	environment.environment = env
	world.add_child(environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-30, -42, 0)
	sun.light_color = palette.sun
	sun.light_energy = 1.35
	sun.shadow_enabled = true

	world.add_child(sun)
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 9.5
	camera.position = Vector3(0, 22, 22)
	world.add_child(camera)
	camera.look_at(Vector3.ZERO, Vector3.UP)
	camera.current = true
	terrain = Terrain.new()
	world.add_child(terrain)
	terrain.palette = palette
	# The pre-launch visual seed never changes the combat model's seed.
	var visual_seed := terrain_seed_override if terrain_seed_override > 0 else (assault_seed if assault_seed != 0 else 42)
	await terrain.build(_canyon_trial(), _valley_trial(), visual_seed, _terrain_theme(), budget)
	if budget and not await budget.step(): return
	if _valley_trial():
		daylight_controller=ValleyAtmosphere.new()
		world.add_child(daylight_controller)
		if valley_quality != null:
			terrain.valley.apply_quality(valley_quality)
		await daylight_controller.setup(env,sun,terrain.valley,landscape,visual_seed,_terrain_theme(),daylight_override,valley_quality,valley_shadow_mode,budget)
		if budget and not await budget.step(): return
		var surface := terrain.valley.get_node("SculptedLiteTerrain") as MeshInstance3D
		(surface.material_override as ShaderMaterial).set_shader_parameter("engagement_readability",mobile_engagement_view)
	for i in range(3):
		var defenders: Array[Node3D] = []
		for j in Model.Checkpoints.COUNT:
			var garrison := _formation_mesh(HOSTILE, true, j, i)
			terrain.place_formation(garrison, i, terrain.checkpoint_distance(i, j))
			defenders.append(garrison)
			if budget and not await budget.step(): return
		groups.append({"player": _formation_mesh(ALLY, false), "enemy": defenders[0], "defenders": defenders})
	if budget: viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	map_container.resized.connect(_fit_camera)
	map_container.gui_input.connect(_map_input)

# Godot's directional atlas is renderer-wide. Only this exclusive ground
# battle overrides it, and restoration uses the platform's authored defaults.
func _apply_valley_shadow_atlas() -> void:
	var size := int(ProjectSettings.get_setting_with_override("rendering/lights_and_shadows/directional_shadow/size"))
	if valley_quality.shadow_atlas_size == size or DisplayServer.get_name() == "headless":
		return
	RenderingServer.directional_shadow_atlas_set_size(valley_quality.shadow_atlas_size, bool(ProjectSettings.get_setting_with_override("rendering/lights_and_shadows/directional_shadow/16_bits")))
	_valley_shadow_atlas_override = true

func _exit_tree() -> void:
	if _valley_shadow_atlas_override:
		RenderingServer.directional_shadow_atlas_set_size(int(ProjectSettings.get_setting_with_override("rendering/lights_and_shadows/directional_shadow/size")), bool(ProjectSettings.get_setting_with_override("rendering/lights_and_shadows/directional_shadow/16_bits")))
		_valley_shadow_atlas_override = false

func set_daylight(index:int)->void:
	if is_instance_valid(daylight_controller) and daylight_controller.phase_locked:return
	daylight_override=clampi(index,0,2)
	if is_instance_valid(daylight_controller):
		daylight_controller.set_phase(daylight_override)
	if is_instance_valid(daylight_button):
		daylight_button.text="LIGHT · "+ValleyAtmosphere.NAMES[daylight_override].to_upper()

func _cycle_daylight()->void:
	if is_instance_valid(daylight_controller):set_daylight((daylight_controller.phase+1)%3)


func _canyon_trial() -> bool:
	return not expedition_mode and environment_index == Environments.CANYON_TRIAL

func _valley_trial() -> bool:
	return expedition_mode or (environment_index >= Environments.VALLEY_TRIAL and environment_index <= Environments.LAST_VALLEY_TRIAL)

func _terrain_theme() -> int:
	return clampi(environment_index, 0, 5) if expedition_mode else Environments.valley_theme(environment_index)


func _fit_camera() -> void:
	if is_instance_valid(tactical): tactical.update_view(0.0)

func _process(delta: float) -> void:
	if not is_instance_valid(tactical): return
	_update_overlay_bounds()
	_update_top_shadows()
	if is_instance_valid(allocation_popup) and allocation_popup.shade.visible: allocation_popup.fit()
	tactical.update_view(delta)
	if is_instance_valid(daylight_controller):
		# Lens-space depth haze, scoped to generated valleys and camera mode.
		var lens_distance:=maxf(0.0,(camera.global_position-tactical.focus).dot(camera.global_basis.z))
		daylight_controller.set_view_lens(camera.fov,tactical.CANYON_FOV,lens_distance)
	if is_instance_valid(overview_button):
		var caption := "MAP" if tactical.engagement_focused and tactical.zoom > 1.25 else "LANE"
		if overview_button.text != caption: overview_button.text = caption
	if is_instance_valid(isometric_button):
		isometric_button.set_pressed_no_signal(tactical.isometric_view)
	if is_instance_valid(bookends):
		bookends.apply_camera(camera, groups)
		if bookends.visible and bookends.weight > 0.0: tactical.update_cutaway(0.0)
	for group in groups:
		for formation in [group.player] + group.defenders:
			var instrument = formation.get_node("FormationInstrument")
			instrument.orient(camera)
	var blocked: Array[Rect2] = tactical.occupied_rects()
	blocked.append_array(_hud_rects())
	var telemetry: Array[Rect2] = tactical.update_formation_readouts(blocked)
	blocked.append_array(telemetry)
	if feedback != null:
		feedback.update_readouts(camera, blocked, delta)

func _hud_rects() -> Array[Rect2]:
	var regions: Array[Rect2] = []
	for control in [status, resource_rows.player.heading.get_parent(), resource_rows.enemy.heading.get_parent(), footer, tray, left_commands, action_stack]:
		if is_instance_valid(control) and control.is_visible_in_tree() and control.size.y > 0.0:
			regions.append(control.get_global_rect())
	return regions


func _update_overlay_bounds() -> void:
	if not is_instance_valid(tactical) or not is_instance_valid(footer): return
	var map_rect := map_container.get_global_rect()
	# Side reserves do not consume the whole width. Leave the central
	# battlefield visible between them, especially on short mobile screens.
	var top := maxf(5.0, lane_stack.get_global_rect().end.y - map_rect.position.y + 4.0)
	var bottom := footer.get_global_rect().position.y - map_rect.position.y - 4.0
	tactical.set_safe_area(Rect2(5.0, top, maxf(1.0, map_rect.size.x - 10.0), maxf(1.0, bottom - top)))
	bottom_veil.offset_top = -maxf(60.0, map_rect.size.y - bottom + 20.0)


func _set_hand_retracted(value: bool) -> void:
	hand_retracted = value
	tray.visible = not value
	# The three fronts must remain readable through the autonomous volley.
	lane_stack.visible = true
	# Settings stays accessible during autonomous combat, even with hand retracted.
	allocation_button.visible = not value
	discard_button.visible = not value
	pass_button.visible = not value
	_update_overlay_bounds.call_deferred()


func _map_input(event: InputEvent) -> void:
	if is_instance_valid(tactical) and tactical.handle_input(event, _select_lane):
		map_container.accept_event()


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo: return
	if event.ctrl_pressed or event.alt_pressed or event.meta_pressed: return
	var key: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
	if key not in [KEY_A, KEY_D]: return
	if not _allocation_usable() or not is_instance_valid(tactical): return
	# Modal controls and restricted tutorial steps own their input; lane
	# navigation must not steal focus or change the selection behind them.
	if help_overlay.shade.visible or settings_button.menu.shade.visible or allocation_popup.shade.visible: return
	if is_instance_valid(bookends) and bookends.visible: return
	if is_instance_valid(assault_tutorial) and assault_tutorial.focus.active \
			and assault_tutorial.step != AssaultTutorial.Step.LANE: return
	var arrow: Button = tactical.lane_arrows[0 if key == KEY_A else 1]
	if arrow.disabled: return
	arrow.pressed.emit()
	get_viewport().set_input_as_handled()

func _formation_mesh(tint: Color, enemy: bool, stage := 0, lane := 0) -> Node3D:
	var group := Node3D.new()
	world.add_child(group)
	for i in range(6):
		var unit := Node3D.new()
		var mobile_visual := _valley_trial() and mobile_engagement_view
		var spacing := 1.10 if mobile_visual else .84
		unit.position = Vector3(float(i / 2) * (-spacing if not enemy else spacing), 0, -0.70 if i % 2 == 0 else 0.70)
		unit.set_meta("road_offset", unit.position)
		unit.scale = Vector3.ONE * (1.55 if mobile_visual else 1.12)
		group.add_child(unit)
		if _valley_trial():
			FormationVisuals.add_vehicle(unit, enemy)
		elif enemy:
			_build_emplacement(unit, stage, lane, i)
		else:
			_parts.box(unit, Vector3(0, 0.23, 0), Vector3(0.63, 0.34, 0.46), tint.darkened(0.22))
			_parts.box(unit, Vector3(0, 0.49, 0), Vector3(0.34, 0.25, 0.32), tint)
			_parts.box(unit, Vector3(0.25, 0.5, 0), Vector3(0.44, 0.10, 0.10), tint.lightened(0.25))
	var instrument := FormationInstrument.new()
	instrument.name = "FormationInstrument"
	instrument.configure(tint, _parts)
	group.add_child(instrument)
	if _valley_trial(): FormationVisuals.add_outline(group, enemy)
	if _valley_trial() and valley_shadow_mode == ValleyLaunch.Shadows.BAKED:
		BakedShadows.add_contacts(group)
	return group

func _build_emplacement(unit: Node3D, stage: int, lane: int, index: int) -> void:
	var steel := Color("455467").lerp(Color("77665f"), lane * 0.2)
	var height := 0.24 + stage * 0.14
	_parts.box(unit, Vector3(0, height * 0.5, 0), Vector3(0.72, height, 0.78), steel)
	if index % 2 == 0:
		_parts.box(unit, Vector3(0, height + 0.16, 0), Vector3(0.42 + stage * 0.09, 0.30, 0.42), steel.lightened(0.22))
		_parts.box(unit, Vector3(-0.32, height + 0.22, 0), Vector3(0.55, 0.12 + stage * 0.035, 0.14), Color("252f39"))
	else:
		_parts.box(unit, Vector3(0, height + 0.22, 0), Vector3(0.22, 0.42 + stage * 0.12, 0.38 + stage * 0.08), steel.lightened(0.14))
	_parts.box(unit, Vector3(-0.35, height + 0.06, 0), Vector3(0.035, 0.09, 0.22), HOSTILE, FormationVisuals.Parts.Finish.LAMP)


func _battle_bounds() -> Rect2:
	return BattleLayout.safe_bounds(size, BattleLayout.safe_insets(self))

func _reset_card_motion() -> void:
	if is_instance_valid(card_motion):
		remove_child(card_motion)
		card_motion.queue_free()
	card_motion = preload("res://scenes/card_motion.tscn").instantiate()
	add_child(card_motion)
	card_motion.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	card_motion.shared_face_template = cards[0]
	card_motion.shared_enemy_profile = enemy_profile

func _restart() -> void:
	var audio := get_node_or_null("/root/Sfx")
	if audio != null: audio.stop_ground(self)
	if is_instance_valid(bookends): bookends.cancel()
	revision += 1
	_reset_card_motion()
	busy = false
	discard_mode = false
	phase_text = ""
	cue_lane = -1
	feedback.clear()
	allocation_popup.dismiss()
	for group in groups:
		var withdrawal: Tween = group.get("withdrawal")
		if withdrawal != null and withdrawal.is_valid(): withdrawal.kill()
		group.erase("withdrawal")
		group.player.show()
		for formation in [group.player] + group.defenders:
			formation.get_node("FormationInstrument").reset_feedback()
	_set_hand_retracted(false)
	tactical.reset_view()
	selected = 1
	if is_instance_valid(model): model.free()
	model = Model.new()
	add_child(model)
	model.configure(player_profile, enemy_profile, player_pool, assault_seed, player_values, identity_weights, opening_relief, command_collapse)
	if not expedition_mode:
		var cosmetic := RandomNumberGenerator.new()
		cosmetic.randomize()
		planet_name = Names.system_name(cosmetic.randi(), 1) + " II"
	var music := get_node_or_null("/root/Music")
	if music != null: music.play_battle(0.45, "ground")
	_refresh(false)
	if tactical.mobile_engagement:
		tactical.focus_lane(selected)
		tactical.initialized = false
		tactical.update_view(0.0)

func _select_lane(i: int, focus_camera := false) -> void:
	if not is_instance_valid(model) or busy or not model.active_lane(i): return
	selected = i
	if is_instance_valid(assault_tutorial): assault_tutorial.lane_selected()
	if focus_camera or tactical.mobile_engagement or tactical.isometric_view: tactical.focus_lane(i)
	_refresh(false)

func _build_resources(parent: Control, side: String, tint: Color) -> void:
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 2)
	parent.add_child(column)
	var heading := _label(column, "", 25)
	heading.uppercase = true
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if side == "player" else HORIZONTAL_ALIGNMENT_RIGHT
	heading.add_theme_font_override("font", Typography.face(Typography.Identity))
	heading.add_theme_color_override("font_color", Color("#f0f8ff"))
	heading.add_theme_color_override("font_outline_color", Color("#030912"))
	heading.add_theme_constant_override("outline_size", 3)
	heading.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var rule := ColorRect.new()
	rule.color = Color(tint, .76)
	rule.custom_minimum_size.y = 1
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(rule)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 5)
	column.add_child(row)
	var values := {}
	for index in Model.Ship.RESOURCES.size():
		var key: String = Model.Ship.RESOURCES[index]
		var tile := Control.new()
		tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tile.custom_minimum_size = Vector2(82, 27)
		row.add_child(tile)
		var glyph := Glyph.new()
		glyph.name = "ResourceGlyph"
		glyph.kind = key
		glyph.ink = Holo.family(key)
		tile.add_child(glyph)
		var count := _label(tile, "", 27)
		count.name = key
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		count.add_theme_font_override("font", Typography.face(Typography.Reserve))
		count.add_theme_color_override("font_color", Holo.family(key))
		var income := _label(tile, "", 15)
		income.name = Model.Ship.PRODUCTION[index]
		income.add_theme_font_override("font", Typography.face(Typography.Reserve))
		income.add_theme_color_override("font_color", Holo.family(key).lightened(0.3))
		for readout in [count, income]:
			readout.add_theme_color_override("font_outline_color", Color("#030912"))
			readout.add_theme_constant_override("outline_size", 3)
		count.set_meta("income_label", income)
		values[key] = count
		tile.size = tile.custom_minimum_size
		BattleLayout._fit_console_resource(tile, index)
		tile.resized.connect(BattleLayout._fit_console_resource.bind(tile, index))
	resource_rows[side] = {"heading": heading, "values": values}


func _refresh_resources() -> void:
	for side in ["player", "enemy"]:
		var row: Dictionary = resource_rows[side]
		row.heading.text = player_profile.ship_name if side == "player" else planet_name
		for i in Model.Ship.RESOURCES.size():
			var key: String = Model.Ship.RESOURCES[i]
			var label: Label = row.values[key]
			var income: Label = label.get_meta("income_label")
			income.text = BattleLayout.production_caption(model.shared[side][Model.Ship.PRODUCTION[i]], "", true)
			income.tooltip_text = "%s %+d per turn" % [str(Model.Ship.PRODUCTION[i]).capitalize(), model.shared[side][Model.Ship.PRODUCTION[i]]]
			var value := str(model.shared[side][key])
			if label.text != value:
				label.text = value
				label.modulate = Color.WHITE
				if label.has_meta("pulse"):
					var prior: Tween = label.get_meta("pulse")
					if prior.is_valid(): prior.kill()
				if preload("res://scripts/ui/menu_preferences.gd").ui_motion() > 0:
					label.modulate = Color(1.7, 1.7, 1.7)
					var pulse := label.create_tween()
					pulse.tween_property(label, "modulate", Color.WHITE, 0.35)
					label.set_meta("pulse", pulse)

func _refresh(animate: bool) -> void:
	if not model.active_lane(selected):
		for i in range(3):
			if model.active_lane(i):
				selected = i
				break
	var objective := model.outcome if not model.outcome.is_empty() else ("VICTORY GUARANTEED" if model.can_claim_victory() else "SECURE TWO LANES")
	status.text = "ROUND %d · %d/3 SECURED · %s" % [model.round_number, model.secured_count(), objective]
	_refresh_resources()
	var fronts := model.lane_views()
	tactical.sync(fronts, selected, cue_lane, cue_color, busy)
	var usable := not busy and model.current_actor == "player" and model.outcome.is_empty()
	if not usable: discard_mode = false
	for i in cards.size():
		var card: Resource = model.hands.player.cards[i]
		var face = cards[i]
		face.visible = card != null
		if card == null: continue
		var i_lane: int = model.target_lane("player", i, selected)
		if i_lane < 0: i_lane = selected # Terminal hand display only.
		var price := Persistent.cost(card, model.snapshot("player", i_lane))
		var displayed: Resource = Model.GroundCards.display(card, model.hands.player.tactical_extra_used)
		if price != card.cost:
			displayed.set_meta("payable_cost", price)
			displayed.set_meta("card_identity", card.identity_key())
		face.card_data = displayed
		face.set_armed(model.trap_slot("player") == i)
		var allowed: bool = usable and model.can_use("player", i, selected, discard_mode)
		face.set_playable(allowed, int(allowed))
		face.set_discardable(usable and model.can_use("player", i, selected, true))
	_refresh_hand_faces()
	discard_button.disabled = not usable
	discard_button.tooltip_text = "Cancel discard mode" if discard_mode else "Choose a card to recover its listed resources."
	discard_button.accessibility_name = "Cancel discard" if discard_mode else "Discard card"
	discard_glyph.ink = Color("#f09389").lightened(0.35) if discard_mode else Color("#f09389")
	discard_glyph.queue_redraw()
	discard_button.set_pressed_no_signal(discard_mode)
	turn_title.text = model.outcome.to_upper() if not model.outcome.is_empty() else ("GROUND COMBAT" if hand_retracted else ("YOUR TURN" if model.current_actor == "player" else "ENEMY TURN"))
	turn_title.add_theme_color_override("font_color", ALLY if model.current_actor == "player" else HOSTILE)
	allocation_button.disabled = not usable
	allocation_popup.set_mode(model.hands.player.allocation_mode)
	if not usable: allocation_popup.dismiss()
	pass_button.disabled = not usable
	exit_button.text = "CLAIM" if model.can_claim_victory() else ""
	exit_button.disabled = model.can_claim_victory() and not usable
	exit_button.tooltip_text = "Claim victory now, or secure the last lane for +30% rewards and an extra card upgrade." if model.can_claim_victory() else ("Withdraw to Starfront" if expedition_mode else "Exit to title")
	exit_button.accessibility_name = "Claim victory" if model.can_claim_victory() else exit_button.tooltip_text
	exit_button.queue_redraw()
	restart_button.disabled = busy
	var message := model.last_order
	if message.is_empty(): message = "ALLIED COMMAND"
	if not model.outcome.is_empty(): message = model.outcome + " · " + message
	notice.text = phase_text if not phase_text.is_empty() else message
	notice.tooltip_text = notice.text
	tray.modulate.a = 0.35 if feedback.overlay.visible else 1.0
	_sync_world(fronts, animate)
	if tactical.mobile_engagement and not busy and not tactical.directing and tactical.engagement_focused and tactical.engagement_lane != selected:
		tactical.focus_lane(selected)
	if not animate: tactical.update_view(0.0)

func _refresh_hand_faces() -> void:
	if not is_instance_valid(model): return
	for i in cards.size():
		var face: Control = cards[i]
		var definition: Resource = model.hands.player.cards[i]
		if definition == null: continue
		var refund := ""
		if discard_mode:
			refund = "Disarm\nNo refund" if face.armed else "+%d\n%s" % [floori(definition.cost / 3.0), definition.family.capitalize()]
		face.set_battle_hand_face(BattleDesign, BattleDesign.streamlined_hand, discard_mode, refund, CardPreferences.ui_motion() > 0 and not discard_mode)
	_fit_hand_console()

func _toggle_discard() -> void:
	if not _allocation_usable(): return
	discard_mode = not discard_mode
	_refresh(false)

func _choose_card(slot: int) -> void:
	_player_order(slot, discard_mode)

func _sync_world(fronts: Array[Dictionary], animate: bool) -> void:
	for i in range(3):
		_sync_formation_lane(i, fronts[i], animate)


func _sync_formation_lane(i: int, lane: Dictionary, animate: bool) -> void:
	var group := groups[i]
	var checkpoint := mini(lane.conquered, Model.Checkpoints.COUNT - 1)
	var active: bool = lane.status.is_empty()
	var allied: Node3D = group.player
	group.enemy = group.defenders[checkpoint]
	var tint: Color = cue_color.darkened(0.35) if i == cue_lane else (Color("456060") if i == selected else terrain.palette.road)
	terrain.sync_lane(i, lane, tint)
	for j in group.defenders.size():
		_sync_units(group.defenders[j], lane.enemy, j == checkpoint and active, active, animate)
	_sync_units(allied, lane.player, lane.player.hull > 0, active, animate)
	if _valley_trial():
		var focused := active and (i == selected or i == cue_lane)
		for j in group.defenders.size():
			FormationVisuals.update_outline(group.defenders[j], terrain.valley, focused and j == checkpoint)
		FormationVisuals.update_outline(allied, terrain.valley, focused)
	var distance: float = terrain.engagement_distance(i, lane.conquered)
	var previous := float(allied.get_meta("road_distance", distance))
	if lane.status == "lost": distance = previous
	var movement: Tween = group.get("movement")
	if movement != null and movement.is_valid(): movement.kill()
	if animate and not is_equal_approx(previous, distance):
		allied.set_meta("dust_distance", previous)
		movement = allied.create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		# Let the existing enemy destruction feedback register before advancing.
		movement.tween_interval(CONQUEST_HOLD)
		movement.tween_method(_advance_with_dust.bind(allied, i), previous, distance, ADVANCE_TIME)
		group.movement = movement
	else:
		_move_along_road(distance, allied, i)

func _sync_units(group: Node3D, formation: Dictionary, present: bool, active: bool, animate: bool) -> void:
	var count := clampi(ceili(float(formation.hull) / formation.hull_capacity * 6.0), 0, 6)
	for j in range(6): (group.get_child(j) as Node3D).visible = j < count and present
	if _valley_trial() and valley_shadow_mode == ValleyLaunch.Shadows.BAKED:
		BakedShadows.show_contacts(group, count if present else 0)
	group.get_node("FormationInstrument").sync(formation, present, active, animate)


# Only animated advances emit dust; initial placement and refreshes stay quiet.
func _advance_with_dust(distance: float, group: Node3D, lane: int) -> void:
	_move_along_road(distance, group, lane)
	var last := float(group.get_meta("dust_distance", distance))
	if absf(distance - last) < 1.0: return
	group.set_meta("dust_distance", distance)
	var heading: Vector3 = terrain.direction(lane, distance) * signf(distance - last)
	var point := group.position - heading * 0.9 + Vector3.UP * 0.3
	feedback.movement_dust(point, heading, terrain.palette.shoulder)

func _move_along_road(distance: float, group: Node3D, lane: int) -> void:
	group.set_meta("road_distance", distance)
	terrain.place_formation(group, lane, distance)
	if is_instance_valid(tactical): tactical.update_progress_fill(lane)

func _alive(ticket: int) -> bool:
	return ticket == revision and is_inside_tree() and not is_queued_for_deletion()

func _wait(seconds: float, ticket: int) -> bool:
	await get_tree().create_timer(seconds, false).timeout
	return _alive(ticket)

func _show_phase(caption: String, lane := -1, color := Color.WHITE, animate := false) -> void:
	phase_text = caption
	cue_lane = lane
	cue_color = color
	_refresh(animate)

func _all_values() -> Dictionary:
	return {"shared": model.shared.duplicate(true), "lanes": model.lane_views()}

func _checkpoint_feedback(i: int, before: Dictionary, after: Dictionary) -> String:
	var conquest := ""
	if after.conquered > before.conquered:
		conquest = str(before.enemy.designation) + " NEUTRALIZED"
		feedback.checkpoint_destroyed(i, conquest)
	if after.status == "secured" and before.status != "secured":
		feedback.float_text(i, "player", "LANE SECURED", ALLY, 2.0)
		Sound.ground(&"lane_secured", self, &"result_reveal", 0.8)
	elif after.status == "lost" and before.status != "lost":
		feedback.float_text(i, "player", "LANE LOST", HOSTILE, 2.0)
		Sound.ground(&"lane_lost", self, &"", 0.8)
	elif not conquest.is_empty():
		feedback.float_text(i, "player", "ADVANCING", ALLY, 2.0)
		Sound.ground(&"advance", self, &"", 0.7)
	return conquest

func _present_reinforcements() -> void:
	for entry in model.reinforcements:
		var text := "REINFORCEMENTS +%d Health · +%d Armor" % [entry.hull, entry.shields]
		feedback.float_text(entry.lane, entry.side, text, ALLY if entry.side == "player" else HOSTILE, 2.0)
		feedback.restoration(entry.lane, entry.side, entry.hull, entry.shields)
		Sound.ground(&"reinforcements", self, &"", 0.75)
		if notice != null:
			notice.text = "%s %s / REINFORCEMENTS REDISTRIBUTED" % [Model.NAMES[entry.from].to_upper(), "SECURED" if entry.side == "player" else "LOST"]

	# The model has already applied transfers once. Let the final road advance
	# and the receiving formation's feedback finish, then remove the departing
	# formation as a whole (including its outline, contact shadow and readout).
	for i in groups.size():
		if model.lanes[i].status != "secured": continue
		var group := groups[i]
		var allied: Node3D = group.player
		if not allied.visible or group.has("withdrawal"): continue
		var distance := float(terrain.engagement_distance(i, Model.Checkpoints.COUNT))
		var remaining_advance := not is_equal_approx(float(allied.get_meta("road_distance", distance)), distance)
		var delay := CONQUEST_HOLD + ADVANCE_TIME if remaining_advance else 0.65
		var withdrawal := allied.create_tween()
		group.withdrawal = withdrawal
		withdrawal.tween_interval(delay)
		withdrawal.tween_callback(allied.hide)


func _turn_feedback(before: Dictionary, side: String) -> bool:
	var after := _all_values()
	var detail := Feedback.shared_delta(before.shared[side], after.shared[side])
	feedback.shared_sounds(before.shared[side], after.shared[side], resource_rows[side].values)
	var local := PackedStringArray()
	var conquered := false
	for i in range(3):
		for owner in ["player", "enemy"]:
			var old: Dictionary = before.lanes[i][owner]
			var now: Dictionary = model.turn_impact[i][owner]
			var change := Feedback.formation_delta(old, now)
			if not change.is_empty():
				local.append("%s %s: %s" % [Model.NAMES[i], "allied" if owner == "player" else "hostile", change])
				feedback.formation_effect(i, owner, old, now)
		var conquest := _checkpoint_feedback(i, before.lanes[i], after.lanes[i])
		if not conquest.is_empty():
			conquered = true
			local.append(conquest)
	var caption := "%s LOGISTICS · %s" % ["ALLIED" if side == "player" else "HOSTILE",
		detail if not detail.is_empty() else "No income"]
	if not local.is_empty(): caption += " · " + " / ".join(local)
	_show_phase(caption, -1, Color.WHITE, conquered)
	_present_reinforcements()
	return conquered

func _present_order(side: String, slot: int, lane: int, discard: bool, replacement := -1) -> Dictionary:
	if not model.can_use(side, slot, lane, discard, replacement): return {}
	var ticket := revision
	var global_order := model.is_global_order(side, slot, discard)
	var actual_lane := model.target_lane(side, slot, lane, discard)
	var card: Resource = model.hands[side].cards[slot]
	var actor_color := ALLY if side == "player" else HOSTILE
	var private_order: bool = (not discard and card.effects.has("trap")) or model.trap_slot(side) == slot
	var hidden: bool = side == "enemy" and (private_order or discard)
	var caption := "%s %s · %s" % ["ALLIED" if side == "player" else "HOSTILE", "DISCARD" if discard else "ORDER", "ORBITAL" if global_order else Model.NAMES[actual_lane]]
	if hidden: caption = "HOSTILE DISCARD" if discard else "HOSTILE ORDER"
	var display_name: String = ("Hidden card" if discard else "Hidden trap") if hidden else Model.GroundCards.title(card.card_name)
	# Start enemy framing at the declaration, while the existing shared
	# played-card reveal is animating. Use an isolated copy of the exact
	# resolver inputs; only the real action callback may mutate the battle.
	var directed := side == "enemy"
	if directed:
		tactical.begin_direction()
		if not private_order and not discard and _predict_durability(side, actual_lane, card):
			tactical.direct_lane(actual_lane)
		else:
			tactical.direct_overview()
	_show_phase(caption + " · " + display_name, -1 if global_order or hidden else actual_lane, actor_color)
	var outcome := {}
	var commit := func():
		var resolved: Dictionary = await _resolve_presented_order(side, slot, lane, discard, replacement, ticket, global_order, actual_lane, card, actor_color, caption, private_order)
		outcome.merge(resolved, true)
	var motion = card_motion
	motion.settings.enabled = CardPreferences.ui_motion() > 0
	# Match starship battles: an armed/arming trap is not an ordinary card reveal.
	if private_order:
		Sound.play(&"card_discard" if discard else &"card_play", self)
		await commit.call()
	else:
		var source: Control = cards[slot] if side == "player" else null
		var face := Model.GroundCards.display(card, model.hands[side].tactical_extra_used)
		var price := Persistent.cost(card, model.snapshot(side, actual_lane))
		if not discard and price != card.cost:
			face.set_meta("payable_cost", price)
			face.set_meta("card_identity", card.identity_key())
		await motion.animate_action(face, source, side, discard, commit)
	if not _alive(ticket): return {}
	await motion.finish_player_action()
	if not _alive(ticket): return {}
	if directed or tactical.directing: tactical.finish_direction()
	return outcome

# Enemy-only advance cue. Resolve a nonprivate visible card against independent
# dictionaries and a cloned RNG. No hand operations, payment, lane settlement,
# or live RNG state are changed by the camera. The actual result remains the
# authority at the impact cue (including reactions and stored-value caps).
func _predict_durability(side: String, lane: int, card: Resource) -> bool:
	var opponent := Model.other(side)
	var before := model.lane_view(lane)
	var actor := model.snapshot(side, lane)
	var target := model.snapshot(opponent, lane)
	var copy_rng := RandomNumberGenerator.new()
	copy_rng.state = model.rng.state
	if not CardEffects.play(card, actor, target, copy_rng): return false
	var impact := {side: actor, opponent: target}
	for owner in [side, opponent]:
		var values: Dictionary = impact[owner]
		values.hull = maxi(0, values.hull)
		values.shields = maxi(0, values.shields)
		if owner == "enemy":
			values.hull = mini(values.hull, before.enemy.hull_capacity)
			values.shields = mini(values.shields, before.enemy.armor_capacity)
	return order_changes_durability(before, impact)

func _resolve_presented_order(side: String, slot: int, lane: int, discard: bool, replacement: int, ticket: int, global_order: bool, actual_lane: int, card: Resource, actor_color: Color, caption: String, private_order: bool) -> Dictionary:
	# The shared CardMotion already waits for its reveal/activation. Do
	# not add a second long pre-action hold. Concealed traps still get a
	# brief acknowledgement because there is no ordinary card reveal.
	if not _alive(ticket) or not (await _wait(1.0 if private_order and side == "player" else 0.25, ticket)): return {}
	var before := _all_values()
	var result := model.play(side, slot, lane, discard, replacement)
	if result.is_empty():
		feedback.hide_order()
		return {}
	var after := _all_values()
	# Trust only the actual committed durability for the impact. A global
	# order can trigger a real local reaction, and a heal at full armor
	# can be a no-op. Do not restart the enemy camera or its saved view.
	var focused_card := not discard and actual_lane >= 0 and order_changes_durability(before.lanes[actual_lane], result.impact)
	if focused_card:
		if side == "player": tactical.begin_direction()
		var already_framed := tactical.directing and tactical.engagement_lane == actual_lane
		tactical.direct_lane(actual_lane)
		if not already_framed and tactical.directing and not (await _wait(0.30, ticket)): return {}
	elif side == "enemy":
		tactical.direct_overview()
	var messages := PackedStringArray()
	if not discard and not result.armed and int(result.report.get("direct_damage", 0)) > 0:
		feedback.card_tracer(actual_lane, side, card)
		Sound.ground(Sound.GroundBank.orbital_cue(card), self, &"weapon_discharge", 0.65)
		if not (await _wait(0.45, ticket)): return {}
	for owner in [side, Model.other(side)]:
		var old: Dictionary = before.lanes[actual_lane][owner]
		var now: Dictionary = result.impact[owner]
		var local := Feedback.formation_delta(old, now)
		var reserves := Feedback.shared_delta(before.shared[owner], after.shared[owner])
		var label := "Allied" if owner == "player" else "Hostile"
		if not local.is_empty():
			messages.append(label + " " + local)
			feedback.formation_effect(actual_lane, owner, old, now)
		if not reserves.is_empty():
			messages.append(label + " reserves " + reserves)
		var sound_before: Dictionary = before.shared[owner].duplicate()
		if owner == side: sound_before[card.family] -= int(result.paid)
		if not reserves.is_empty():
			feedback.shared_sounds(sound_before, after.shared[owner], resource_rows[owner].values)
		else:
			feedback.shared_gains(sound_before, after.shared[owner], resource_rows[owner].values)
		var effects := Feedback.effect_delta(old, now)
		if not effects.is_empty(): messages.append(label + " " + effects)
		var shared_effects := Feedback.effect_delta(before.shared[owner], after.shared[owner])
		if not shared_effects.is_empty(): messages.append(label + " " + shared_effects)
	if not private_order and not discard and not result.armed:
		var changed_status := false
		for owner in [side, Model.other(side)]:
			changed_status = changed_status or not Feedback.effect_delta(before.lanes[actual_lane][owner], result.impact[owner]).is_empty()
			changed_status = changed_status or not Feedback.effect_delta(before.shared[owner], after.shared[owner]).is_empty()
		if changed_status: Sound.ground(&"status", self, &"", 0.65)
	if not global_order and not discard and not result.armed and int(result.report.get("direct_damage", 0)) <= 0:
		feedback.support_pulse(actual_lane, side)
	if not result.trap.is_empty():
		var trap_instrument = groups[actual_lane][Model.other(side)].get_node("FormationInstrument")
		var trap_title := Model.GroundCards.title(str(result.trap.get("name", "Reaction")))
		trap_instrument.reveal_trap(trap_title)
		messages.append("TRAP TRIGGERED: " + trap_title)
		Sound.play(&"trap_trigger", self)
	if result.armed: messages.append("Trap armed")
	if result.disarmed: messages.append("Trap disarmed")
	if not result.tactic.is_empty(): messages.append("Hand tactic: " + str(result.tactic.get("kind", "")))
	var conquest := _checkpoint_feedback(actual_lane, before.lanes[actual_lane], after.lanes[actual_lane])
	if not conquest.is_empty(): messages.append(conquest)
	if result.extra:
		messages.append("PLAY AGAIN")
		Sound.ground(&"extra", self, &"", 0.7)
	if int(result.paid) > 0: messages.insert(0, "Cost %d %s" % [result.paid, card.family.capitalize()])
	var effects_text := " · ".join(messages) if not messages.is_empty() else "No numerical change"
	_show_phase(caption + " RESOLVED · " + effects_text, actual_lane if focused_card or (not global_order and side == "player") else -1, actor_color, not conquest.is_empty())
	_present_reinforcements()
	# Let the result breathe; checkpoint advancement keeps its full
	# destruction hold and movement time before the next action.
	var result_hold := CONQUEST_HOLD + ADVANCE_TIME + 0.10 if not conquest.is_empty() else 0.85
	if not (await _wait(result_hold, ticket)): return {}
	feedback.hide_order()
	return result

static func order_changes_durability(before: Dictionary, impact: Dictionary) -> bool:
	for owner in ["player", "enemy"]:
		if not before.has(owner) or not impact.has(owner): continue
		if before[owner].hull != impact[owner].hull or before[owner].shields != impact[owner].shields: return true
	return false

func _player_order(slot: int, discard: bool) -> void:
	if busy or model.current_actor != "player" or not model.can_use("player", slot, selected, discard): return
	if not discard and is_instance_valid(assault_tutorial): assault_tutorial.played_card()
	busy = true
	discard_mode = false
	var ticket := revision
	var result := await _present_order("player", slot, selected, discard)
	if not _alive(ticket): return
	if result.is_empty() or result.extra or not model.outcome.is_empty():
		busy = false
		_show_phase("ALLIED EXTRA ACTION" if result.get("extra", false) else (model.outcome if not model.outcome.is_empty() else "ALLIED COMMAND"))
		if not model.outcome.is_empty():
			Sound.ground(Sound.GroundBank.outcome_cue(model.outcome), self, (&"ui_select" if model.outcome == "VICTORY" else &"result_reveal"), Sound.GroundBank.outcome_gain(model.outcome))
			_finish_expedition_result()
		return
	await _next_round()

func _pass() -> void:
	if not busy and model.current_actor == "player" and model.outcome.is_empty():
		if is_instance_valid(assault_tutorial): assault_tutorial.passed()
		discard_mode = false
		_next_round()

func _next_round() -> void:
	busy = true
	var ticket := revision
	var before := _all_values()
	model.finish_turn()
	var moved := _turn_feedback(before, "enemy")
	if not (await _wait(2.0 + CONQUEST_HOLD if moved else 1.15, ticket)): return
	var acted := false
	for count in range(8):
		if not model.outcome.is_empty(): break
		var move := model.enemy_move()
		if move.is_empty(): break
		var result := await _present_order("enemy", move.slot, move.lane, move.discard, move.get("selected", -1))
		if not _alive(ticket): return
		if result.is_empty(): break
		acted = true
		if not result.extra: break
	if not acted and model.outcome.is_empty():
		_show_phase("HOSTILE COMMAND PASSES")
		if not (await _wait(1.0, ticket)): return
	if model.outcome.is_empty():
		_set_hand_retracted(true)
		_show_phase("GROUND COMBAT · All active fronts exchange fire")
		# Commit exactly one simultaneous model round. Present its immutable
		# reports separately, leaving every other formation at the pre-round pose.
		model.finish_turn(true)
		var volleys: Array[Dictionary] = model.last_volley.duplicate(true)
		tactical.begin_direction()
		for n in volleys.size():
			var volley: Dictionary = volleys[n]
			var i: int = volley.lane
			cue_lane = i
			tactical.direct_lane(i)
			if not (await _wait(0.25, ticket)): return
			notice.text = "GROUND COMBAT · " + Model.NAMES[i]
			if volley.allied_fire > 0 or volley.hostile_fire > 0:
				if volley.allied_fire > 0: feedback.tracer(i, "player", false)
				if volley.hostile_fire > 0: feedback.tracer(i, "enemy", false)
				Sound.play(&"weapon_kinetic", self, 0.6)
			if not (await _wait(0.5, ticket)): return
			for owner in ["player", "enemy"]:
				feedback.formation_effect(i, owner, volley.before[owner], volley.after[owner])
			# Only this lane reveals its new values and position at impact.
			var lane_after: Dictionary = volley.settled
			var conquest := _checkpoint_feedback(i, volley.before, lane_after)
			if not conquest.is_empty(): notice.text = conquest
			_sync_formation_lane(i, lane_after, true)
			var visible_fronts := tactical.lanes.duplicate()
			visible_fronts[i] = lane_after
			tactical.sync(visible_fronts, selected, cue_lane, cue_color, busy)
			if n < volleys.size() - 1:
				if not (await _wait(maxf(LANE_STAGGER - 0.75, CONQUEST_HOLD + ADVANCE_TIME + .10) if not conquest.is_empty() else LANE_STAGGER - 0.75, ticket)): return
			else:
				if not (await _wait(1.75 + (CONQUEST_HOLD if not conquest.is_empty() else 0.0), ticket)): return
		tactical.finish_direction()
		_show_phase("GROUND COMBAT RESOLVED")
		_present_reinforcements()

		if model.outcome.is_empty():
			var pre_income := _all_values()
			model.begin_turn("player")
			moved = _turn_feedback(pre_income, "player")
			if not (await _wait(2.0 + CONQUEST_HOLD if moved else 1.15, ticket)): return
	busy = false
	_set_hand_retracted(false)
	_show_phase("ALLIED COMMAND" if model.outcome.is_empty() else model.outcome)
	if not model.outcome.is_empty():
		Sound.ground(Sound.GroundBank.outcome_cue(model.outcome), self, (&"ui_select" if model.outcome == "VICTORY" else &"result_reveal"), Sound.GroundBank.outcome_gain(model.outcome))
		_finish_expedition_result()

func _finish_expedition_result() -> void:
	if not expedition_mode or result_sent: return
	var ticket := revision
	if is_instance_valid(bookends): bookends.depart(self, model.outcome)
	if await _wait(1.4 if Bookends.enabled() else 0.01, ticket): _exit()

func _request_exit() -> void:
	if model.can_claim_victory():
		if busy or result_sent or not model.claim_victory(): return
		_show_phase(model.outcome)
		Sound.ground(Sound.GroundBank.outcome_cue(model.outcome), self, (&"ui_select" if model.outcome == "VICTORY" else &"result_reveal"), Sound.GroundBank.outcome_gain(model.outcome))
		if expedition_mode:
			_finish_expedition_result()
			return
	if not expedition_mode or not Bookends.enabled():
		_exit()
		return
	if result_sent or (is_instance_valid(bookends) and bookends.departing): return
	revision += 1
	busy = true
	var ticket := revision
	bookends.depart(self, model.outcome)
	if await _wait(1.4, ticket): _exit()

func _exit() -> void:
	if is_instance_valid(bookends): bookends.cancel()
	if expedition_mode:
		if result_sent: return
		result_sent = true
		revision += 1
		assault_finished.emit(model.outcome == "VICTORY", model.secured_count())
		return
	if has_node("SceneLoadingCover"): return
	revision += 1
	busy = true
	var cover := LoadingCover.mount(self, "RETURNING TO DRYDOCK", "Preparing the launch bay")
	await cover.painted()
	if not is_inside_tree() or is_queued_for_deletion(): return
	var tree := get_tree()
	var menu = load("res://scenes/battle_setup.tscn").instantiate()
	tree.root.add_child(menu)
	tree.current_scene = menu
	cover.reparent(menu, false)
	cover.release()
	queue_free()
