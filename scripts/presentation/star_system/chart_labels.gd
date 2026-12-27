extends Node3D
## Presentation only. Control markers still own input; planet names stay on this plane.
const NameFace = preload("res://assets/fonts/ui/chart_name_font.tres")
const PoiFace = preload("res://assets/fonts/ui/chart_poi_font.tres")
const StatusFace = preload("res://assets/fonts/ui/chart_status_font.tres")
const PoiText = preload("res://scripts/presentation/star_system/chart_poi_text.gd")
const Site = preload("res://scripts/presentation/star_system/chart_planet_site.gd")
const Names = preload("res://scripts/presentation/star_system/astronomical_names.gd")
# Separate celestial identity from operational status, so ownership never
# overrides the name of a planet. Keep a single palette for all chart text.
const INK := Color("e1e6ed")
const GAS_GIANT_INK := Color("c6d7ef")
const CLASS_INK := Color("c4cbd7")
const ENEMY := Color("ff8797")
const FRIENDLY := Color("8ed8eb")
const SECONDARY_INK := Color("a9bdcf")
const NAME_OUTLINE := 5
const STATUS_OUTLINE := 4
const FONT_SIZE := 34
const TYPE_SCALE := 0.64
const STATUS_SCALE := 0.40
# World units per reference font pixel, calibrated to the original 720-high
# fitted overview. Never recompute this value from camera zoom or window size.
const REFERENCE_WORLD_PER_PIXEL := 0.060
const CELESTIAL_LABEL_SCALE := 0.70
const CLOSE_FADE_START := 1.48
const CLOSE_FADE_END := 1.65
const ZOOM_LABELS_ON := 0.82
const ZOOM_LABELS_FULL := 0.98
const POI_NAMES_ON := 1.48
const POI_NAMES_FULL := 1.78
const OUTLINE := Color("07101c")
enum Detail { FAR, MIDDLE, CLOSE }
var detail := Detail.MIDDLE
var homeworld_plane := true
const PLANE_Y := 0.18

# The two celestial lines share one geometric family, but the subtitle has
# a lighter weight and smaller authored size. Sector summary stays untouched.
var planet_name_face: Font = _celestial_face(0.55, 0)
var planet_subtitle_face: Font = _celestial_face(0.15, 0)
var labels: Dictionary = {}
var status_labels: Dictionary = {}
var _zoom_opacity := 0.0
var _close_opacity := 0.0
var footprints: Array[Rect2] = []
# Per-chart lifetime. A new system creates a fresh chart, so identity,
# typography and orbital clearance never outlive their seeded bodies.
var _captions: Dictionary = {}
var _integrity := -1
var _integrity_text := ""


static func _celestial_face(embolden: float, tracking: int) -> FontVariation:
	var face := FontVariation.new()
	face.base_font = StatusFace.base_font
	face.variation_embolden = embolden
	face.spacing_glyph = tracking
	return face


# Service and occupied worlds use a stable slot among planetary encounters;
# optional scenery takes subsequent slots. This is the same order used when
# committing new invasion names, independent of orbit phase or occupation.
static func name_planets(data: Dictionary, seed_value: int, number: int, invasion: Dictionary) -> void:
	var posts: Dictionary = invasion.get("planets", {})
	# Historical saves retain the existing chart and persisted names. No
	# save schema change or rewriting of committed invasion data is needed.
	for key in posts:
		if posts[key].name == "%s %s" % [data.name, key]:
			number_planets(data)
			return
	var names := Names.planet_names(seed_value, number)
	var worlds: Array = data.planets.filter(func(p): return int(p.index) != 0)
	worlds.sort_custom(func(a, b):
		if a.encounter >= 0 and b.encounter >= 0: return int(a.encounter) < int(b.encounter)
		if a.encounter >= 0 or b.encounter >= 0: return a.encounter >= 0
		return int(a.index) < int(b.index))
	for i in worlds.size():
		var post: Dictionary = posts.get(str(worlds[i].encounter), {})
		worlds[i].name = str(post.get("name", names[i]))


# Legacy numbering remains solely for existing sectors whose invasion
# ledger already contains the historical system-name + encounter index.
static func number_planets(data: Dictionary) -> void:
	var worlds: Array = data.planets.filter(func(p): return int(p.index) != 0)
	worlds.sort_custom(func(a, b):
		return int(a.index) < int(b.index) if is_equal_approx(float(a.distance), float(b.distance)) else float(a.distance) < float(b.distance))
	for i in worlds.size():
		worlds[i].name = "%s %s" % [str(data.name).to_upper(), roman_number(i + 1)]


static func roman_number(value: int) -> String:
	var symbols := [[1000,"M"],[900,"CM"],[500,"D"],[400,"CD"],[100,"C"],[90,"XC"],[50,"L"],[40,"XL"],[10,"X"],[9,"IX"],[5,"V"],[4,"IV"],[1,"I"]]
	var result := ""
	for pair in symbols:
		while value >= int(pair[0]):
			result += str(pair[1])
			value -= int(pair[0])
	return result


static func zoom_name_opacity(ratio: float) -> float:
	return soft_fade(ZOOM_LABELS_ON, ZOOM_LABELS_FULL, ratio)


# Names have one zoom fade, not a second center-screen fade. Keep this helper
# independent of screen position so panning cannot dim a clear label.
static func poi_name_opacity(ratio: float) -> float:
	return soft_fade(POI_NAMES_ON, POI_NAMES_FULL, ratio)


static func screen_name_opacity(_at: Vector2, _dimensions: Vector2) -> float:
	return 1.0


# Planet opacity is intentionally independent of screen position.
static func planet_edge_opacity(_at: Vector2, _dimensions: Vector2) -> float:
	return 1.0


# Quintic ease has zero velocity and acceleration at both ends.
static func soft_fade(low: float, high: float, value: float) -> float:
	var t := clampf((value - low) / (high - low), 0.0, 1.0)
	return t * t * t * (t * (t * 6.0 - 15.0) + 10.0)


static func holo_edge_opacity(at: Vector2, dimensions: Vector2) -> float:
	var uv := at / dimensions.max(Vector2.ONE)
	var edge := minf(minf(uv.x, 1.0 - uv.x), minf(uv.y, 1.0 - uv.y))
	return soft_fade(0.0, 0.10, edge)


func update(map: Control, _delta: float) -> void:
	var camera = map.camera
	var active: bool = map.settings.starfront_label_mode != 2 and not map.focused and not map.introducing \
		and not map.inspection_active and not map.presentation_blocked and not map.report_suspended \
		and map.is_visible_in_tree() and camera.viewing == &"overview"
	var ratio: float = camera.zoom_scale / camera.chart_fitted_overview_zoom(map.settings)
	_zoom_opacity = zoom_name_opacity(ratio)
	_close_opacity = soft_fade(CLOSE_FADE_START, CLOSE_FADE_END, ratio)
	detail = Detail.FAR if ratio <= ZOOM_LABELS_ON else (Detail.CLOSE if ratio >= CLOSE_FADE_END else Detail.MIDDLE)
	if not active or _zoom_opacity <= 0.001:
		hide()
		footprints.clear()
		_sync_homeworld(map)
		return
	show()
	footprints.clear()
	for planet: Dictionary in map.visual_data.planets:
		var body: Node3D = map.planet_nodes.get(planet.index)
		if not is_instance_valid(body): continue
		var caption: Dictionary = _captions.get(planet.index, {})
		if caption.is_empty():
			var post: Dictionary = map.defense_view.get("invasion", {}).get("planets", {}).get(str(planet.encounter), {})
			var title: String = "HOMEWORLD" if planet.index == 0 else str(planet.name).to_upper()
			var tint := FRIENDLY if planet.index == 0 else (GAS_GIANT_INK if planet.type == "gas_giant" else INK)
			var radius: float = body.get_meta("radius", planet.radius * 1.5)
			# The body envelope is authored once; the occupation halo is
			# reserved even after liberation. Camera motion cannot move text.
			var gap := radius * (2.20 if not post.is_empty() else 1.12) + 0.21
			for ring in body.find_children("*Ring*", "MeshInstance3D", true, false):
				if ring.mesh != null:
					var bounds: AABB = (body.global_transform.affine_inverse() * ring.global_transform) * ring.get_aabb()
					gap = maxf(gap, maxf(absf(bounds.position.x), absf(bounds.end.x)) + 0.24)
			caption = {"gap": gap, "title": title, "ink": tint, "subtitle": PoiText.planet_subtitle(str(planet.type)),
				"secondary": tint.lerp(CLASS_INK, 0.65).darkened(0.13)}
			_captions[planet.index] = caption
		var at := Vector3(body.global_position.x + caption.gap, PLANE_Y, body.global_position.z)
		_fixed_label(labels, planet.index, caption.title, caption.ink, at, _zoom_opacity * 0.85)
		var subtitle: String = caption.subtitle
		var detail_alpha := _close_opacity
		var subtitle_tint: Color = caption.secondary
		if planet.index == 0:
			var maximum := maxf(1.0, float(map.defense_view.get("maximum_integrity", 100.0)))
			var integrity := float(map.defense_view.get("integrity", maximum))
			if is_instance_valid(map.defense_effects):
				integrity = map.defense_effects.integrity_bar.value
			var percent := clampi(roundi(100.0 * integrity / maximum), 0, 100)
			if _integrity != percent:
				_integrity = percent
				_integrity_text = "INTEGRITY %d%%" % percent
			subtitle = _integrity_text
			subtitle_tint = ENEMY if percent < 35 else FRIENDLY
			detail_alpha = 1.0
		_fixed_label(status_labels, planet.index, subtitle, subtitle_tint, at + Vector3(0,0,1.37 * CELESTIAL_LABEL_SCALE), _zoom_opacity * detail_alpha * 0.85, true)
	# The system/star name already appears in the persistent upper-left HUD.
	# Avoid repeating it across the brightest central object.
	# No screen-space collision allocator: the actual map anchors are stable.
	_sync_homeworld(map)


func _fixed_label_box(camera: Camera3D, label: Label3D) -> Rect2:
	var width := label.font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.font_size).x
	var height := label.font.get_height(label.font_size)
	var padding := float(label.outline_size)
	var first := true
	var box := Rect2()
	for x in [-padding, width + padding]:
		for y in [-height * 0.5 - padding, height * 0.5 + padding]:
			var p := label.global_transform * (Vector3(float(x), float(y), 0.0) * label.pixel_size)
			if camera.is_position_behind(p): return Rect2()
			var point := camera.unproject_position(p)
			box = Rect2(point, Vector2.ZERO) if first else box.expand(point)
			first = false
	return box.grow(2.0)


func _fixed_label(group: Dictionary, key: int, value: String, ink: Color, at: Vector3, alpha: float, secondary := false) -> void:
	var label: Label3D = group.get(key)
	if not is_instance_valid(label):
		label = Label3D.new()
		label.font = planet_subtitle_face if secondary else planet_name_face
		label.font_size = FONT_SIZE
		label.pixel_size = label_world_pixel_size(key, secondary)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.outline_size = STATUS_OUTLINE if secondary else NAME_OUTLINE
		label.billboard = BaseMaterial3D.BILLBOARD_DISABLED
		label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(label)
		group[key] = label
	var current_face: Font = planet_subtitle_face if secondary else planet_name_face
	if label.font != current_face: label.font = current_face
	if label.text != value: label.text = value
	var color := Color(ink, alpha)
	var outline := Color(OUTLINE, alpha)
	var pose := Transform3D(Basis(Vector3.RIGHT, Vector3.FORWARD, Vector3.UP), at)
	if label.modulate != color: label.modulate = color
	if label.outline_modulate != outline: label.outline_modulate = outline
	if label.global_transform != pose: label.global_transform = pose
	if label.visible != (alpha > 0.001): label.visible = alpha > 0.001


func _sync_homeworld(map: Control) -> void:
	if is_instance_valid(map.defense_effects): map.defense_effects._place_homeworld()


func _homeworld_plane_available(map: Control) -> bool:
	if not homeworld_plane or not is_instance_valid(map.defense_effects): return false
	var purchase: Node = map.defense_effects.home_panel.find_child("DefensiveConstruction", true, false)
	return not is_instance_valid(purchase) or not purchase.visible


func shows_homeworld() -> bool:
	var name: Label3D = labels.get(0)
	return visible and is_instance_valid(name) and name.visible and name.modulate.a > 0.015


func _sphere_box(camera: Camera3D, center: Vector3, radius: float) -> Rect2:
	var result := Rect2(camera.unproject_position(center), Vector2.ZERO)
	for axis in [camera.global_basis.x, camera.global_basis.y]:
		for sign_value in [-1.0, 1.0]:
			result = result.expand(camera.unproject_position(center + Vector3(axis) * radius * sign_value))
	return result


# Role-specific world sizes never change in response to camera or screen.
static func label_world_pixel_size(key: int, secondary := false) -> float:
	return REFERENCE_WORLD_PER_PIXEL * CELESTIAL_LABEL_SCALE * (STATUS_SCALE if secondary else TYPE_SCALE) * (1.13 if key == 0 else 1.0)


func _plane_point(camera: Camera3D, at: Vector2) -> Variant:
	return Plane(Vector3.UP, PLANE_Y).intersects_ray(camera.project_ray_origin(at), camera.project_ray_normal(at))


func _projected_box(value: String, camera: Camera3D, right: Vector3, at: Vector2,
		pixel_size: float, secondary := false, _subject_key := -1) -> Rect2:
	var origin: Variant = _plane_point(camera, at)
	if origin == null: return Rect2()
	var face: Font = StatusFace if secondary else NameFace
	var width := face.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
	var height := face.get_height(FONT_SIZE)
	var vertical := -right.cross(Vector3.UP)
	var rect := Rect2()
	var first := true
	# Outline and a two-pixel screen margin are part of overlap reservation.
	var padding := float(STATUS_OUTLINE if secondary else NAME_OUTLINE)
	for x in [-padding, width + padding]:
		for y in [-height * 0.5 - padding, height * 0.5 + padding]:
			var p: Vector3 = Vector3(origin) + right * float(x) * pixel_size + vertical * float(y) * pixel_size
			if camera.is_position_behind(p): return Rect2()
			var screen := camera.unproject_position(p)
			rect = Rect2(screen, Vector2.ZERO) if first else rect.expand(screen)
			first = false
	return rect.grow(2.0)
