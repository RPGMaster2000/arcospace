extends RefCounted
## Shared safe bounds for the hand and mirrored battlefield HUD.
const Holo = preload("res://scripts/ui/holographic/skin.gd")
const Typography = preload("res://scripts/ui/holographic/typography.gd")
const Console = preload("res://scripts/ui/command_console.gd")
const FAMILIES = ["materials", "energy", "crew"]
const PRODUCTION = ["synthesizer", "reactor", "quarters"]
const BUTTON_SIZE = Vector2(48, 48)
const CARD_SIZE := Vector2(198, 294)
const CARD_GAP := 10.0
const DEFENSE_HEIGHT := 31.0
const TRAY_PADDING := 10.0
const RESOURCE_VERTICAL_PAD := 2.0
const RESOURCE_ROW_GAP := 1.0
const PRODUCTION_VERTICAL_PAD := 2.0
const RESOURCE_TARGET_HEIGHT := 80.0
const SIDE_RAIL_EXTRA_HEIGHT := 32.0


static func production_caption(amount: int, tag: String, integrated: bool) -> String:
	return "/%+d" % amount if integrated else "%s %+d" % [tag, amount]

static func safe_insets(view: Control) -> Vector4:
	if not OS.has_feature("android") and not OS.has_feature("ios"):
		return Vector4.ZERO
	var inset := scaled_insets(
		DisplayServer.get_display_safe_area(), DisplayServer.window_get_size(), view.size
	)
	return symmetric_horizontal_insets(inset) if OS.has_feature("android") else inset


static func scaled_insets(safe: Rect2i, window: Vector2i, logical: Vector2) -> Vector4:
	if safe.size.x <= 0 or safe.size.y <= 0 or window.x <= 0 or window.y <= 0:
		return Vector4.ZERO
	var factor := logical / Vector2(window)
	return Vector4(
		maxi(0, safe.position.x) * factor.x,
		maxi(0, safe.position.y) * factor.y,
		maxi(0, window.x - safe.end.x) * factor.x,
		maxi(0, window.y - safe.end.y) * factor.y
	)


## Mirror the larger cutout inset on both sides, regardless of landscape orientation.
static func symmetric_horizontal_insets(inset: Vector4) -> Vector4:
	var side := maxf(inset.x, inset.z)
	return Vector4(side, inset.y, side, inset.w)


static func safe_bounds(view_size: Vector2, inset: Vector4) -> Rect2:
	var mirrored := symmetric_horizontal_insets(inset)
	return Rect2(mirrored.x, mirrored.y, view_size.x - mirrored.x * 2, view_size.y - mirrored.y - mirrored.w)


static func hand_scale(bounds: Rect2, streamlined: bool, design: Resource = null) -> float:
	var cap := 0.86 if streamlined else 1.0
	if design != null and design.aerospace and streamlined:
		var gutter := clampf(bounds.size.x * 0.115, 66.0, 152.0)
		cap = clampf(bounds.size.y * design.hand_height / 294.0, 0.58, 0.94)
		if design.command_console:
			gutter = clampf(bounds.size.x * 0.168, 116.0, 212.0)
			cap = clampf(bounds.size.y * design.hand_height / CARD_SIZE.y, 0.42, 0.90)
		return clampf((bounds.size.x - gutter * 2.0 - 50.0) / 1188.0, 0.25, cap)
	return clampf((bounds.size.x - 82.0) / 1188.0, 0.25, cap)


static func hand_rect(bounds: Rect2, streamlined: bool, design: Resource = null, slots := 6) -> Rect2:
	var card := CARD_SIZE * hand_scale(bounds, streamlined, design)
	var width := card.x * slots + CARD_GAP * (slots - 1)
	return Rect2(bounds.get_center().x - width * 0.5, bounds.end.y - 12.0 - card.y, width, card.y)


static func flight_frame(bounds: Rect2, streamlined: bool, design: Resource = null) -> Rect2:
	var card_top := hand_rect(bounds, streamlined, design).position.y
	var top := bounds.position.y + minf(90.0, bounds.size.y * 0.21)
	if design != null and design.command_console: card_top -= DEFENSE_HEIGHT + 8.0
	return Rect2(bounds.position.x + 14.0, top, maxf(1.0, bounds.size.x - 28.0),
		maxf(1.0, card_top - top - 12.0))


static func fit(view: Control, menu: Button, allocation: Button, bounds: Rect2) -> void:
	if view.hud.design != null and view.hud.design.aerospace and (bounds.size.x >= 650.0 or view.hud.design.command_console):
		_fit_aerospace(view, menu, allocation, bounds)
		return
	menu.opens_upwards = false
	Console.style_key(menu, Color.WHITE, false)
	Console.style_key(allocation, Color.WHITE, false)
	view.allocation_popup.dock_floor = -1.0
	view.allocation_popup.vertical = false
	view.allocation_popup._main_icon.vertical_launcher = false
	view.hud.fit_callout_style(false)
	view.hud.console.hide()
	view.hud.enemy_emp.hide()
	view.get_node("FTLPanel").set_horizontal_gauge(false)
	view.get_node("FTLPanel").set_round_gauge(false)
	var tokens := Holo.DEFAULT
	var edge := float(tokens.section_gap)
	var padding := float(tokens.compact_padding)
	var gap := float(tokens.spacing)
	var left := bounds.position.x + edge
	var right := bounds.end.x - edge
	var midpoint := bounds.get_center().x
	menu.position = Vector2(left, bounds.position.y + 16)
	menu.size = Vector2(48, 48)
	var identity_inset := menu.size.x + gap + padding
	view.hud.header.fit(view.size.x, left + identity_inset, right - identity_inset, bounds.position.y + 12)

	var hand: Control = view.get_node(view.card_slots[0])
	var status_height := 45.0
	var status_y := hand.position.y - 14.0 - status_height
	var allocation_y := status_y - BUTTON_SIZE.y - tokens.related_gap
	var y := bounds.position.y + 76.0
	var rail := 100.0 if bounds.size.x >= 880 else 82.0
	# Defense telemetry occupies the inner lanes. Reserve the complete open
	# allocation flyout (including its hold tooltip), not just its launcher.
	var card_width := hand.size.x * hand.scale.x
	var group_width := minf(258.0, card_width * 1.30)
	if view.hud.design != null and view.hud.design.spatial and bounds.size.x >= 1000.0:
		group_width = maxf(246.0, group_width)
	var min_flank := (group_width + card_width) * 0.5 + gap * 2
	var max_flank := midpoint - left - group_width * 0.5
	var flank := clampf(view._defense_flank_offset(), min_flank, maxf(min_flank, max_flank))
	var defense_left := midpoint - flank - group_width * 0.5
	var flyout_end: float = left + rail + tokens.related_gap + view.allocation_popup.expanded_width()
	if flyout_end + gap <= defense_left:
		allocation_y += SIDE_RAIL_EXTRA_HEIGHT
	var row_budget := (allocation_y - y - gap * 2 - tokens.related_gap) / 3.0
	_set_production_font(view, 14 if rail >= 100.0 else 12)
	var rows := _measure_resource_rows(view)
	var min_height := rows.x + rows.y + rows.z + 2 * (RESOURCE_VERTICAL_PAD + RESOURCE_ROW_GAP)
	# Preserve a vertical rail on tighter screens whenever it still fits.
	for fallback in [13, 12]:
		if row_budget >= min_height: break
		_set_production_font(view, mini(fallback, 14 if rail >= 100.0 else 12))
		rows = _measure_resource_rows(view)
		min_height = rows.x + rows.y + rows.z + 2 * (RESOURCE_VERTICAL_PAD + RESOURCE_ROW_GAP)
	var integrated: bool = view.hud.design != null and view.hud.design.telemetry and bounds.size.x >= 1000.0
	view.hud.fit_telemetry(integrated)
	var horizontal := integrated or row_budget < min_height
	if horizontal:
		rail = clampf((right - left - gap * 5) / 6.0, 64, 91)
		_set_production_font(view, 12 if rail >= 82.0 else 11)
		rows = _measure_resource_rows(view)
		min_height = rows.x + rows.y + rows.z + 2 * (RESOURCE_VERTICAL_PAD + RESOURCE_ROW_GAP)
	var height := 48.0 if integrated else (min_height if horizontal else minf(row_budget, maxf(RESOURCE_TARGET_HEIGHT, min_height)))
	if integrated:
		rail = clampf((right - left - 340.0) / 6.0, 66.0, 108.0)
	for side in ["Player", "Enemy"]:
		var x := left if side == "Player" else right - rail
		var direction := 1.0 if side == "Player" else -1.0
		for i in FAMILIES.size():
			var tile: Control = view.get_node("%sResource%d" % [side, i + 1])
			tile.position = Vector2(x + i * (rail + gap) * direction, y) if horizontal else Vector2(x, y + i * (height + gap))
			tile.size = Vector2(rail, height)
			if integrated: _fit_integrated_resource(tile, i)
			else: _fit_resource(tile, i, padding, rows, min_height)
		view.hud.fit_resource_backing(side)

	var materials: Control = view.get_node("PlayerResource1")
	var crew: Control = view.get_node("PlayerResource3")
	var resources := materials.get_rect().merge(crew.get_rect())
	var emp: Control = view.get_node("FTLPanel")
	emp.set_integrated(integrated)
	emp.position = Vector2(resources.end.x + tokens.related_gap, resources.position.y)
	emp.size = Vector2(materials.size.x * 0.24, resources.size.y)
	if integrated:
		emp.position = Vector2(left, resources.end.y + tokens.related_gap)
		emp.size = Vector2(32.0, 76.0)

	var tile_width := (group_width - gap) * 0.5
	for side in ["Player", "Enemy"]:
		var player: bool = side == "Player"
		var hull: Control = view.get_node(side + "HullLabel")
		var shield: Control = view.get_node(side + "ShieldsLabel")
		var hull_bar: Control = view.get_node(side + "HullBar")
		var origin := midpoint + (-flank if player else flank) - group_width * 0.5
		hull.position = Vector2(origin if player else origin + tile_width + gap, status_y)
		shield.position = Vector2(origin + tile_width + gap if player else origin, status_y)
		for label in [hull, shield]:
			label.size = Vector2(tile_width, status_height)
			label.add_theme_font_size_override("font_size", 17 if tile_width < 122 else 20)
		hull_bar.position = hull.position + Vector2(padding, hull.size.y - padding - 6)
		hull_bar.size = Vector2(tile_width - 2 * padding, 6)
	view.hud.record_status_origins()
	allocation.size = Vector2(rail, BUTTON_SIZE.y)
	allocation.position = Vector2(left, resources.end.y + tokens.related_gap)
	if integrated:
		allocation.position.x = emp.activation_bounds().end.x + gap
	menu.popup_top = resources.end.y + gap if integrated else 0.0

	var action_log: Control = view.get_node("LastActionLabel")
	if action_log.visible:
		action_log.position = Vector2(left + rail + gap, bounds.position.y + 75)
		action_log.size.x = right - left - 2 * (rail + gap)
	var activation: Rect2 = emp.activation_bounds()
	var warning_edge: float = maxf(emp.get_rect().end.x, activation.end.x) + tokens.related_gap * 2 + view.hud.player_panel.HANDLE_WIDTH
	view.get_node("SystemsFailureDisplay").fit(warning_edge,
		right - rail - gap - view.hud.enemy_panel.HANDLE_WIDTH, allocation.position.y - gap)


static func _fit_aerospace(view: Control, menu: Button, allocation: Button, bounds: Rect2) -> void:
	var left := bounds.position.x + 22.0
	var right := bounds.end.x - 22.0
	var center := bounds.get_center().x
	var design: Resource = view.hud.design
	var hand: Control = view.hud.cards[0]
	var footer := bounds.end.y - 59.0
	var rail := clampf((bounds.size.x - 218.0) / 6.0, 62.0, 136.0)
	var gap := 5.0
	var polish: bool = design.tactical_polish
	var strip_y := bounds.position.y + (61.0 if polish else 79.0)
	if design.command_console:
		rail = clampf(bounds.size.x * 0.075, 64.0, 105.0)
		strip_y = bounds.position.y + 61.0
	var strip_width := 3.0 * rail + 2.0 * gap
	menu.position = Vector2(left, footer)
	menu.size = BUTTON_SIZE
	menu.opens_upwards = true
	menu.popup_top = bounds.position.y + 128.0
	view.hud.header.fit(view.size.x, bounds.position.x + 43.0, bounds.end.x - 43.0,
		bounds.position.y + 12.0, design.aircraft_identity, design.accent, polish, design.header_contrast, strip_width)
	view.hud.fit_telemetry(true, design.telemetry)
	Console.style_key(menu, Color("#d7e8f4"), design.command_console)
	Console.style_key(allocation, Color("#6be5fd"), design.command_console)
	for button in [menu, allocation]:
		if polish: button.add_theme_font_override("font", Typography.face(Typography.Heading))
		else: button.remove_theme_font_override("font")
	for side in ["Player", "Enemy"]:
		var origin := left if side == "Player" else right - strip_width
		for i in FAMILIES.size():
			var tile: Control = view.get_node("%sResource%d" % [side, i + 1])
			tile.position = Vector2(origin + i * (rail + gap), strip_y)
			tile.size = Vector2(rail, 48.0)
			if design.command_console: _fit_console_resource(tile, i)
			elif design.telemetry: _fit_aerospace_resource(tile, i)
			else: _fit_integrated_resource(tile, i)
		view.hud.fit_resource_backing(side)

	if design.command_console:
		var angle: float = design.hand_lean if view._motion_allowed and design.streamlined_hand and polish else 0.0
		view.hud.fit_console_defense(hand_rect(bounds, design.streamlined_hand, design, view.hud.cards.size()), angle)
	else:
		view.hud.console.hide()
		_fit_aerospace_callouts(view, bounds, center, hand.position.y, left, polish)

	var emp: Control = view.get_node("FTLPanel")
	emp.set_integrated(true)
	emp.set_round_gauge(design.round_emp, polish)
	emp.set_horizontal_gauge(design.command_console)
	emp.size = Vector2(136, 58) if design.round_emp else Vector2(32, 75)
	var player_home: Rect2 = view.hud.defense_origins.player
	var emp_x := clampf(left + bounds.size.x * 0.10, left, maxf(left, player_home.position.x - emp.size.x - 12.0))
	emp.position = Vector2(emp_x, hand.position.y - emp.size.y - 12.0)
	if polish and design.round_emp:
		emp.position = Vector2(player_home.position.x - emp.size.x - 16.0, player_home.get_center().y - emp.size.y * 0.5)
	var enemy_emp: Control = view.hud.enemy_emp
	enemy_emp.hide()
	if design.command_console:
		# EMP is a thin optical readout above the player's defense lane.
		# Retain a 48px input region without painting a 48px panel.
		var emp_size := Vector2(minf(player_home.size.x, 244.0), 48.0)
		emp.size = emp_size
		emp.position = Vector2(player_home.position.x, player_home.position.y - emp_size.y - 3.0)
		# Status rails keep their original header clearance, not the new EMP position.
		var status_top: float = strip_y + 84.0
		var status_bottom: float = view.hud.console.position.y - 9.0
		var status_height := minf(132.0, maxf(44.0, status_bottom - status_top))
		var rail_top := (status_top + status_bottom - status_height) * 0.5
		var trap_bottom: float = strip_y + 35.0 + view.hud.header.enemy_trap.size.y * 1.14
		var trap_inset := 36.0 if rail_top < trap_bottom else 0.0
		view.hud.header.fit_console_trap(Rect2(Vector2(right - strip_width, strip_y), Vector2(strip_width, 27.0)), trap_inset)
	allocation.position = Vector2(left + 54.0, footer)
	allocation.size = Vector2(78.0, BUTTON_SIZE.y)
	if design.command_console:
		var side_space: float = view.hud.console.position.x - bounds.position.x
		var width := clampf((side_space - 24.0) / 3.0 - 4.0, 48.0, 63.0)
		var size_key := Vector2(width, 70.0)
		var start := Vector2(bounds.position.x + maxf(6.0, side_space - 3.0 * width - 18.0), bounds.end.y - 81.0)
		menu.position = start
		menu.size = size_key
		allocation.position = start + Vector2(width + 4.0, 0.0)
		allocation.size = size_key
		view.hud.boon_button.custom_minimum_size = size_key
		view.hud.boon_button.position = start + Vector2(2.0 * (width + 4.0), 0.0)
		if view.hud.boon_button.position.x + width > view.hud.console.position.x - 3.0:
			view.hud.boon_button.position -= Vector2(2.0 * (width + 4.0), 74.0)
		view.hud.boon_button.size = size_key
		view.hud.fit_boons_key(true)
	else:
		view.hud.fit_boons(bounds, allocation)
		view.hud.fit_boons_key(false)
	view.allocation_popup.dock_floor = view.hud.console.position.y - 8.0 if design.command_console else emp.position.y - 9.0
	view.allocation_popup.vertical = polish
	view.allocation_popup.vertical_left = left
	view.allocation_popup.vertical_right = hand.position.x - 6.0
	view.allocation_popup._main_icon.vertical_launcher = polish
	var log: Control = view.get_node("LastActionLabel")
	if log.visible:
		log.position = Vector2(center - 205.0, hand.position.y - 36.0)
		log.size.x = 410.0
	view.get_node("SystemsFailureDisplay").fit(left, right,
		strip_y + 84.0 if design.command_console else strip_y + 47.0,
		design.command_console)


static func _fit_aerospace_callouts(view: Control, bounds: Rect2, center: float, hand_top: float, left: float, polish: bool) -> void:
	var design: Resource = view.hud.design
	var callout_width := clampf(bounds.size.x * 0.145, 130.0, 186.0)
	var strip: bool = polish and (design.compact_callouts or bounds.size.x < 1040.0)
	if polish: callout_width = clampf(bounds.size.x * 0.135, 140.0, 172.0)
	if strip: callout_width = 170.0
	for side in ["Player", "Enemy"]:
		var direction := -1.0 if side == "Player" else 1.0
		var hull: Control = view.get_node(side + "HullLabel")
		var shield: Control = view.get_node(side + "ShieldsLabel")
		var bar: Control = view.get_node(side + "HullBar")
		var x := center + direction * bounds.size.x * 0.24 - callout_width * 0.5
		if polish and design.round_emp and side == "Player":
			x = maxf(x, left + 136.0 + 16.0)
		var y := hand_top - 88.0
		hull.position = Vector2(x, y)
		hull.size = Vector2(108.0 if strip else callout_width, 25.0 if polish else 29.0)
		shield.position = Vector2(x + 108.0, y) if strip else Vector2(x, y + (33.0 if polish else 42.0))
		shield.size = Vector2(62.0 if strip else callout_width, 25.0 if polish else 34.0)
		bar.position = Vector2(x + 4.0, y + (26.0 if polish else 32.0))
		bar.size = Vector2(callout_width - 12.0, 6.0 if polish else 8.0)
	view.hud.fit_callout_style(true, strip)
	view.hud.record_status_origins()


static func _fit_aerospace_resource(tile: Control, index: int) -> void:
	var family: Label = tile.get_node("FamilyLabel")
	var reserve: Label = tile.get_node(FAMILIES[index])
	var production: Label = tile.get_node(PRODUCTION[index])
	var icon: Control = tile.get_node("ResourceGlyph")
	var width := tile.size.x
	var small := width < 104.0
	icon.size = Vector2.ONE * (21.0 if small else 28.0)
	icon.position = Vector2(2.0, 11.0)
	var ink_start := icon.get_rect().end.x + 4.0
	var income_width := 34.0 if small else 45.0
	family.position = Vector2(ink_start, 0.0)
	family.size = Vector2(width - ink_start, 14.0)
	reserve.position = Vector2(ink_start, 10.0)
	reserve.size = Vector2(width - ink_start - income_width, 35.0)
	production.position = Vector2(reserve.get_rect().end.x + 1.0, 16.0)
	production.size = Vector2(income_width - 1.0, 28.0)


static func _fit_console_resource(tile: Control, index: int) -> void:
	var amount: Label = tile.get_node(FAMILIES[index])
	var production: Label = tile.get_node(PRODUCTION[index])
	var icon: Control = tile.get_node("ResourceGlyph")
	var small := tile.size.x < 82.0
	var icon_size := 19.0 if small else 24.0
	var income_width := 26.0 if small else 33.0
	icon.position = Vector2(1.0, 2.0)
	icon.size = Vector2.ONE * icon_size
	amount.position = Vector2(icon_size + 3.0, 0.0)
	amount.size = Vector2(tile.size.x - amount.position.x - income_width, 27.0)
	amount.add_theme_font_size_override("font_size", 22 if small else 27)
	production.position = Vector2(amount.get_rect().end.x + 2.0, 5.0)
	production.size = Vector2(income_width - 2.0, 21.0)
	production.add_theme_font_size_override("font_size", 13 if small else 15)
	tile.size.y = 27.0


static func _fit_integrated_resource(tile: Control, index: int) -> void:
	var family: Label = tile.get_node("FamilyLabel")
	var reserve: Label = tile.get_node(FAMILIES[index])
	var production: Label = tile.get_node(PRODUCTION[index])
	var width := tile.size.x
	family.position = Vector2(4, 2)
	family.size = Vector2(width - 8.0, 13)
	var icon: Control = tile.get_node("ResourceGlyph")
	icon.position = Vector2(5, 20)
	icon.size = Vector2.ONE * 16.0
	reserve.position = Vector2(22, 15)
	reserve.size = Vector2(width * 0.62 - reserve.position.x, 27)
	production.position = Vector2(reserve.get_rect().end.x, 18)
	production.size = Vector2(width - production.position.x - 1.0, 24)


static func _set_production_font(view: Control, font_size: int) -> void:
	for side in ["Player", "Enemy"]:
		for i in PRODUCTION.size():
			var label: Label = view.get_node("%sResource%d/%s" % [side, i + 1, PRODUCTION[i]])
			if label.get_theme_font_size("font_size") != font_size:
				label.add_theme_font_size_override("font_size", font_size)


static func _measure_resource_rows(view: Control) -> Vector3:
	# Share the tallest measured row on either side so the rails mirror even
	# when shaped text uses a different fallback font.
	var rows := Vector3.ZERO
	for side in ["Player", "Enemy"]:
		for i in FAMILIES.size():
			var tile := view.get_node("%sResource%d" % [side, i + 1])
			rows.x = maxf(rows.x, _line_height(tile.get_node("FamilyLabel")))
			rows.y = maxf(rows.y, _line_height(tile.get_node(FAMILIES[i])))
			rows.z = maxf(rows.z, _line_height(tile.get_node(PRODUCTION[i])) + 2 * PRODUCTION_VERTICAL_PAD)
	return rows


static func _line_height(label: Label) -> float:
	return ceilf(maxf(label.get_line_height(), label.get_minimum_size().y))


static func _fit_resource(tile: Control, index: int, pad: float, rows: Vector3, min_height: float) -> void:
	var width := tile.size.x - 2 * pad
	var reserve: Label = tile.get_node(FAMILIES[index])
	var production: Label = tile.get_node(PRODUCTION[index])
	var family: Label = tile.get_node("FamilyLabel")
	var badge: Control = tile.get_node("ProductionBadge")
	# Grow insets and gaps with spare height; production uses the shared
	# readable font selected for the available rail width and height.
	var extra := (tile.size.y - min_height) * 0.25
	var gap := RESOURCE_ROW_GAP + extra
	family.position = Vector2(pad, RESOURCE_VERTICAL_PAD + extra)
	family.size = Vector2(width, rows.x)
	reserve.position = Vector2(pad, family.get_rect().end.y + gap)
	reserve.size = Vector2(width, rows.y)
	badge.position = Vector2(pad, reserve.get_rect().end.y + gap)
	badge.size = Vector2(width, rows.z)
	production.position = badge.position + Vector2(0, PRODUCTION_VERTICAL_PAD)
	production.size = Vector2(width, rows.z - 2 * PRODUCTION_VERTICAL_PAD)
