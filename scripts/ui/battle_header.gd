extends RefCounted
## Fits two ship identities and a dedicated, event-driven round readout.
const SkinTheme = preload("res://scripts/ui/holographic/skin.gd")
const Motion = preload("res://scripts/ui/holographic/motion.gd")
const SignalAccent = preload("res://scripts/ui/battle_signal.gd")
const Sound = preload("res://scripts/audio/sfx.gd")
const GradientShader = preload("res://shaders/battle_header_gradient.gdshader")
const Display = preload("res://assets/fonts/ui/aerospace_display.tres")
const Typography = preload("res://scripts/ui/holographic/typography.gd")
const CornerShader = preload("res://shaders/tactical_corner.gdshader")

var player: Label
var enemy: Label
var turn: Label
var round_label: Label
var player_info: Button
var _backdrops: Dictionary = {}
var enemy_trap: Control
var _owner := ""
var _extra_action: Tween
var _identity_rails: Dictionary = {}
var _identity_fins: Dictionary = {}
var _turn_plate: Panel
var _turn_frame: SkinTheme.Frame
var _turn_ink := Color.WHITE
var _corners: Array[ColorRect] = []


func _init(board: Control, open_player: Callable) -> void:
	player = board.get_node("PlayerIdentity")
	enemy = board.get_node("ModeLabel")
	turn = board.get_node("TurnLabel")
	round_label = turn.get_node("Round")
	var palette := SkinTheme.DEFAULT
	for mirrored in [false, true]:
		var corner := ColorRect.new()
		corner.name = "EnemyHeaderContrast" if mirrored else "PlayerHeaderContrast"
		corner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var material := ShaderMaterial.new()
		material.shader = CornerShader
		material.set_shader_parameter("mirrored", mirrored)
		corner.material = material
		corner.hide()
		board.add_child(corner)
		board.move_child(corner, board.get_node("BattleView").get_index() + 1 if board.has_node("BattleView") else 0)
		_corners.append(corner)
	for label in [player, enemy, turn]:
		var tint := palette.friendly if label == player else (palette.hostile if label == enemy else palette.edge)
		_backdrops[label] = _backdrop(label, -1.0 if label == player else (1.0 if label == enemy else 0.0))
		_style_ink(label)
		label.add_theme_color_override("font_color", tint.lightened(0.22))
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		if label == turn:
			_style_ink(round_label)
			round_label.add_theme_color_override("font_color", palette.muted)
			continue
		var subtitle: Label = label.get_node("Subtitle")
		_style_ink(subtitle)
		subtitle.clip_text = true
		subtitle.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		subtitle.add_theme_color_override("font_color", palette.text)
		subtitle.add_theme_font_size_override("font_size", 14)
		subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if label == player else HORIZONTAL_ALIGNMENT_RIGHT
		var rail := Line2D.new()
		rail.width = 1.0
		rail.antialiased = true
		rail.hide()
		label.add_child(rail)
		_identity_rails[label] = rail
		var fin := Polygon2D.new()
		fin.hide()
		label.add_child(fin)
		_identity_fins[label] = fin
	_turn_frame = SkinTheme.frame("status", palette.friendly)
	_turn_frame.details = 1
	_turn_frame.cut = 17.0
	_turn_frame.border_width_top = 1.6
	_turn_frame.shadow_size = 4
	_turn_frame.set_content_margin_all(0)
	_turn_plate = SkinTheme.plate(turn, _turn_frame)
	_turn_plate.hide()
	enemy_trap = preload("res://scripts/ui/battle_deck_visual.gd").new()
	enemy_trap.name = "UnknownTrap"
	enemy_trap.stack = false
	enemy_trap.trap = true
	enemy_trap.assembly = 1.0
	enemy_trap.scale = Vector2.ONE * 0.57
	enemy_trap.hide()
	enemy.add_child(enemy_trap)
	player_info = Button.new()
	player_info.name = "PlayerIdentityButton"
	player_info.accessibility_name = "Open player ship and battle systems"
	player_info.tooltip_text = "Player ship and battle systems"
	player_info.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var transparent := StyleBoxEmpty.new()
	for state in ["normal", "disabled", "hover", "pressed", "hover_pressed"]:
		player_info.add_theme_stylebox_override(state, transparent)
	player_info.add_theme_stylebox_override("focus", SkinTheme.frame("focus", palette.friendly))
	player.add_child(player_info)
	player_info.pressed.connect(open_player)


func update(data: Dictionary) -> void:
	player.text = data.player_name
	player.get_node("Subtitle").text = data.player_subtitle
	enemy_trap.visible = data.get("enemy", {}).get("unknown_trap", false)
	enemy.text = data.enemy_name
	enemy.get_node("Subtitle").text = data.enemy_subtitle
	enemy.tooltip_text = "%s\n%s" % [enemy.text, data.enemy_subtitle]
	player_info.tooltip_text = "%s\n%s\nOpen player ship and battle systems" % [player.text, data.player_subtitle]
	round_label.text = "ROUND %d" % data.turn_number
	var outcome: String = data.winner
	var owner: String = data.current_actor
	var state := owner
	if data.get("emp_pending", false):
		state = "emp"
		turn.text = "EMP PULSE"
	elif not outcome.is_empty():
		state = outcome + "_result"
		turn.text = {"player":"YOU WIN", "enemy":"ENEMY WINS", "draw":"DRAW"}.get(outcome, "")
	else:
		turn.text = ("PLAY AGAIN" if _extra_action != null else "YOUR TURN") if owner == "player" else "ENEMY TURN"
	if state == _owner: return
	clear_extra_action()
	var palette := SkinTheme.DEFAULT
	var tint: Color = {"player":palette.friendly,"enemy":palette.hostile,"emp":palette.shield,
		"player_result":palette.reward,"enemy_result":palette.hostile,"draw_result":palette.muted}.get(state, palette.edge)
	turn.add_theme_color_override("font_color", tint.lightened(0.24))
	_turn_ink = tint
	_turn_frame.border_color = Color(tint, _turn_frame.border_color.a)
	_turn_frame.shadow_color = Color(tint, _turn_frame.shadow_color.a)
	_turn_plate.queue_redraw()
	if not _owner.is_empty(): Motion.reveal(turn, palette.selection_seconds)
	_owner = state


func show_extra_action() -> void:
	if _owner != "player": return
	clear_extra_action()
	turn.text = "PLAY AGAIN"
	var skin := SkinTheme.DEFAULT
	SignalAccent.sweep(turn, skin.friendly, 0.36)
	if skin.extra_action_sound != &"": Sound.play(skin.extra_action_sound, turn)
	_extra_action = turn.create_tween()
	_extra_action.tween_interval(0.72)
	_extra_action.tween_callback(clear_extra_action)


func clear_extra_action() -> void:
	if _extra_action == null: return
	_extra_action.kill()
	_extra_action = null
	if turn.text == "PLAY AGAIN": turn.text = "YOUR TURN"
	SignalAccent.clear(turn)


func fit(width: float, left: float, right: float, top: float, aerospace := false, accent := 0.76,
		polish := false, contrast := 0.86, resource_width := 380.0) -> void:
	enemy_trap.scale = Vector2.ONE * 0.57
	for label: Label in [player, enemy, turn]:
		if polish: label.add_theme_font_override("font", Typography.face(Typography.Command if label == turn else Typography.Identity))
		elif aerospace: label.add_theme_font_override("font", Display)
		else: label.remove_theme_font_override("font")
		label.uppercase = aerospace
	for label in [player, enemy]:
		_identity_rails[label].visible = aerospace
		_identity_fins[label].visible = aerospace
		label.get_node("Subtitle").visible = not polish
		_backdrops[label].visible = not polish
	for index in _corners.size():
		var corner := _corners[index]
		var span := minf(width * 0.48, resource_width + 146.0)
		corner.position = Vector2(width - span if index == 1 else 0.0, 0.0)
		corner.size = Vector2(span, top + 162.0)
		corner.material.set_shader_parameter("shade", Color("#030912", contrast))
		corner.visible = polish
	_turn_plate.visible = aerospace
	if aerospace:
		_fit_aerospace(width, left, right, top, accent, polish)
		return
	var skin := SkinTheme.DEFAULT
	player.add_theme_color_override("font_color", skin.friendly.lightened(0.22))
	enemy.add_theme_color_override("font_color", skin.hostile.lightened(0.22))
	for side in [player, enemy]:
		side.get_node("Subtitle").add_theme_font_size_override("font_size", 14)
	var turn_width := clampf(width * 0.17, 115, 166)
	var center := width * 0.5
	var side_width := maxf(104, minf(325, minf(center - left, right - center) - turn_width * 0.5 - skin.section_gap))
	var pad: float = skin.compact_padding
	var height := 55.0
	for label in [player, enemy]:
		label.position = Vector2(left if label == player else right - side_width, top)
		label.size = Vector2(side_width, 29)
		label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		label.add_theme_font_size_override("font_size", 18 if side_width < 200 else 21)
		var backdrop: ColorRect = _backdrops[label]
		backdrop.offset_left = -2 * pad
		backdrop.offset_right = 2 * pad
		backdrop.offset_top = -top
		backdrop.offset_bottom = height - 29 + 2 * pad
		var subtitle: Label = label.get_node("Subtitle")
		subtitle.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		subtitle.position = Vector2(0, 33)
		subtitle.size = Vector2(side_width, 16)
	enemy_trap.position = Vector2(-38, 48)
	player_info.position = Vector2(-pad, 0)
	player_info.size = Vector2(side_width + 2 * pad, height)
	turn.position = Vector2(center - turn_width * 0.5, top + 24)
	turn.size = Vector2(turn_width, 24)
	turn.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	turn.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	turn.add_theme_font_size_override("font_size", 17)
	var turn_backdrop: ColorRect = _backdrops[turn]
	turn_backdrop.offset_left = -turn_width * 0.46
	turn_backdrop.offset_right = turn_width * 0.46
	turn_backdrop.offset_top = -24 - top
	turn_backdrop.offset_bottom = 3 * pad
	round_label.position = Vector2(0, -17)
	round_label.size = Vector2(turn_width, 15)


func _fit_aerospace(width: float, left: float, right: float, top: float, accent: float, polish: bool) -> void:
	var palette := SkinTheme.DEFAULT
	var center := width * 0.5
	var turn_width := clampf(width * 0.20, 156.0, 256.0)
	var side_width := maxf(110.0, minf(428.0, (right - left - turn_width - 44.0) * 0.5))
	for label: Label in [player, enemy]:
		var friendly := label == player
		var tint := palette.friendly if friendly else palette.hostile
		label.position = Vector2(left if friendly else right - side_width, top)
		label.size = Vector2(side_width, 36)
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", (33 if polish else 31) if side_width >= 285.0 else 25)
		label.add_theme_color_override("font_color", Color("#f0f8ff"))
		var subtitle: Label = label.get_node("Subtitle")
		subtitle.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		subtitle.position = Vector2(0, 39)
		subtitle.size = Vector2(side_width, 22)
		subtitle.add_theme_font_size_override("font_size", 16)
		var plate: ColorRect = _backdrops[label]
		plate.offset_left = -40.0
		plate.offset_right = 40.0
		plate.offset_top = -top
		plate.offset_bottom = 83.0
		var rail: Line2D = _identity_rails[label]
		rail.default_color = Color(tint, accent)
		var rail_y := 42.0 if polish else 65.0
		rail.points = PackedVector2Array([Vector2(0.0, rail_y), Vector2(side_width, rail_y)])
		var fin: Polygon2D = _identity_fins[label]
		fin.position = Vector2(-24.0 if friendly else side_width + 7.0, 7.0)
		fin.polygon = PackedVector2Array([Vector2(10, 0), Vector2(17, 0), Vector2(4, 33), Vector2(-3, 33)])
		fin.color = Color(tint, accent)
	player_info.position = Vector2(-8, 0)
	player_info.size = Vector2(side_width + 16, 48 if polish else 62)
	enemy_trap.position = Vector2(-37, 39)
	turn.position = Vector2(center - turn_width * 0.5, top + 23.0)
	turn.size = Vector2(turn_width, 43)
	turn.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	turn.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	turn.add_theme_font_size_override("font_size", 24 if turn_width >= 190.0 else 20)
	round_label.position = Vector2(0, -22)
	round_label.size = Vector2(turn_width, 20)
	var turn_backdrop: ColorRect = _backdrops[turn]
	turn_backdrop.offset_left = -30.0
	turn_backdrop.offset_right = 30.0
	turn_backdrop.offset_top = -top - 23.0
	turn_backdrop.offset_bottom = 8.0
	_turn_frame.bg_color = Color(palette.surface_depth.lerp(_turn_ink, 0.10), 0.78)
	_turn_frame.border_color = Color(_turn_ink, accent)
	_turn_frame.shadow_color = Color(_turn_ink, accent * 0.19)
	_turn_plate.queue_redraw()


func _backdrop(host: Label, direction: float) -> ColorRect:
	var skin := SkinTheme.DEFAULT
	var gradient := ShaderMaterial.new()
	gradient.shader = GradientShader
	gradient.set_shader_parameter("shade", Color(skin.surface_depth, skin.header_opacity))
	gradient.set_shader_parameter("direction", direction)
	gradient.set_shader_parameter("horizontal_fade", skin.header_horizontal_fade)
	gradient.set_shader_parameter("vertical_fade", skin.header_vertical_fade)
	var panel := ColorRect.new()
	panel.material = gradient
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.show_behind_parent = true
	host.add_child(panel, false, Node.INTERNAL_MODE_FRONT)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return panel


func _style_ink(label: Label) -> void:
	label.add_theme_color_override("font_outline_color", SkinTheme.DEFAULT.surface_depth)
	label.add_theme_constant_override("outline_size", 2)


## Keep the unknown card at the outer edge, independent of the ship identity width.
func fit_console_trap(resource_row: Rect2, edge_clearance := 0.0) -> void:
	enemy_trap.scale = Vector2.ONE * 1.14
	var extent: Vector2 = enemy_trap.size * enemy_trap.scale
	enemy_trap.position = Vector2(resource_row.end.x - extent.x - edge_clearance, resource_row.end.y + 8.0) - enemy.position
