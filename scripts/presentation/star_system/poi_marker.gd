extends Button

const StarfrontArt = preload("res://resources/presentation/starfront_art_profile.tres")
const Preferences = preload("res://scripts/ui/menu_preferences.gd")
const Type = preload("res://scripts/ui/holographic/typography.gd")
const Meter = preload("res://scripts/ui/holographic/segmented_meter.gd")
const Holo = preload("res://scripts/ui/holographic/skin.gd")
# Presentation-only destination tag; the map supplies its projected anchor each frame.
const EMOJI_FONT = preload("res://assets/fonts/ArcospaceEmoji.ttf")
const ICONS = {
	"mining_operation": "⛏️", "research_station": "🔬", "quarantined_colony": "☣️",
	"fuel_depot":"🏪", "sensor_relay":"🔬", "ancient_navigation_array":"🌀", "raider_cache":"☠️",
	"gas_giant": "🪐", "trading_outpost": "🏪", "derelict_starship": "🚀",
	"pirate_debris_field": "☠️", "battle": "⚔️", "spatial_anomaly": "🌀",
	"unstable_wormhole": "🕳️", "radiation_nebula": "☢️", "distress_signal": "🆘", "unknown": "❓"
}
const FALLBACKS = {"research_station":"🛰️","quarantined_colony":"⚕️","trading_outpost":"⚖️","unstable_wormhole":"🌀","distress_signal":"📡"}

# Map tags use monochrome instrument symbols inside the existing hit area.
# Lattice, environmental and unmapped tags retain their specialized labels.
const CATEGORY := {
	"distress_signal": "distress", "spatial_anomaly": "anomaly",
	"unstable_wormhole": "anomaly", "ancient_navigation_array": "anomaly",
	"trading_outpost": "trade", "fuel_depot": "trade", "battle": "contact",
	"gas_giant": "gas", "mining_operation": "mining", "research_station": "utility", "sensor_relay": "utility",
	"derelict_starship": "wreck", "pirate_debris_field": "wreck", "raider_cache": "wreck",
}
const TACTICAL_CATEGORIES := {
	"radiation_nebula": "hazard", "quarantined_colony": "hazard",
	"elite": "contact", "boss": "contact", "unknown": "utility",
}
const CATEGORY_INK := {
	"hazard": Color("ffd481"), "distress": Color("ff987d"), "anomaly": Color("bca5ff"), "trade": Color("6be2c0"),
	"gas": Color("e4c9a1"), "mining": Color("ffcc83"), "utility": Color("81caff"), "wreck": Color("ccab99"),
}
# Strokes are pairs of x/y coordinates centered on the tag.
# Muted but distinguishable service hues; hostile contact red remains reserved.
const CHART_HOLO_INK := {
	"hazard": Color("e6bd84"), "distress": Color("e1a58f"), "anomaly": Color("c2abed"),
	"trade": Color("92dec9"), "mining": Color("e3cb9c"), "utility": Color("a4cbee"),
	"wreck": Color("c8b7aa"), "gas": Color("a4cbee"),
}
const STROKES := {
	"hazard": [[0,-13, 12,9, -12,9, 0,-13], [0,-5, 0,1], [-1,5, 1,5]],
	"distress": [[0,-13, 13,0, 0,13, -13,0, 0,-13], [0,-5, 0,2], [-1,6, 1,6]],
	"anomaly": [[-11,4, -7,9, 0,11, 8,7, 11,0, 7,-8, 0,-10, -6,-6, -7,0, -3,4, 3,3, 5,-1]],
	"trade": [[-11,-5, 11,-5, 6,-10], [11,5, -11,5, -6,10], [-11,-5, -6,-10], [11,5, 6,10]],
	"contact": [[-12,-6, 0,0, 12,-6, 0,12, -12,-6], [-8,10, -4,6], [8,10, 4,6]],
	"gas": [[-8,-2, -6,-7, 0,-9, 6,-6, 8,0, 5,7, -1,9, -7,5, -8,-2], [-13,5, -9,7, 2,3, 10,-2, 13,-6]],
	"mining": [[-10,-3, -5,-11, 6,-10, 11,-3, 7,9, -6,11, -10,-3], [-5,-11, 1,-2, 11,-3], [1,-2, -6,11]],
	"utility": [[-11,-5, 0,-11, 11,-5, 11,5, 0,11, -11,5, -11,-5], [-5,0, 5,0], [0,-5, 0,5]],
	"wreck": [[-11,5, -3,-9, 3,-11, 1,-4, -2,-1], [1,2, 4,0, 10,-1, 7,7, -4,11]],
}


static func icon_for(kind: String) -> String:
	var glyph: String = ICONS.get(kind,ICONS.unknown)
	return glyph if EMOJI_FONT.has_char(glyph.unicode_at(0)) else FALLBACKS.get(kind,"◇")

var tactical := false
# A critical contact can use a compact icon with a separately occluded name.
var compact_contact := false
var urgent := false
# Starfront threat hierarchy, independent of hit arbitration and encounter state.
var combat_contact := false
var contact_shape := "fighter"
var category := ""
var _paths: Array[PackedVector2Array] = []
var hit_allowed: Callable
var nearest_hit: Callable
var objective_badge: Label
var objective_value := ""
var anchor_point := Vector2.ZERO
var icon_center := Vector2.ZERO
var planet_name: Label
var completion_badge: Control
var completed := false
var unavailable := false
var selected := false
var hovered := false
var secondary := false
var accent := Color("a6e9ff")
var contrast: bool = false
var lattice_tag := false
var lattice_show_name := false
var lattice_name_occluded := false
var recharge_ratio := -1.0
var warzone_importance := 0 # 0 ordinary, 1 strategic command/chokepoint, 2 active final objective
var warzone_consolidation := -1.0
var capture_ratio := 0.0
var capture_tint := Color.WHITE
var in_clash := false
var fleet_strength := -1.0
var forecast: Dictionary = {}
var _pulse := 0.0
const SELECTION_DURATION := 0.18
const SELECTION_SPARK = preload("res://third_party/combat_vfx/kenney/spark.png")
var _selection_tween: Tween
var _selection_progress := 1.0
var _label_tween: Tween
var _label_progress := 1.0


func set_warzone_readout(progress: float, tint: Color, clash: bool, strength: float = -1.0) -> void:
	capture_ratio = progress
	capture_tint = tint
	in_clash = clash
	fleet_strength = strength
	set_process(clash or warzone_importance == 2)
	queue_redraw()


func set_integrity(value: int, maximum: int) -> void:
	var ratio := clampf(float(value) / maxi(1, maximum), 0, 1)
	if is_equal_approx(fleet_strength, ratio): return
	fleet_strength = ratio
	queue_redraw()


func set_warzone_importance(tier: int, consolidation: float = -1.0) -> void:
	var next_tier := clampi(tier, 0, 2)
	var next_progress := clampf(consolidation, 0.0, 1.0) if consolidation >= 0.0 else -1.0
	if warzone_importance == next_tier and is_equal_approx(warzone_consolidation, next_progress): return
	var tier_changed := warzone_importance != next_tier
	warzone_importance = next_tier
	warzone_consolidation = next_progress
	set_process(in_clash or warzone_importance == 2)
	if tier_changed: _refresh_state()
	else: queue_redraw()


func set_recharge(value: float) -> void:
	if is_equal_approx(recharge_ratio, value): return
	recharge_ratio = value
	queue_redraw()


func set_forecast(value: Dictionary) -> void:
	if forecast == value: return
	forecast = value
	queue_redraw()


func _process(delta: float) -> void:
	if not (in_clash or warzone_importance == 2) or not is_visible_in_tree():
		return
	if Preferences.ui_motion() == 0:
		if _pulse != 0.0:
			_pulse = 0.0
			queue_redraw()
		return
	_pulse = fmod(_pulse + delta * 3.8, TAU)
	queue_redraw()


func style_tag(color: Color) -> void:
	set_process(false)
	accent = saturated_ink(color) if combat_contact else color.lerp(Holo.STRATEGIC.muted, 0.16)
	if tactical and not combat_contact:
		var gray := color.get_luminance()
		accent = color.lerp(Color(gray, gray, gray), 0.35).darkened(0.10)
	accent.a = 1.0
	flat = false
	# Bitmap emoji must use native advances; synthetic emboldening distorts them.
	add_theme_font_override("font", EMOJI_FONT)
	add_theme_font_size_override("font_size", 22 if lattice_tag else 28)
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		var box := Holo.frame("focus" if state == "focus" else "marker", accent, state, Holo.STRATEGIC)
		box.draw_center = state!="focus" # Focus overlays the normal box: no second half-alpha fill.
		box.bg_color = Color(accent.r*0.12,accent.g*0.12,accent.b*0.12,0.5)
		box.depth_color = Holo.STRATEGIC.surface_depth
		box.cut = 7.0 if lattice_tag else 9.0
		box.lower_edge = Color(accent.darkened(0.35), 1.0)
		box.border_color = accent * Color(1, 1, 1, 0.65)
		box.content_margin_left = 7
		box.content_margin_right = 7
		box.content_margin_top = 4
		box.content_margin_bottom = 4
		if state in ["hover", "focus", "pressed"]:
			box.bg_color = Color(accent.r*0.22,accent.g*0.22,accent.b*0.22,0.5)
			box.border_color = accent
		if state == "disabled":
			box.border_color.a = 0.35
		add_theme_stylebox_override(state, box)
	mouse_entered.connect(func(): _set_hovered(true))
	mouse_exited.connect(func(): _set_hovered(false))
	focus_entered.connect(_refresh_state)
	focus_exited.connect(_refresh_state)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		add_theme_color_override(state, accent)
	add_theme_color_override("font_disabled_color", accent.lerp(Color.WHITE, 0.5).darkened(0.18))
	add_theme_color_override("font_outline_color", Color("020611"))
	add_theme_constant_override("outline_size", 3)


func highlighted() -> bool:
	return selected or hovered or has_focus()

func priority() -> int:
	return 3 if selected else (2 if highlighted() or warzone_importance == 2 else (0 if completed else 1))

func set_state(is_completed: bool, blocked: bool, is_selected: bool) -> void:
	if completed==is_completed and unavailable==blocked and selected==is_selected: return
	var visual_change: bool = completed!=is_completed or selected!=is_selected
	completed = is_completed
	unavailable = blocked
	var selection_changed := selected != is_selected
	selected = is_selected
	if selection_changed:
		_animate_selection()
		_animate_label()
	if visual_change: _refresh_state()
	else: queue_redraw()

# Animate only drawn geometry, never the marker's hit area or movement.
func _animate_selection() -> void:
	if _selection_tween != null:
		_selection_tween.kill()
	_selection_progress = 1.0
	if tactical and selected and Preferences.ui_motion() != 0 and is_inside_tree():
		_selection_progress = 0.0
		_selection_tween = create_tween()
		_selection_tween.tween_method(_set_selection_progress, 0.0, 1.0, SELECTION_DURATION).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	queue_redraw()


func _set_selection_progress(value: float) -> void:
	_selection_progress = value if Preferences.ui_motion() != 0 else 1.0
	queue_redraw()


# Keep the real label and its measured bounds intact; flicker glyph opacity only.
func _animate_label() -> void:
	if _label_tween != null: _label_tween.kill()
	_label_progress = 1.0
	if tactical and selected and not combat_contact and not has_meta("chart_holo") and Preferences.ui_motion() != 0 and is_inside_tree():
		_label_progress = 0.0
		_label_tween = create_tween()
		_label_tween.tween_method(_set_label_progress, 0.0, 1.0, 0.25)
	_set_label_progress(_label_progress)


func _set_label_progress(value: float) -> void:
	_label_progress = value if Preferences.ui_motion() != 0 else 1.0
	if is_instance_valid(planet_name):
		planet_name.self_modulate.a = 0.0 if _label_progress < 1.0 and selected and not combat_contact else 1.0
	queue_redraw()


func _draw_contextual_label() -> void:
	if has_meta("chart_holo"):
		if not is_instance_valid(planet_name) or not planet_name.visible or get_meta("chart_occupied", false): return
		var plate := Rect2(planet_name.position - Vector2(6, 2), planet_name.size + Vector2(12, 4))
		var opacity := planet_name.modulate.a
		var ink := Color(_chart_ink(), 0.68 * opacity)
		draw_rect(plate, Color(Color("071523").lerp(_chart_ink().darkened(0.80), 0.20), 0.38 * opacity))
		draw_line(plate.position, Vector2(plate.end.x, plate.position.y), ink, 1.0, true)
		draw_line(plate.position, plate.position + Vector2(0, 5), ink, 1.4, true)
		draw_line(plate.end - Vector2(0, 5), plate.end, ink, 1.4, true)
		return
	if not tactical or not selected or combat_contact or not is_instance_valid(planet_name) or not planet_name.visible: return
	var progress := _label_progress if Preferences.ui_motion() != 0 else 1.0
	var plate := Rect2(planet_name.position - Vector2(6, 2), planet_name.size + Vector2(12, 4))
	var name_opacity := planet_name.modulate.a
	var ink := Color(accent.lightened(0.35), 0.85 * name_opacity)
	draw_rect(plate, Color(Color("071b2ae8"), 0.91 * name_opacity))
	draw_line(plate.position, plate.position + Vector2(plate.size.x * progress, 0), ink, 1.5, true)
	draw_line(plate.end, plate.end - Vector2(plate.size.x * progress, 0), ink, 1.0, true)
	draw_line(plate.position, plate.position + Vector2(0, 6), ink, 1.5, true)
	draw_line(plate.end, plate.end - Vector2(0, 6), ink, 1.5, true)
	for y in range(4, int(plate.size.y), 5):
		draw_line(plate.position + Vector2(1, y), plate.position + Vector2(plate.size.x - 1, y), Color(ink, 0.06 * name_opacity))
	if progress >= 1.0: return
	var font := planet_name.get_theme_font("font")
	var font_size := planet_name.get_theme_font_size("font_size")
	var value := planet_name.text
	var baseline := planet_name.position.y + (planet_name.size.y - font.get_height(font_size)) * 0.5 + font.get_ascent(font_size)
	var origin := planet_name.position.x + (planet_name.size.x - font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x) * 0.5
	for i in value.length():
		var prefix := value.substr(0, i)
		var x := origin + font.get_string_size(prefix, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var settled := float(i + 1) / maxf(1.0, float(value.length())) <= progress
		var alpha := 1.0 if settled else (0.25 if (i + int(progress * 12.0)) % 3 == 0 else 0.75)
		draw_string(font, Vector2(x, baseline), value.substr(i, 1), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(StarfrontArt.priority_name_color, alpha * name_opacity))
	var spark_at := plate.position + Vector2(plate.size.x * progress, 0)
	draw_texture_rect(SELECTION_SPARK, Rect2(spark_at - Vector2(5, 5), Vector2(10, 10)), false, Color(ink, (1.0 - progress) * name_opacity))


func set_secondary(value: bool) -> void:
	if secondary==value: return
	secondary = value
	_refresh_state()

func _set_hovered(value: bool) -> void:
	if hovered == value: return
	hovered = value
	_refresh_state()

func _refresh_state() -> void:
	var foreground := accent
	if completed:
		var gray: float = accent.get_luminance()
		foreground = accent.lerp(Color(gray,gray,gray),0.8).darkened(0.25)
	var emphasis := highlighted()
	self_modulate = Color(0.82,0.82,0.82,1.0) if completed and not selected else Color.WHITE
	if completion_badge != null: completion_badge.visible = completed
	if objective_badge != null: objective_badge.visible = not objective_value.is_empty() and not completed
	for state in ["normal","hover","pressed","disabled","focus"]:
		var box: Holo.Frame = get_theme_stylebox(state)
		var bright: bool = emphasis or state in ["hover","pressed","focus"]
		var fill := Color("123845") if selected else Holo.STRATEGIC.surface_depth.lerp(foreground, 0.055)
		box.bg_color = Color(fill, 0.85 if contrast else 0.5)
		box.border_color = foreground.lightened(0.18) if bright else foreground
		box.border_color.a = 0.92 if bright else (0.24 if completed else (0.95 if combat_contact else 0.59))
		if tactical:
			box.draw_center = false
			box.border_color.a = 0.0
		if secondary and not bright: box.border_color.a *= 0.55
		if lattice_tag and warzone_importance > 0 and not selected:
			box.border_color = Color("ffe4a2") if warzone_importance == 2 else Color("d4aa66")
			box.border_color.a = 0.97 if warzone_importance == 2 else 0.82
		if selected: box.border_color = Holo.STRATEGIC.friendly
		box.border_width_top = 3 if selected or (lattice_tag and warzone_importance == 2) else (2 if bright or (lattice_tag and warzone_importance == 1) else 1)
		if tactical: box.border_color.a = 0.0
		box.shadow_color = Color(Holo.STRATEGIC.friendly, 0.15 if selected else 0.0)
		box.shadow_size = 3 if selected and not tactical else 0
		box.details = 1 if bright else 0
	begin_bulk_theme_override()
	for key in ["font_color","font_hover_color","font_pressed_color","font_focus_color","font_disabled_color"]:
		add_theme_color_override(key,foreground.lightened(0.1) if emphasis else foreground)
	end_bulk_theme_override()
	if planet_name != null:
		planet_name.add_theme_color_override("font_color", _name_ink(foreground))
		if lattice_tag:
			planet_name.visible = not planet_name.text.is_empty() and (emphasis or (lattice_show_name and not lattice_name_occluded))
		elif tactical:
			planet_name.visible = (emphasis or urgent) and not secondary
	z_index = priority()*10
	queue_redraw()


static func saturated_ink(tint: Color) -> Color:
	return Color.from_hsv(tint.h, minf(1.0, tint.s * 1.14), tint.v, tint.a)


func _chart_ink() -> Color:
	if combat_contact: return saturated_ink(accent.lightened(0.25))
	var tint: Color = CHART_HOLO_INK.get(category, Color("b4cfe0"))
	var kind: String = get_meta("chart_poi_kind", "")
	if kind == "raider_cache": tint = Color("e3ae9a")
	elif kind == "pirate_debris_field": tint = Color("c8bec3")
	elif kind == "gas_giant": tint = Color("a8cee4")
	return saturated_ink(tint.lerp(Color.WHITE, 0.05))


func _name_ink(faction_ink: Color) -> Color:
	if tactical:
		if highlighted(): return StarfrontArt.priority_name_color
		if has_meta("chart_holo"): return _chart_ink()
		if urgent: return StarfrontArt.priority_name_color
		return StarfrontArt.marker_name_color.darkened(0.18) if completed else StarfrontArt.marker_name_color
	if lattice_tag and warzone_importance == 2: return Color("ffe4a2")
	return Color.WHITE if contrast else faction_ink


func set_label(value: String, symbol: String, is_planet: bool, kind := "") -> void:
	category = "" if lattice_tag else CATEGORY.get(kind, "")
	if tactical and category.is_empty(): category = TACTICAL_CATEGORIES.get(kind, "utility")
	if has_meta("chart_holo") and kind == "gas_giant": category = "utility"
	_paths.clear()
	if not category.is_empty():
		for stroke: Array in STROKES[category]:
			var points := PackedVector2Array()
			for i in range(0, stroke.size(), 2):
				points.append(Vector2(stroke[i], stroke[i + 1]))
			_paths.append(points)
	accessibility_name = value
	text = symbol if category.is_empty() else ""
	if planet_name == null:
		planet_name = Label.new()
		planet_name.mouse_filter = MOUSE_FILTER_IGNORE
		planet_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		planet_name.add_theme_font_override("font",Holo.STRATEGIC.font)
		planet_name.add_theme_font_size_override("font_size", 14 if lattice_tag else 18)
		planet_name.add_theme_color_override("font_outline_color",Color("020611"))
		planet_name.add_theme_constant_override("outline_size",2)
		add_child(planet_name)
		completion_badge = Control.new()
		completion_badge.mouse_filter = MOUSE_FILTER_IGNORE
		completion_badge.size = Vector2(28,28)
		completion_badge.draw.connect(_draw_completion_badge)
		add_child(completion_badge)
	planet_name.text = value if is_planet or tactical else ""
	planet_name.visible = is_planet
	planet_name.add_theme_color_override("font_color", _name_ink(accent))
	var width: float = Holo.STRATEGIC.font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,18).x+24 if is_planet else 48.0
	custom_minimum_size = Vector2(44, 44) if lattice_tag else Vector2(maxf(48,width),78 if is_planet else 48)
	if tactical or compact_contact: custom_minimum_size = Vector2(48, 48)
	size = custom_minimum_size
	icon_center = Vector2(size.x*0.5,(32+size.y-4)*0.5) if is_planet and not lattice_tag and not tactical and not compact_contact else size*0.5
	completion_badge.position = Vector2(size.x-4,-8)
	if tactical:
		planet_name.add_theme_font_override("font", Type.face(Type.Heading))
		planet_name.add_theme_font_size_override("font_size", 19)
		if has_meta("chart_holo"):
			planet_name.add_theme_font_override("font", preload("res://assets/fonts/ui/chart_poi_font.tres"))
			planet_name.add_theme_font_size_override("font_size", 18)
		var extent := planet_name.get_minimum_size()
		planet_name.size = extent
		planet_name.position = Vector2((size.x - extent.x) * 0.5, -extent.y + 3)
	elif compact_contact:
		planet_name.size = planet_name.get_minimum_size()
		planet_name.position = Vector2((size.x - planet_name.size.x) * 0.5, -planet_name.size.y - 4.0)
	elif lattice_tag:
		var name_width := planet_name.get_minimum_size().x
		planet_name.position = Vector2((size.x - name_width) * 0.5, -20)
		planet_name.size = Vector2(name_width, 20)
	else:
		planet_name.position = Vector2(6,4)
		planet_name.size = Vector2(size.x-12,24)
	for state in ["normal","hover","pressed","disabled","focus"]:
		get_theme_stylebox(state).content_margin_top = 32 if is_planet and not lattice_tag and not tactical and not compact_contact else 4
	_refresh_state()


func set_lattice_name_visible(value: bool) -> void:
	if lattice_show_name == value: return
	lattice_show_name = value
	_refresh_state()



func set_lattice_name_occluded(value: bool) -> void:
	if lattice_name_occluded == value: return
	lattice_name_occluded = value
	planet_name.visible = not planet_name.text.is_empty() and (highlighted() or (lattice_show_name and not value))

func _draw() -> void:
	_draw_contextual_label()
	if get_meta("chart_occupied", false):
		# Do not reveal the underlying service before liberation.
		var ink := saturated_ink(Color("ff6978"))
		draw_circle(icon_center, 18, Color("101321dd"), true, -1.0, true)
		draw_arc(icon_center, 17, 0.0, TAU, 28, ink, 1.5, true)
		draw_line(icon_center - Vector2(6,6), icon_center + Vector2(6,6), ink, 2.0, true)
		draw_line(icon_center - Vector2(-6,6), icon_center + Vector2(-6,6), ink, 2.0, true)
		if not Rect2(Vector2.ZERO,size).has_point(anchor_point):
			draw_line(anchor_point, icon_center, Color(ink, 0.55), 1.0, true)
		return
	if not category.is_empty():
		var ink: Color = CATEGORY_INK.get(category, accent.lightened(0.26))
		if combat_contact: ink = accent
		elif has_meta("chart_holo"): ink = _chart_ink()
		elif tactical:
			var gray := ink.get_luminance()
			ink = ink.lerp(Color(gray, gray, gray), 0.40).darkened(0.12)
		if selected: ink = ink.lerp(Color.WHITE, 0.25)
		elif completed: ink = ink.lerp(Holo.STRATEGIC.muted, 0.65)
		if tactical:
			var bright := highlighted() or urgent
			var live_contact := combat_contact and not completed
			var edge_alpha := 1.0 if bright else (
				StarfrontArt.secondary_reticle_ink if live_contact else (0.28 if completed or secondary else 0.43))
			var edge := Color(ink, edge_alpha)
			draw_circle(icon_center, 19.0 if live_contact else 17.0, Color("081321ed" if live_contact else "081321aa"), true, -1.0, true)
			if live_contact:
				# Bounded red reticle, with a bright core and a dark separation
				# layer. Remains readable over pale nebulae and solar glow.
				for segment in 4:
					var start := float(segment) * TAU / 4.0 + 0.22
					draw_arc(icon_center, 18.0, start, start + 1.05, 12, Color(ink, 0.48), 1.0, true)
				ink = ink.lerp(Color.WHITE, 0.24 if bright else 0.12)
			# Ordinary chart PoIs are compact symbols. The underlying touch
			# area and dark separation disk remain; selection and threats
			# retain their existing emphasized frames.
			if has_meta("chart_holo") or not has_meta("chart_poi_title") or bright or live_contact:
				for x in [-1, 1]:
					for y in [-1, 1]:
						var corner_radius := 20.0 if live_contact else 17.0
						if selected: corner_radius += lerpf(10.0, 3.0, _selection_progress)
						var corner := icon_center + Vector2(x, y) * corner_radius
						draw_line(corner, corner - Vector2(x, 0) * 6.0, edge, 1.4 if live_contact else 1.2, true)
						draw_line(corner, corner - Vector2(0, y) * 6.0, edge, 1.4 if live_contact else 1.2, true)
			if selected:
				_draw_selection_fx(ink)
				for segment in 4:
					var angle := float(segment) * TAU / 4.0 + 0.18
					draw_arc(icon_center, 21.0, angle, angle + 1.12, 12, Color(ink, 0.65), 1.2, true)
		else:
			draw_circle(icon_center, 17.0, Color(ink, 0.12), true, -1.0, true)
		draw_set_transform(icon_center, 0.0, Vector2.ONE * (0.83 if tactical else 1.0))
		if tactical and combat_contact and not completed:
			var hull := PackedVector2Array([Vector2(0,-15),Vector2(12,10),Vector2(0,5),Vector2(-12,10),Vector2(0,-15)])
			if contact_shape == "mothership":
				hull = PackedVector2Array([Vector2(0,-16),Vector2(7,-8),Vector2(15,9),Vector2(7,6),Vector2(0,13),Vector2(-7,6),Vector2(-15,9),Vector2(-7,-8),Vector2(0,-16)])
			draw_colored_polygon(hull.slice(0,hull.size()-1), Color(ink,0.18))
			draw_polyline(hull, ink, 1.8, true)
			draw_line(Vector2(0,-8),Vector2(0,2),ink,1.3,true)
		else:
			for stroke in _paths: draw_polyline(stroke, ink, 2.8 if combat_contact and not completed else (1.7 if tactical else 2.2), true)
		draw_set_transform(Vector2.ZERO)

	if lattice_tag:
		var ring := minf(size.x, size.y) * 0.5 - 4.0
		if warzone_importance == 1:
			var strategic_tint := Color("d4aa66")
			for segment in 4:
				var start := float(segment) * TAU / 4.0 + 0.10
				draw_arc(icon_center, ring + 1.0, start, start + 0.60, 8, strategic_tint, 1.8, true)
		elif warzone_importance == 2:
			var alpha := 0.73 + 0.21 * sin(_pulse)
			draw_arc(icon_center, ring + 2.0, 0, TAU, 40, Color(Color("ffe4a2"), alpha), 2.7, true)
			if warzone_consolidation >= 0.0:
				draw_arc(icon_center, ring + 2.0, -PI / 2, -PI / 2 + TAU * warzone_consolidation,
					40, Color("fff5d5"), 3.5, true)
		if recharge_ratio >= 0.0:
			draw_arc(icon_center, ring - 4.0, 0, TAU, 24, Color("20364b"), 2.0, true)
			if recharge_ratio > 0.0:
				draw_arc(icon_center, ring - 4.0, -PI / 2, -PI / 2 + TAU * recharge_ratio, 24, Color("b4d8e6"), 2.0, true)
		if in_clash:
			draw_arc(icon_center, ring, 0, TAU, 24, Color(capture_tint, 0.5 + sin(_pulse) * 0.19), 2.0, true)
		elif capture_ratio > 0:
			draw_arc(icon_center, ring, -PI / 2, -PI / 2 + TAU * capture_ratio, 28, capture_tint, 2.5, true)
	if fleet_strength >= 0.0:
		var extent := Vector2(size.x - 16.0, 3.0)
		var origin := Vector2(8.0, size.y - 7.0)
		var cells := 6 if lattice_tag else Holo.DEFAULT.segments
		Meter.draw_cells(self, extent, 0.0, extent.x, Color("25394c"), cells, false, origin)
		Meter.draw_cells(self, extent, 0.0, extent.x * fleet_strength, accent, cells, false, origin)
	if not forecast.is_empty():
		var plate := Rect2(Vector2(1, size.y - 16), Vector2(size.x - 2, 15))
		draw_rect(plate, Color("101a28"))
		var strip := Rect2(plate.position + Vector2(2, 1), Vector2(plate.size.x - 4, 3))
		draw_rect(strip, Color("ff817c"))
		strip.size.x *= forecast.allied_share
		draw_rect(strip, Color("65dee9"))
		var eta := "~%ds" % forecast.seconds
		var font := Holo.STRATEGIC.font
		var width := font.get_string_size(eta, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
		draw_string(font, Vector2((size.x - width) * 0.5, size.y - 2), eta, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color.WHITE)
	if not Rect2(Vector2.ZERO,size).has_point(anchor_point):
		var direction := anchor_point - size * 0.5
		var ratio: float = minf(size.x * 0.5 / maxf(absf(direction.x), 0.001), size.y * 0.5 / maxf(absf(direction.y), 0.001))
		var edge := size * 0.5 + direction * ratio
		var color := _chart_ink() if has_meta("chart_holo") else accent
		color = Holo.STRATEGIC.friendly if selected else color
		color.a = 0.75 if highlighted() else (0.15 if completed else 0.34)
		draw_line(anchor_point,edge,color,1.25 if highlighted() else 1.0,true)
		draw_circle(anchor_point,1.8,color)
		if tactical:
			draw_arc(anchor_point, 8.0 if get_meta("chart_surface_site", false) else 5.0, 0.0, TAU, 24, color, 1.4 if get_meta("chart_surface_site", false) else 1.0, true)
		if selected:
			for side in 4:
				var start := float(side) * TAU / 4.0 - 0.28
				draw_arc(anchor_point, 16, start, start + 0.56, 8, Holo.STRATEGIC.friendly, 1.8, true)
	if unavailable and not completed:
		var at := Vector2(size.x-8,size.y-9)
		draw_line(at+Vector2(-2,-3),at+Vector2(-2,3),accent,1.5,true)
		draw_line(at+Vector2(2,-3),at+Vector2(2,3),accent,1.5,true)
	if selected:
		var at := Vector2(-6,icon_center.y)
		draw_colored_polygon(PackedVector2Array([at+Vector2(-8,0),at+Vector2(0,-8),at+Vector2(8,0),at+Vector2(0,8)]),Color("02151f"))
		draw_colored_polygon(PackedVector2Array([at+Vector2(-5,0),at+Vector2(0,-5),at+Vector2(5,0),at+Vector2(0,5)]),Color("b8faff"))

# One-shot texture-backed fragments; deterministic and independent of gameplay RNG.
func _draw_selection_fx(ink: Color) -> void:
	if _selection_progress >= 1.0 or Preferences.ui_motion() == 0: return
	var progress := _selection_progress
	var fade := (1.0 - progress) * 0.8
	var radius := lerpf(18.0, 34.0, progress)
	draw_arc(icon_center, radius, 0.0, TAU, 48, Color(ink, fade * 0.35), 5.0, true)
	draw_arc(icon_center, radius, 0.0, TAU, 48, Color(ink.lerp(Color.WHITE, 0.5), fade), 1.5, true)
	for i in 8:
		var angle := float(i) * TAU / 8.0 + PI / 8.0
		var point := icon_center + Vector2.from_angle(angle) * lerpf(34.0, 21.0, progress)
		var extent := Vector2.ONE * lerpf(8.0, 4.0, progress)
		draw_texture_rect(SELECTION_SPARK, Rect2(point - extent * 0.5, extent), false, Color(ink.lerp(Color.WHITE, 0.4), fade))


func _draw_completion_badge() -> void:
	# Geometry guarantees the completion check even without a platform check glyph.
	var center := Vector2(14,14)
	if tactical:
		completion_badge.draw_set_transform(Vector2(4, 3), 0.0, Vector2.ONE * 0.65)
	completion_badge.draw_circle(center,13,Color("021c17"))
	completion_badge.draw_circle(center,11,Color("167b59"))
	completion_badge.draw_arc(center,11,0,TAU,32,Color("78ffb3"),1.5,true)
	completion_badge.draw_line(center+Vector2(-6,0),center+Vector2(-1,5),Color("e6fff0"),3.0,true)
	completion_badge.draw_line(center+Vector2(-1,5),center+Vector2(7,-6),Color("e6fff0"),3.0,true)


# Effective targets expand the touch area without expanding the drawn icon.
func hit_distance(point: Vector2) -> float:
	var distance: float = INF
	if Rect2(Vector2.ZERO,size).has_point(point) or point.distance_to(icon_center) <= 36.0:
		distance = point.distance_to(icon_center)
	if point.distance_to(anchor_point) <= 36.0:
		distance = minf(distance,point.distance_to(anchor_point))
	return distance


func _has_point(point: Vector2) -> bool:
	var global: Vector2 = global_position+point
	if hit_allowed.is_valid() and not hit_allowed.call(global): return false
	if hit_distance(point) == INF: return false
	return not nearest_hit.is_valid() or nearest_hit.call(global)


func set_objective(value: String) -> void:
	if objective_badge == null:
		objective_badge = Label.new()
		objective_badge.mouse_filter = MOUSE_FILTER_IGNORE
		objective_badge.add_theme_font_override("font",preload("res://assets/fonts/emoji_ui.tres"))
		objective_badge.add_theme_font_size_override("font_size",14 if lattice_tag else 23)
		objective_badge.add_theme_color_override("font_color",Color("ffe39a"))
		objective_badge.add_theme_color_override("font_outline_color",Color("020611"))
		objective_badge.add_theme_constant_override("outline_size",4)
		objective_badge.size = Vector2(28,28)
		objective_badge.draw.connect(_draw_objective)
		add_child(objective_badge)
	objective_value = value
	objective_badge.text = "" if value == "🔒" else value
	objective_badge.queue_redraw()
	objective_badge.visible = not value.is_empty() and not completed
	objective_badge.position = Vector2(size.x-12, -9 if lattice_tag else -12)


func _draw_objective() -> void:
	if objective_value != "🔒": return
	var tint := Color("ffe39a")
	objective_badge.draw_rect(Rect2(5,12,18,14),Color("142330"))
	objective_badge.draw_rect(Rect2(5,12,18,14),tint,false,2)
	objective_badge.draw_arc(Vector2(14,12),6,PI,TAU,16,tint,2,true)
	objective_badge.draw_line(Vector2(14,17),Vector2(14,22),tint,2,true)
