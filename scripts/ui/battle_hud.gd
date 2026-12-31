extends RefCounted

const SignalAccent = preload("res://scripts/ui/battle_signal.gd")
const ShieldStack = preload("res://scripts/ui/holographic/shield_stack.gd")

const EffectRows = preload("res://scripts/ui/battle_effect_rows.gd")
const TrapPresentation = preload("res://scripts/ui/trap_presentation.gd")
const DeckBack = preload("res://scripts/ui/battle_deck_visual.gd")
const Holo = preload("res://scripts/ui/holographic/skin.gd")
const Layout = preload("res://scripts/ui/battle_layout.gd")
const Glyph = preload("res://scripts/ui/holographic/system_glyph.gd")
const CalloutLine = preload("res://scripts/ui/holographic/callout_line.gd")
const Display = preload("res://assets/fonts/ui/aerospace_display.tres")
const Typography = preload("res://scripts/ui/holographic/typography.gd")
const CommandConsole = preload("res://scripts/ui/command_console.gd")
const CardProjection = preload("res://scripts/ui/holographic/card_projection.gd")
const EmpTelemetry = preload("res://scripts/ui/emp_telemetry.gd")
const SHIELD_READOUT := Color("#55bdff")
const MajorBoons = preload("res://scripts/expedition/major_boons.gd")

const Sound = preload("res://scripts/audio/sfx.gd")
# RESPONSIBILITY: Render combat HUD/results and fit generic 2D controls.
# DOES NOT: Advance turns, record rewards, choose encounters or modify combat state.
# EXTEND: Add display facts to Board._display_snapshot(), then update the relevant refresh method.
const ResultPresentation = preload("res://scripts/ui/encounter_presentation.gd")
const Effects = preload("res://scripts/visual/visual_effects.gd")
const SidePanel = preload("res://scripts/ui/battle_side_panel.gd")
const ModifierPanel = preload("res://scripts/ui/battle_modifier_panel.gd")
const EnemyCardFlavor = preload("res://scripts/ui/enemy_card_flavor.gd")
var visual_settings: Resource = preload("res://resources/visual/alpha_visual_settings.tres")
var result_visible: bool = false
var _emp_charge: int = -1
var _emp_ready: bool = false
var _emp_fired: bool = false
var nodes: Dictionary = {}
var cards: Array[Control] = []
var card_slots: Array[NodePath] = []
var tactical: Control
var card_effects: Dictionary = {}
var other_effects: Dictionary = {}
var skill_effects: VBoxContainer
var _empty_effects: Dictionary = {}
var player_panel: Control
var enemy_panel: Control
const Header = preload("res://scripts/ui/battle_header.gd")
const RESERVES := ["materials", "energy", "crew"]
const PRODUCTION := ["synthesizer", "reactor", "quarters"]
const PRODUCTION_TAGS := ["SYN", "REACT", "QTR"]
var header: Header
var console: CommandConsole
var enemy_emp: Control
var _shield_stacks: Dictionary = {}
var _hull_frames: Dictionary = {}
var _card_identities: Dictionary = {}
var _failure_systems: Dictionary = {"player": [], "enemy": []}
var design: Resource
var integrated_resources := false
var defense_origins: Dictionary = {}
var _resource_plates: Array[Panel] = []
var _resource_backings: Dictionary = {}
var _defense_leaders: Dictionary = {}
var callout_lines: Dictionary = {}
var emp_leader: CalloutLine
var _defense_plates: Dictionary = {}
var _callout_plates: Dictionary = {}
var _shield_icons: Dictionary = {}
var _aerospace_telemetry := false
var _callout_style := false
var _callout_format := -1
var boon_button: Button
var _boon_glyph: Glyph
var _subtitle_rows: Dictionary = {}
var _boon_row: Label


func _init(board_view: Control) -> void:
	design = board_view.get("interface_design")
	# Bind existing scene controls once. Do not retain the gameplay controller.
	for path in [
		"EnemyHullBar",
		"EnemyShip/ShieldPlaceholder",
		"EnemyTurnBanner",
		"FTLPanel",
		"FTLPanel/WarpButton",
		"HandRule",
		"LastActionLabel",
		"MatchResult",
		"MatchResult/Panel",
		"MatchResult/Panel/BattlesWon",
		"MatchResult/Panel/Configure",
		"MatchResult/Panel/Continue",
		"MatchResult/Panel/Details",
		"MatchResult/Panel/NextEncounter",
		"MatchResult/Panel/PlayAgain",
		"MatchResult/Panel/Rewards",
		"MatchResult/Panel/Title",
		"ModeLabel",
		"ModeLabel/Subtitle",
		"ModeRule",
		"PlayerHullBar",
		"PlayerShip/ShieldPlaceholder",
		"TurnLabel",
		"SystemsFailureDisplay"
	]:
		nodes[path] = board_view.get_node(path)
	for field in [
		"allocation_button",
		"allocation_popup",
		"battle_effects",
		"player_hull_label",
		"player_shields_label",
		"player_materials_label",
		"player_energy_label",
		"player_crew_label",
		"player_synthesizer_label",
		"player_reactor_label",
		"player_quarters_label",
		"enemy_hull_label",
		"enemy_shields_label",
		"enemy_materials_label",
		"enemy_energy_label",
		"enemy_crew_label",
		"enemy_synthesizer_label",
		"enemy_reactor_label",
		"enemy_quarters_label"
	]:
		nodes[field] = board_view.get(field)
	for prefix in ["Player", "Enemy"]:
		for i in range(1, 4):
			var path := "%sResource%d" % [prefix, i]
			nodes[path] = board_view.get_node(path)
	_style_telemetry(board_view)
	console = CommandConsole.new()
	console.name = "CommandConsole"
	console.hide()
	board_view.add_child(console)
	var front := mini(nodes.player_hull_label.get_index(), nodes.enemy_hull_label.get_index())
	front = mini(front, mini(nodes.player_shields_label.get_index(), nodes.enemy_shields_label.get_index()))
	board_view.move_child(console, front)
	enemy_emp = EmpTelemetry.passive_meter()
	enemy_emp.hide()
	board_view.add_child(enemy_emp)
	for side in ["player", "enemy"]:
		var line := Line2D.new()
		line.width = 1.0
		line.antialiased = true
		line.hide()
		board_view.add_child(line)
		board_view.move_child(line, nodes[side + "_hull_label"].get_index())
		_defense_leaders[side] = line
		var callout := CalloutLine.new()
		callout.hide()
		board_view.add_child(callout)
		board_view.move_child(callout, line.get_index())
		callout_lines[side] = callout
	emp_leader = CalloutLine.new()
	emp_leader.hide()
	board_view.add_child(emp_leader)
	board_view.move_child(emp_leader, nodes["FTLPanel"].get_index())
	card_slots.assign(board_view.card_slots)
	for path in card_slots:
		cards.append(board_view.get_node(path))
	tactical = preload("res://scripts/ui/tactical_preview.gd").new()
	tactical.name = "TacticalPreview"
	board_view.add_child(tactical)
	for side in ["player", "enemy"]:
		for attribute in preload("res://scripts/cards/card_targets.gd").ATTRIBUTES:
			tactical.indicators[side + "_" + attribute] = nodes[side + "_" + attribute + "_label"]
	tactical.extra_targets = {
		"player_hull": [nodes["PlayerHullBar"]], "enemy_hull": [nodes["EnemyHullBar"]],
		"player_shields": [nodes["PlayerShip/ShieldPlaceholder"]],
		"enemy_shields": [nodes["EnemyShip/ShieldPlaceholder"]]
	}
	tactical.bind(cards, [board_view.settings_button.popup, board_view.settings_button.menu.shade, board_view.settings_button.information.shade, nodes["allocation_popup"].shade])
	var reference: Node = board_view.settings_button.information
	for side in ["player", "enemy"]:
		for attribute in preload("res://scripts/cards/card_targets.gd").ATTRIBUTES:
			if attribute in ["hull", "shields"]:
				bind_reference(nodes[side + "_" + attribute + "_label"], reference, "defenses")
	bind_reference(nodes["FTLPanel"], reference, "emp")
	for column in nodes["SystemsFailureDisplay"].columns.values():
		for label in column.get_children(): bind_reference(label, reference, "failure")

	player_panel = SidePanel.new(true)
	enemy_panel = SidePanel.new(false)
	for panel in [player_panel, enemy_panel]:
		board_view.add_child(panel)
	player_panel.handle.pressed.connect(_toggle_panel.bind(player_panel, enemy_panel))
	enemy_panel.handle.pressed.connect(_toggle_panel.bind(enemy_panel, player_panel))
	header = Header.new(board_view, _toggle_panel.bind(player_panel, enemy_panel))
	for side in ["player", "enemy"]:
		var panel: Control = player_panel if side == "player" else enemy_panel
		var subtitle := SidePanel._label("", 16, Holo.DEFAULT.text)
		subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		subtitle.add_theme_font_override("font", Typography.face(Typography.Body))
		panel.content.add_child(subtitle)
		_subtitle_rows[side] = subtitle
		card_effects[side] = panel.add_effect_section("ACTIVE CARD EFFECTS")
		if side == "player":
			skill_effects = panel.add_effect_section("SKILL EFFECTS")
		other_effects[side] = panel.add_effect_section("OTHER COMBAT EFFECTS")
		var empty := SidePanel._label("No active effects", 14, Holo.DEFAULT.muted)
		_empty_effects[side] = empty
		panel.content.add_child(empty)
	_boon_row = SidePanel._label("", 15, Holo.DEFAULT.text)
	_boon_row.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	player_panel.content.add_child(_boon_row)
	player_panel.content.move_child(_boon_row, 1)
	boon_button = Button.new()
	boon_button.name = "BoonsControl"
	boon_button.accessibility_name = "Major Boons"
	boon_button.custom_minimum_size = Vector2(62, 48)
	ResultPresentation.action(boon_button)
	boon_button.add_theme_font_override("font", Typography.face(Typography.Heading))
	boon_button.add_theme_font_size_override("font_size", 12)
	boon_button.add_theme_constant_override("outline_size", 0)
	boon_button.hide()
	board_view.add_child(boon_button)
	_boon_glyph = Glyph.new()
	_boon_glyph.kind = "boons"
	_boon_glyph.position = Vector2(18, 5)
	_boon_glyph.size = Vector2(26, 22)
	boon_button.add_child(_boon_glyph)
	var caption := SidePanel._label("BOONS", 12, Holo.DEFAULT.text)
	caption.add_theme_font_override("font", Typography.face(Typography.Heading))
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caption.position = Vector2(0, 26)
	caption.size = Vector2(62, 18)
	boon_button.add_child(caption)
	boon_button.pressed.connect(_toggle_panel.bind(player_panel, enemy_panel))



func _style_telemetry(board_view: Control) -> void:
	var skin := Holo.DEFAULT
	for side in ["player", "enemy"]:
		var prefix: String = side.capitalize()
		nodes[prefix + "HullBar"].animate_changes = true
		for kind in ["hull", "shields"]:
			var label: Label = nodes[side + "_" + kind + "_label"]
			var tint := Holo.family(kind)
			var style := Holo.frame("status", tint)
			_defense_plates[side + kind] = Holo.plate(label, style)
			if kind == "hull": _hull_frames[side] = style
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
			var ink_margins := StyleBoxEmpty.new()
			ink_margins.content_margin_top = skin.related_gap
			label.add_theme_stylebox_override("normal", ink_margins)
			if kind == "shields":
				var stack := ShieldStack.new(label)
				label.add_child(stack, false, Node.INTERNAL_MODE_FRONT)
				stack.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
				stack.offset_bottom = 1 - skin.compact_padding
				stack.offset_top = stack.offset_bottom - 12
				stack.offset_left = skin.compact_padding
				stack.offset_right = -skin.compact_padding
				_shield_stacks[side] = stack
				var glyph := Glyph.new()
				glyph.kind = "defense"
				glyph.ink = skin.shield
				glyph.position = Vector2(4, 6)
				glyph.size = Vector2.ONE * 22.0
				glyph.hide()
				label.add_child(glyph)
				_shield_icons[side] = glyph
		var support := Holo.frame("compact", skin.edge)
		support.details = 0
		support.cut = 8.0
		support.bg_color = Color(skin.surface_depth, 0.50)
		support.border_color = Color(skin.edge, 0.0)
		var callout_backing := Holo.plate(nodes[side + "_hull_label"], support, Vector2(5, 0))
		callout_backing.offset_bottom = 47.0
		callout_backing.hide()
		_callout_plates[side] = callout_backing
		for i in range(RESERVES.size()):
			var key: String = RESERVES[i]
			var widget: Control = board_view.get_node("%sResource%d" % [prefix, i + 1])
			var tint := Holo.family(key)
			for item in ["Shape", "Outline", "BadgeOutline"]:
				widget.get_node(item).hide()
			var badge: ColorRect = widget.get_node("ProductionBadge")
			badge.color = Color.TRANSPARENT
			var background := Holo.family_surface(key)
			var panel := Holo.frame("status." + key, tint)
			panel.bg_color = background
			panel.depth_color = background.darkened(0.27)
			_resource_plates.append(Holo.plate(widget, panel))
			var production := Holo.frame("status." + PRODUCTION[i], tint)
			production.bg_color = background.lightened(0.10)
			production.depth_color = background
			production.border_color = Color(tint, 0.62)
			production.details = 0
			production.cut = 3
			production.set_content_margin_all(0)
			Holo.plate(badge, production)
			var production_label: Label = widget.get_node(PRODUCTION[i])
			production_label.add_theme_font_size_override("font_size", 14)
			production_label.add_theme_color_override("font_color", tint.lightened(0.30))
			widget.get_node(key).add_theme_font_size_override("font_size", 22)
			widget.get_node(key).add_theme_color_override("font_color", skin.text)
			var family := Label.new()
			family.name = "FamilyLabel"
			family.text = key.to_upper()
			family.mouse_filter = Control.MOUSE_FILTER_IGNORE
			family.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			family.add_theme_font_size_override("font_size", 11)
			family.add_theme_color_override("font_color", tint)
			widget.add_child(family)
			var icon := Glyph.new()
			icon.name = "ResourceGlyph"
			icon.kind = key
			icon.ink = tint
			icon.hide()
			widget.add_child(icon)
			if i == 0:
				var backing := Holo.frame("compact", skin.friendly if side == "player" else skin.hostile)
				backing.details = 0
				backing.cut = 6.0
				backing.bg_color = Color(skin.surface_depth, 0.90)
				backing.border_color.a = 0.20
				var plate := Holo.plate(widget, backing)
				_resource_backings[prefix] = plate
				plate.hide()
	nodes["ModeRule"].hide()
	nodes["HandRule"].default_color = Color(skin.edge, 0.58)


func fit_telemetry(enabled: bool, styled := false) -> void:
	integrated_resources = enabled
	_aerospace_telemetry = styled
	var i := 0
	for prefix in ["Player", "Enemy"]:
		for index in RESERVES.size():
			var tile: Control = nodes["%sResource%d" % [prefix, index + 1]]
			_resource_plates[i].visible = not enabled
			tile.get_node("ProductionBadge").visible = not enabled
			tile.get_node("ResourceGlyph").visible = enabled
			var reserve: Label = tile.get_node(RESERVES[index])
			var production: Label = tile.get_node(PRODUCTION[index])
			reserve.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if enabled else HORIZONTAL_ALIGNMENT_CENTER
			reserve.add_theme_color_override("font_color", Holo.family(RESERVES[index]) if enabled else Holo.DEFAULT.text)
			reserve.add_theme_font_size_override("font_size", 30 if styled else (23 if enabled else 22))
			production.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if enabled else HORIZONTAL_ALIGNMENT_CENTER
			var polish: bool = styled and design.tactical_polish
			if styled:
				reserve.add_theme_font_override("font", Typography.face(Typography.Reserve) if polish else Display)
				reserve.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
				production.add_theme_font_override("font", Typography.face(Typography.Reserve) if polish else Display)
				production.add_theme_font_size_override("font_size", 17)
				tile.get_node("FamilyLabel").horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			else:
				reserve.remove_theme_font_override("font")
				production.remove_theme_font_override("font")
				tile.get_node("FamilyLabel").horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			var family: Label = tile.get_node("FamilyLabel")
			family.visible = not design.command_console if design != null else true
			for readout: Label in [reserve, production, family]:
				if polish:
					readout.add_theme_color_override("font_outline_color", Color("#030912"))
					readout.add_theme_constant_override("outline_size", 3)
				else:
					readout.remove_theme_constant_override("outline_size")
			if polish:
				family.add_theme_font_override("font", Typography.face(Typography.Heading))
				family.add_theme_color_override("font_color", Holo.family(RESERVES[index]).lightened(0.38))
			else:
				family.remove_theme_font_override("font")
				family.add_theme_color_override("font_color", Holo.family(RESERVES[index]))
			if production.has_meta("income"):
				_format_production(production, index, production.get_meta("income"))
			i += 1


func fit_callout_style(styled: bool, strip := false, mounted := false) -> void:
	var polish: bool = styled and design.tactical_polish
	var format := 4 if mounted else (0 if not styled else (1 if not polish else (3 if strip else 2)))
	if _callout_format == format: return
	_callout_format = format
	_callout_style = styled
	for side in ["player", "enemy"]:
		for kind in ["hull", "shields"]:
			var label: Label = nodes[side + "_" + kind + "_label"]
			label.uppercase = styled
			label.horizontal_alignment = (HORIZONTAL_ALIGNMENT_RIGHT if mounted and ((side == "enemy") == (kind == "hull"))
				else (HORIZONTAL_ALIGNMENT_LEFT if styled else HORIZONTAL_ALIGNMENT_CENTER))
			label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER if styled else VERTICAL_ALIGNMENT_TOP
			var margins := label.get_theme_stylebox("normal") as StyleBoxEmpty
			margins.content_margin_left = ((23.0 if polish else 31.0) if kind == "shields" else 4.0) if styled else 0.0
			margins.content_margin_top = 0.0 if styled else Holo.DEFAULT.related_gap
			if styled:
				label.add_theme_font_override("font", Typography.face(Typography.Price) if polish else Display)
				label.add_theme_font_size_override("font_size", 19 if strip else (22 if polish else 21))
				label.add_theme_color_override("font_outline_color", Holo.DEFAULT.surface_depth)
				label.add_theme_constant_override("outline_size", 2 if polish else 3)
				if polish:
					label.add_theme_color_override("font_color", Color.WHITE if kind == "hull" else (Holo.DEFAULT.muted if _shield_stacks[side].disabled else SHIELD_READOUT))
					label.add_theme_color_override("font_shadow_color", Color(0.01, 0.025, 0.05, 0.90))
					label.add_theme_constant_override("shadow_offset_x", 1)
					label.add_theme_constant_override("shadow_offset_y", 2)
					label.add_theme_constant_override("shadow_outline_size", 2)
			else:
				label.remove_theme_font_override("font")
				label.remove_theme_constant_override("outline_size")
			if not polish:
				label.remove_theme_color_override("font_shadow_color")
				for key in ["shadow_offset_x", "shadow_offset_y", "shadow_outline_size"]: label.remove_theme_constant_override(key)
				if kind == "shields": label.add_theme_color_override("font_color", Holo.DEFAULT.muted if _shield_stacks[side].disabled else Holo.DEFAULT.shield)
			_defense_plates[side + kind].visible = not styled
			if mounted:
				margins.content_margin_left = 22.0 if kind == "shields" and side == "player" else 0.0
				margins.content_margin_right = 22.0 if kind == "shields" and side == "enemy" else 0.0
				label.add_theme_font_override("font", Typography.face(Typography.Command))
				label.add_theme_font_size_override("font_size", 16 if kind == "hull" else 20)
			else:
				margins.content_margin_right = 0.0
		_shield_icons[side].ink = SHIELD_READOUT if polish else Holo.DEFAULT.shield
		_shield_icons[side].visible = styled
		_shield_icons[side].position = Vector2(3, 4) if polish else Vector2(4, 6)
		_shield_icons[side].size = Vector2.ONE * (17.0 if polish else 22.0)
		_shield_stacks[side].visible = not styled
		_shield_stacks[side].set_short_readout(strip or mounted)
		_callout_plates[side].visible = styled and not mounted
		nodes[side.capitalize() + "HullBar"].mirrored = mounted and side == "enemy"
		_callout_plates[side].offset_bottom = 12.0 if strip else (32.0 if polish else 47.0)
		_callout_plates[side].offset_right = 64.0 if strip else 5.0
		var support: Holo.Frame = _callout_plates[side].get_theme_stylebox("panel")
		support.bg_color = Color(Holo.DEFAULT.surface_depth, 0.61 if strip else (0.28 if polish else 0.50))
		callout_lines[side].hide()
	if not styled or mounted: emp_leader.hide()


func fit_console_defense(hand: Rect2, angle := 0.0) -> void:
	fit_callout_style(true, true, true)
	var tray := Rect2(hand.position - Vector2(Layout.TRAY_PADDING, 6.0),
		hand.size + Vector2(Layout.TRAY_PADDING * 2.0, 13.0))
	var mount := CardProjection.mount_source_rect(tray, hand, angle)
	var upper_left := CardProjection.project_hand_point(mount.position, hand, angle)
	var upper_right := CardProjection.project_hand_point(Vector2(mount.end.x, mount.position.y), hand, angle)
	var separation := 16.0
	var available := (upper_right.x - upper_left.x - separation) * 0.5
	var top := tray.position.y - Layout.DEFENSE_HEIGHT - 2.0
	var lanes: Array[Rect2] = []
	for side in ["player", "enemy"]:
		var friendly: bool = side == "player"
		var lane := Rect2(upper_left.x if friendly else upper_right.x - available, top, available, Layout.DEFENSE_HEIGHT)
		lanes.append(lane)
		var hull: Label = nodes[side + "_hull_label"]
		var shield: Label = nodes[side + "_shields_label"]
		var bar: Control = nodes[side.capitalize() + "HullBar"]
		var shield_width := clampf(available * 0.20, 48.0, 58.0)
		var hull_inset := 8.0
		var shield_inset := 20.0
		var hull_width := minf(clampf(available * 0.35, 76.0, 122.0),
			maxf(1.0, available - shield_width - hull_inset - shield_inset - 16.0))
		hull.add_theme_font_size_override("font_size", 14 if hull_width < 83.0 else 16)
		shield.add_theme_font_size_override("font_size", 18 if shield_width < 58.0 else 20)
		hull.position = Vector2(lane.position.x + hull_inset if friendly else lane.end.x - hull_inset - hull_width, top)
		hull.size = Vector2(hull_width, lane.size.y)
		shield.position = Vector2(lane.end.x - shield_inset - shield_width if friendly else lane.position.x + shield_inset, top)
		shield.size = Vector2(shield_width, lane.size.y)
		var icon: Control = _shield_icons[side]
		icon.position = Vector2(1.0 if friendly else shield_width - 20.0, 7.0)
		var start := (hull.get_rect() if friendly else shield.get_rect()).end.x + 5.0
		var finish := (shield.get_rect() if friendly else hull.get_rect()).position.x - 5.0
		bar.position = Vector2(start, lane.get_center().y - 4.0)
		bar.size = Vector2(maxf(2.0, finish - start), 8.0)
	console.fit(tray, lanes, hand, angle)
	console.show()
	record_status_origins()


func record_status_origins() -> void:
	for side in ["player", "enemy"]:
		var hull: Control = nodes[side + "_hull_label"]
		var shield: Control = nodes[side + "_shields_label"]
		defense_origins[side] = hull.get_rect().merge(shield.get_rect())
		_defense_leaders[side].hide()
		callout_lines[side].hide()


func fit_resource_backing(prefix: String) -> void:
	var backing: Panel = _resource_backings[prefix]
	backing.visible = integrated_resources and not _aerospace_telemetry
	if not backing.visible: return
	var first: Control = nodes[prefix + "Resource1"]
	var last: Control = nodes[prefix + "Resource3"]
	var area := first.get_rect().merge(last.get_rect()).grow(3.0)
	backing.set_anchors_preset(Control.PRESET_TOP_LEFT, false)
	backing.position = area.position - first.position
	backing.size = area.size
	backing.modulate.a = design.backing_opacity


func _format_production(label: Label, index: int, amount: int) -> void:
	label.text = Layout.production_caption(amount, PRODUCTION_TAGS[index], integrated_resources)


func place_defense(side: String, origin: Vector2, anchor: Vector2 = Vector2.INF) -> void:
	var hull: Control = nodes[side + "_hull_label"]
	var shield: Control = nodes[side + "_shields_label"]
	var change := origin - hull.get_rect().merge(shield.get_rect()).position
	if not change.is_zero_approx():
		hull.position += change
		shield.position += change
		nodes[side.capitalize() + "HullBar"].position += change
	var line: Line2D = _defense_leaders[side]
	var group := hull.get_rect().merge(shield.get_rect())
	if _callout_style:
		line.hide()
		var tone := Holo.DEFAULT.friendly if side == "player" else Holo.DEFAULT.hostile.lightened(0.43)
		callout_lines[side].trace(anchor, group, tone.lightened(0.45), design.callout_ink, true,
			design.tactical_polish, _motion_enabled())
		return
	var center := group.get_center()
	line.visible = anchor.is_finite() and hull.is_visible_in_tree() and anchor.distance_to(center) < 154.0
	if line.visible:
		line.default_color = Color(Holo.DEFAULT.edge if side == "player" else Holo.DEFAULT.hostile, 0.66 * design.accent)
		var points := PackedVector2Array([anchor, Vector2(lerpf(anchor.x, center.x, 0.64), center.y + 22.0),
			Vector2(center.x, center.y + 22.0)])
		if line.points != points: line.points = points


func _motion_enabled() -> bool:
	return preload("res://scripts/ui/menu_preferences.gd").ui_motion() > 0


func add_overdrive(button: MenuButton) -> void:
	player_panel.content.add_child(button)
	player_panel.content.move_child(button, 0)
	player_panel.closing.connect(button.get_popup().hide)


func _toggle_panel(panel: Control, other: Control) -> void:
	tactical.dismiss(true)
	other.set_open(false, true)
	panel.set_open(not panel.open)


func close_panels(immediate: bool = false) -> void:
	player_panel.set_open(false, immediate)
	enemy_panel.set_open(false, immediate)


func set_panels_locked(locked: bool, immediate: bool = false) -> void:
	if locked:
		close_panels(immediate)
	header.player_info.disabled = locked
	player_panel.handle.disabled = locked
	enemy_panel.handle.disabled = locked


func fit_side_panels(view: Control) -> void:
	var mounted: bool = design != null and design.command_console
	var trap_rect := Rect2(header.enemy.position + header.enemy_trap.position, header.enemy_trap.size * header.enemy_trap.scale)
	var edge_top: float = nodes["FTLPanel"].activation_bounds().end.y + 6.0
	if mounted: edge_top = view.get_node("PlayerResource1").position.y + 84.0
	for side in ["Player", "Enemy"]:
		var panel: Control = player_panel if side == "Player" else enemy_panel
		panel.expanded_compact = not view.major_overdrive.linked_resource.is_empty() if side == "Player" \
			else not view.ship_snapshot("enemy").get("skill_passives", {}).is_empty()
		var floor_y: float = cards[0].position.y
		if mounted: floor_y = console.position.y + 5.0
		elif not _callout_style: floor_y = minf(floor_y, nodes[side.to_lower() + "_hull_label"].position.y)
		panel.fit(
			view.get_node(side + "Resource1").get_rect(),
			view.get_node(side + "Resource3").get_rect(),
			floor_y,
			view.size.x,
			(view.get_node("PlayerResource1").get_rect().merge(view.get_node("PlayerResource3").get_rect())
				if integrated_resources else nodes["FTLPanel"].get_rect()) if side == "Player" else Rect2(),
			(nodes["FTLPanel"].get_rect() if mounted else nodes["FTLPanel"].activation_bounds()) if side == "Player" else Rect2(), _callout_style,
			mounted,
			trap_rect if mounted and side == "Enemy" else Rect2(), edge_top
		)

	if mounted:
		# Keep critical production warnings next to telemetry, outside edge controls.
		var warnings: Control = view.get_node("SystemsFailureDisplay")
		var gap: float = Holo.DEFAULT.related_gap
		var left_edge: float = player_panel.handle.get_rect().end.x + gap
		var right_edge: float = minf(enemy_panel.handle.position.x - gap, trap_rect.position.x - gap)
		var inward_left: float = player_panel.drawer.get_rect().end.x + gap
		var inward_right: float = enemy_panel.drawer.position.x - gap
		var needed: float = warnings.columns.player.get_combined_minimum_size().x + warnings.columns.enemy.get_combined_minimum_size().x + gap
		if inward_right - inward_left >= needed:
			left_edge = inward_left
			right_edge = inward_right
		warnings.fit(left_edge, right_edge, edge_top, true)

func refresh_panels(data: Dictionary) -> void:
	var immediate: bool = data.presentation_locked or not data.winner.is_empty()
	set_panels_locked(immediate or data.resolving_card or data.effects_busy, immediate)
	for side in ["player", "enemy"]:
		var panel: Control = player_panel if side == "player" else enemy_panel
		panel.heading.text = data[side + "_name"]
		_subtitle_rows[side].text = data[side + "_subtitle"]
		_subtitle_rows[side].visible = not _subtitle_rows[side].text.is_empty()
		var active := [] if not data.winner.is_empty() else EffectRows.cards(data, side)
		var other: Array = [] if not data.winner.is_empty() else data.combat_other[side]
		var skills: Array = EffectRows.skills(data.player) if side == "player" and data.winner.is_empty() else []
		if side == "player":
			panel.show_effects(skill_effects, skills)
		elif data.winner.is_empty():
			other = other + EffectRows.doctrines(data.enemy)
		panel.show_effects(card_effects[side], active)
		panel.show_effects(other_effects[side], other)
		_empty_effects[side].visible = active.is_empty() and other.is_empty() and skills.is_empty()
		panel.set_status_counts(EffectRows.status_counts(active + other + skills))


func fit_boons(bounds: Rect2, allocation: Button) -> void:
	if not is_instance_valid(boon_button): return
	boon_button.custom_minimum_size = Vector2(62, 48)
	var x := allocation.get_rect().end.x + 5.0
	var y := allocation.position.y
	if cards[0].position.x < x + 65.0:
		x = bounds.position.x + 22.0
		y -= 54.0
	boon_button.position = Vector2(x, y)
	boon_button.size = Vector2(62, 48)


func fit_boons_key(active: bool) -> void:
	CommandConsole.style_key(boon_button, Color("#edc680"), active)
	_boon_glyph.size = Vector2(27.0, 24.0) if active else Vector2(26.0, 22.0)
	_boon_glyph.position = Vector2((boon_button.size.x - _boon_glyph.size.x) * 0.5, 12.0 if active else 5.0)
	var caption: Label = boon_button.get_child(1)
	caption.position.y = 42.0 if active else 27.0
	caption.size.x = boon_button.size.x
	caption.add_theme_font_size_override("font_size", 11 if boon_button.size.x < 60.0 else 12)

func update_boons(owned: Dictionary, ready: bool, locked: bool) -> void:
	var labels: PackedStringArray = []
	for id in owned:
		if MajorBoons.DEFINITIONS.has(id):
			labels.append(MajorBoons.DEFINITIONS[id].name)
	_boon_row.text = ("Boons · " + " / ".join(labels)) if not labels.is_empty() else ""
	_boon_row.visible = not labels.is_empty()
	var acquired := not labels.is_empty()
	boon_button.visible = design != null and design.tactical_polish
	boon_button.disabled = not acquired or locked
	_boon_glyph.ink = Holo.DEFAULT.muted.darkened(0.30) if not acquired else (
		Holo.DEFAULT.reward.lightened(0.28 if ready else 0.0) if (design != null and design.command_console) or ready else Holo.DEFAULT.friendly)
	var caption: Label = boon_button.get_child(1)
	caption.text = "BOONS %d" % labels.size() if acquired else "BOONS"
	caption.modulate = Color.WHITE if acquired else Holo.DEFAULT.muted
	boon_button.tooltip_text = ("Open owned Boons and their status" if acquired else
		"Major Boons unlock during expedition progression")


static func modifier_status(modifier: Node, round_number: int) -> String:
	var status := ModifierPanel.compact_status(modifier, round_number)
	var separator := status.find(" · ")
	return status if separator == -1 else status.substr(separator + 3)


func refresh(data: Dictionary) -> void:
	refresh_panels(data)
	tactical.update_context(data)
	nodes["SystemsFailureDisplay"].refresh(data.systems_failure)
	_refresh_interference(data.systems_failure)
	refresh_results(data)
	refresh_emp(data)
	refresh_ships_and_cards(data)


func refresh_results(data: Dictionary) -> void:
	header.update(data)
	nodes["MatchResult/Panel/BattlesWon"].visible = data.winner in ["enemy", "draw"]
	nodes["MatchResult/Panel/BattlesWon"].text = "%d BATTLES WON" % data.battles_won
	nodes["MatchResult/Panel/Rewards"].visible = data.winner == "player"
	nodes["allocation_button"].visible = data.winner.is_empty() or data.get("destruction_presenting",false)
	nodes["allocation_button"].disabled = not data.winner.is_empty()
	if nodes["allocation_button"].disabled: nodes["allocation_popup"].dismiss()
	if not data.winner.is_empty():
		nodes["allocation_popup"].dismiss()
	nodes["MatchResult"].visible = (
		not data.winner.is_empty() and data.result_recorded and not data.resolving_card and (not data.effects_busy or nodes["MatchResult"].started)
	)
	var title := "DRAW" if data.winner == "draw" else "DEFEAT"
	if data.winner == "player":
		title = "VESSEL DISABLED" if data.escaped_by_ftl else "VICTORY"
		if data.system_secured:
			title = "SYSTEM SECURED"
		elif data.get("mothership_destroyed", false):
			title = "MOTHERSHIP DISABLED" if data.escaped_by_ftl or data.result_cause == "systems_failure" else "MOTHERSHIP DESTROYED"
	nodes["MatchResult/Panel/Title"].text = title
	var visible_now: bool = nodes["MatchResult"].visible
	var heading: Label = nodes["MatchResult/Panel/Title"]
	heading.add_theme_color_override(
		"font_color",
		(
			visual_settings.victory_accent_color
			if data.winner == "player"
			else visual_settings.defeat_accent_color
		)
	)
	if visible_now and not result_visible:
		if data.result_cause == "systems_failure":
			Sound.play(&"systems_failure_defeat", nodes["MatchResult"])
		elif data.winner == "player" and not data.escaped_by_ftl:
			Sound.play(&"result_reveal", nodes["MatchResult"])
		elif data.winner == "enemy":
			Sound.space(&"defeat", nodes["MatchResult"])
		nodes["MatchResult"].play.call_deferred()
	elif not visible_now and result_visible:
		Effects.reset(heading)
		Effects.reset(nodes["MatchResult/Panel"])
	result_visible = visible_now
	var method: String = (
		"EMP Pulse"
		if data.escaped_by_ftl
		else (
			"Enemy ship destroyed"
			if data.enemy.hull <= 0 and data.winner == "player" and data.result_cause != "systems_failure"
			else (
				"Systems Failure"
				if data.result_cause == "systems_failure"
				else ("Both ships destroyed" if data.winner == "draw" else "Defeat")
			)
		)
	)
	if data.get("mothership_destroyed", false):
		method = "Mothership neutralized" if data.defense_recovery else "Mothership neutralized · " + method
	elif data.defense_recovery:
		method = "Enemy disabled"
	nodes["MatchResult/Panel/Details"].text = (
		"%s · Turn %d\n❤️ %d → %d · Damage taken: %d"
		% [
			method,
			data.turn_number,
			data.starting_player_hull,
			data.result_hull if data.result_recorded else data.player.hull,
			data.player_hull_damage_taken
		]
	)
	nodes["MatchResult/Panel/Rewards"].text = data.rewards_text
	nodes["MatchResult/Panel/Rewards"].visible = data.winner == "player" and not nodes["MatchResult/Panel/Rewards"].text.is_empty()
	if data.winner in ["enemy", "draw"]:
		nodes["MatchResult/Panel/Details"].text = method
	nodes["MatchResult/Panel/PlayAgain"].hide()
	nodes["MatchResult/Panel/Configure"].text = "Main Menu"
	nodes["MatchResult/Panel/Configure"].visible = data.winner != "player"
	var can_continue: bool = data.winner == "player" and data.player.hull > 0
	nodes["MatchResult/Panel/Continue"].visible = can_continue
	nodes["MatchResult/Panel/NextEncounter"].visible = can_continue and not data.in_expedition
	if can_continue and not data.in_expedition:
		nodes["MatchResult/Panel/NextEncounter"].text = (
			"Encounter %d · %s" % [data.encounter_number + 1, data.next_modifier_name]
		)
	if data.in_expedition:
		nodes["MatchResult/Panel/Continue"].text = (
			"Upgrade Cards" if data.pending_choice == "upgrade" and data.upgrades_available > 0 else ("Choose Reward" if data.pending_choice == "battle_reward" else "Continue")
		)

	nodes["MatchResult"].set_summary(data)


func refresh_emp(data: Dictionary) -> void:
	var scope: Node = nodes["FTLPanel/WarpButton"]
	var ready_now: bool = data.emp.can_warp and data.winner.is_empty()
	if data.escaped_by_ftl and not _emp_fired:
		if not data.get("emp_cinematic", false): Sound.play(&"emp_fire", scope)
		_emp_fired = true
	elif ready_now and not _emp_ready:
		Sound.play(&"emp_ready", scope)
	elif _emp_charge >= 0 and data.emp.charge > _emp_charge and data.emp.disabled_turns == 0 and data.winner.is_empty():
		Sound.play(&"emp_charge", scope)
	_emp_charge = data.emp.charge
	_emp_ready = ready_now
	nodes["FTLPanel"].present(data)
	# No enemy EMP mechanic is currently implemented. Retain the passive control for future scenarios.
	if enemy_emp.visible: enemy_emp.hide()

func refresh_ships_and_cards(data: Dictionary) -> void:
	nodes["EnemyTurnBanner"].show_enemy_turn(
		data.current_actor == "enemy" and data.winner.is_empty(), card_slots
	)
	nodes["PlayerShip/ShieldPlaceholder"].visible = (
		data.player.shields > 0 and not data.shields_disabled
	)
	nodes["EnemyShip/ShieldPlaceholder"].visible = (
		data.enemy.shields > 0 and not data.shields_disabled
	)
	var player_can_act: bool = (
		data.winner.is_empty() and data.current_actor == "player" and not data.resolving_card and not data.presentation_locked
	)
	var hand_ready: bool = data.get("card_input_ready", player_can_act)
	var tactical_selection: bool = data.get("tactical_selection", false)
	if design != null and design.command_console:
		console.show_shields(0 if data.shields_disabled else data.player.shields, 0 if data.shields_disabled else data.enemy.shields)
	for side in ["player", "enemy"]:
		var ship: Dictionary = data[side]
		var hull_bar: Control = nodes[side.capitalize() + "HullBar"]
		var hull_label: Label = nodes[side + "_hull_label"]
		hull_label.text = "Hull %d/%d" % [ship.hull, ship.hull_capacity]
		hull_bar.update_hull(ship.hull, ship.hull_capacity)
		var hull_tint: Color = hull_bar.plating_color if ship.hull > ship.hull_capacity else hull_bar.condition_color()
		hull_label.add_theme_color_override("font_color", Color.WHITE if _callout_style and design.tactical_polish and ship.hull <= ship.hull_capacity else hull_tint)
		var hull_frame: Holo.Frame = _hull_frames[side]
		var border := Color(hull_tint, hull_frame.border_color.a)
		if hull_frame.border_color != border: hull_frame.border_color = border
		_shield_stacks[side].update_shields(ship.shields, data.shields_disabled)
		if _callout_style and design.tactical_polish:
			var inactive: bool = data.shields_disabled or (design.command_console and ship.shields <= 0)
			var tint := Holo.DEFAULT.muted if inactive else SHIELD_READOUT
			if design.command_console: _shield_icons[side].ink = tint
			nodes[side + "_shields_label"].add_theme_color_override("font_color", tint)
		for i in RESERVES.size():
			var reserve: String = RESERVES[i]
			var production: String = PRODUCTION[i]
			var amount: Label = nodes[side + "_" + reserve + "_label"]
			nodes["battle_effects"].set_number(amount, ship[reserve])
			amount.accessibility_name = "%s %d" % [reserve.capitalize(), ship[reserve]]
			var label: Label = nodes[side + "_" + production + "_label"]
			label.set_meta("income", ship[production])
			_format_production(label, i, ship[production])
			label.tooltip_text = "%s %+d per turn" % [production.capitalize(), ship[production]]
			label.accessibility_name = label.tooltip_text
	for slot in range(cards.size()):
		var button = cards[slot]
		var shown: Dictionary = data.cards[slot]
		var same_card: bool = _card_identities.get(slot) == shown.identity
		_card_identities[slot] = shown.identity
		if button.card_data != shown.preview: button.card_data = shown.preview
		button.set_ion_glow(shown.ion_glow, shown.get("storm_color",Color(0.15,0.55,1.0)))
		button.set_playable(
			shown.present and hand_ready and shown.affordable, int(shown.affordable),
			same_card and shown.present and not data.presentation_locked and button.is_visible_in_tree()
		)
		var occupied: bool = int(data.player.get("armed_trap", {}).get("slot", -1)) == slot
		button.set_armed(occupied)
		if shown.get("jammed", false):
			button.get_node("DiscardButton").text = "Jammed · Discard"
		elif button.get_node("DiscardButton").text == "Jammed · Discard":
			button.refresh_card()
		if occupied or tactical_selection: button.disabled = not (shown.present and hand_ready)
		button.set_discardable(shown.present and hand_ready)
		if tactical_selection and shown.present:
			button.tooltip_text = "Select to compare effects, play or discard"
			button.get_node("DiscardButton").text = "Review"
		elif button.get_node("DiscardButton").text == "Review":
			button.refresh_card()


## Only the confirmed reaction is allowed to supply a face.
func present_trap(board: Control, card: Resource, source: Control, bounds: Rect2, side: String, display_title: String,
		clock: Node = null, seconds := 0.6) -> void:
	board.get_node("ModifierDisplay").clear_reaction()
	var staggered: Control = board.get_node("CardMotion").prepare_trap_reveal(bounds)
	var overlay := TrapPresentation.new()
	board.add_child(overlay)
	board.move_child(overlay, board.settings_button.get_index())
	await overlay.reveal(card, source, bounds, side, nodes["battle_effects"].Preferences.battle_vfx(), display_title, clock, seconds)
	board.set_meta("confirmed_trap_reaction", true)
	if is_instance_valid(staggered): staggered.show()
	overlay.queue_free()


func accent_trap(side: String, kind: String) -> void:
	if not nodes["battle_effects"].Preferences.battle_vfx(): return
	var color := DeckBack.TRAP_INK
	match kind:
		"screen":
			SignalAccent.sweep(nodes[side + "_shields_label"], color, 0.48)
		"plating":
			SignalAccent.sweep(nodes[side + "_hull_label"], color, 0.48)
		"agent":
			SignalAccent.sweep(nodes[side.capitalize() + "Resource3"], color, 0.48)
		"counter":
			for index in range(1, 4):
				SignalAccent.sweep(nodes[side.capitalize() + "Resource%d" % index], color, 0.48)


func shield_stack(side: String) -> Control:
	return _shield_stacks[side]


func boot_targets() -> Array:
	var targets := [header.player, header.enemy, header.turn, nodes.FTLPanel, nodes.allocation_button]
	for side in ["player", "enemy"]:
		var prefix := str(side).capitalize()
		targets.append_array([nodes[prefix + "HullBar"], nodes[side + "_hull_label"], nodes[side + "_shields_label"]])
		for i in range(1, 4):
			targets.append(nodes["%sResource%d" % [prefix, i]])
	return targets + cards


func finish_boot() -> void:
	for side in ["player", "enemy"]:
		var hull: Control = nodes[side.capitalize() + "HullBar"]
		hull.displayed_hull = float(hull.hull)
		_shield_stacks[side].settle_display()
	nodes.FTLPanel.settle_display()


func production_pulse(side: String, income: Dictionary) -> void:
	for index in RESERVES.size():
		var family: String = RESERVES[index]
		if int(income.get(family, 0)) <= 0: continue
		SignalAccent.sweep(nodes["%sResource%d" % [side.capitalize(), index + 1]], Holo.family(family), 0.38, &"production")


func emp_interference() -> void:
	# EMP temporarily disrupts the depicted enemy Shield field and drive.
	if design != null and design.command_console:
		for i in range(1, 4):
			SignalAccent.sweep(nodes["EnemyResource%d" % i], Holo.DEFAULT.emp_bright, 0.30, &"interference")
		return
	if _shield_stacks.enemy.points > 0 and not _shield_stacks.enemy.disabled:
		SignalAccent.sweep(nodes.enemy_shields_label, Holo.DEFAULT.emp_bright, 0.36, &"interference")


func _refresh_interference(status: Dictionary) -> void:
	for side in ["player", "enemy"]:
		var offline: Array = Array(status[side].offline)
		for index in PRODUCTION.size():
			var system: String = PRODUCTION[index]
			var any_change: bool = offline.has(system) != _failure_systems[side].has(system)
			if not any_change: continue
			var tile: Control = nodes["%sResource%d" % [side.capitalize(), index + 1]]
			var badge: Control = tile.get_node("ProductionBadge")
			SignalAccent.sweep(badge, Holo.DEFAULT.hostile if offline.has(system) else Holo.family(system),
				0.30, &"interference" if offline.has(system) else &"sweep")
		_failure_systems[side] = offline


func fit_board_lines(
	board_size: Vector2, mode_rule_origin: Vector2, hand_rule_origin: Vector2
) -> void:
	nodes["ModeRule"].position = mode_rule_origin + Vector2(board_size.x - 1280.0, 0)
	nodes["HandRule"].position = hand_rule_origin + Vector2(0, board_size.y - 720.0)
	var points: PackedVector2Array = nodes["HandRule"].points
	points[points.size() - 1].x = board_size.x - 24.0
	nodes["HandRule"].points = points


func fit_combat_controls(bounds: Rect2) -> void:
	if is_instance_valid(tactical): tactical.dismiss(true)
	var streamlined: bool = design != null and design.streamlined_hand
	var card_scale := Layout.hand_scale(bounds, streamlined, design)
	var hand := Layout.hand_rect(bounds, streamlined, design, cards.size())
	for index in range(cards.size()):
		var card: Control = cards[index]
		card.fit_battle_hand_card(card_scale, hand.position + Vector2(index * (Layout.CARD_SIZE.x * card_scale + Layout.CARD_GAP), 0.0), bounds.get_center().x)
	# Fit against the physical six slots after layout, not a viewport estimate;
	# a hidden slot or a transient raised inspection does not move the row.
	var laid_out_hand: Rect2 = cards.front().get_rect().merge(cards.back().get_rect()) if not cards.is_empty() else hand
	nodes["EnemyTurnBanner"].fit_hand(laid_out_hand)
	var hand_top := hand.position.y
	nodes["HandRule"].visible = design == null or not design.command_console
	nodes["HandRule"].position.y = hand_top - 8 - 359
	nodes["LastActionLabel"].position = Vector2(bounds.position.x + 16, hand_top - 32)
	nodes["LastActionLabel"].size.x = bounds.size.x - 160


static func bind_reference(control: Control, overlay: Node, section: String) -> void:
	control.mouse_filter = Control.MOUSE_FILTER_STOP
	control.tooltip_text += "\nTap for GAME REFERENCE"
	control.gui_input.connect(func(event):
		var pressed: bool = (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed) or (event is InputEventScreenTouch and event.pressed)
		if pressed:
			control.accept_event()
			overlay.show_reference(section))
