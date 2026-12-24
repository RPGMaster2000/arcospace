extends Node3D
## Presentation only. Control markers still own input; planet names stay on this plane.
const NameFace = preload("res://assets/fonts/ui/chart_name_font.tres")
const PoiFace = preload("res://assets/fonts/ui/chart_poi_font.tres")
const StatusFace = preload("res://assets/fonts/ui/chart_status_font.tres")
const PoiText = preload("res://scripts/presentation/star_system/chart_poi_text.gd")
const POI_KEY_BASE := -10000
const SITE_KEY_BASE := -20000
const Site = preload("res://scripts/presentation/star_system/chart_planet_site.gd")
const SITE_MARKER_RADIUS := 0.075
# Separate celestial identity from operational status, so ownership never
# overrides the name of a planet. Keep a single palette for all chart text.
const INK := Color("e1e6ed")
const GAS_GIANT_INK := Color("c6d7ef")
const STAR_INK := Color("f3dfa9")
const CLASS_INK := Color("d0b46f")
const ENEMY := Color("ff8797")
const FRIENDLY := Color("8ed8eb")
const NEUTRAL := Color("d7b987")
const ANOMALY := Color("c5a5ef")
const SECONDARY_INK := Color("a9bdcf")
const NAME_OUTLINE := 5
const STATUS_OUTLINE := 4
const FONT_SIZE := 34
const TYPE_SCALE := 0.45
const STATUS_SCALE := 0.235
# World units per reference font pixel, calibrated to the original 720-high
# fitted overview. Never recompute this value from camera zoom or window size.
const REFERENCE_WORLD_PER_PIXEL := 0.060
const POI_SCALE_FACTOR := 0.62
# The frame fits within the existing name outline reservation.
const TAG_PAD_X := float(NAME_OUTLINE)
const TAG_PAD_Y := float(NAME_OUTLINE)
const TagShader = preload("res://scripts/presentation/star_system/chart_poi_tag.gdshader")
# Only the final two logical pixels near a collision may dim. A clear
# label should never spend most of a camera gesture at low opacity.
const CLEARANCE_FADE := 2.0
# Bounds already include outline and screen padding. Keep stacked text nearly adjacent.
const SUBTITLE_GAP := 0.5
const REGIONAL_START := 1.10
const REGIONAL_END := 1.24
const CLOSE_FADE_START := 1.48
const CLOSE_FADE_END := 1.65
const ZOOM_LABELS_OFF := 0.82
const ZOOM_LABELS_ON := 0.86
const ZOOM_LABELS_FULL := 0.98
const OUTLINE := Color("07101c")
enum Detail { FAR, OVERVIEW, REGIONAL, CLOSE }
var detail := Detail.OVERVIEW
var homeworld_plane := true
const PLANE_Y := 0.18
const MAX_LABELS := 10
const MAX_LOCAL_SITES := 1

var labels: Dictionary = {}
var status_labels: Dictionary = {}
var site_markers: Dictionary = {}
var _site_subjects: Array[Dictionary] = []
var _site_mesh: SphereMesh
var _anchor_slots: Dictionary = {}
var _text_widths: Dictionary = {}
var _model_bounds: Dictionary = {}
var _statuses: Array[Dictionary] = []
var _zoom_opacity := 0.0
var _primary_opacity := 0.0
var _close_opacity := 0.0
var _regional_opacity := 0.0
var _camera_pose := Transform3D.IDENTITY
var _camera_idle := 0.0
var footprints: Array[Rect2] = []
var _reserved: Array[Rect2] = []
var _usable := Rect2()
var _tick := 0.0
var _mode := -1
var _size := Vector2.ZERO


static func zoom_name_opacity(ratio: float) -> float:
	return smoothstep(ZOOM_LABELS_ON, ZOOM_LABELS_FULL, ratio)


# Names have one zoom fade, not a second center-screen fade. Keep this helper
# independent of screen position so panning cannot dim a clear label.
static func screen_name_opacity(_at: Vector2, _dimensions: Vector2) -> float:
	return 1.0

# Edge fading belongs to the celestial subject, not a second floating
# screen label. Keep a legible floor for a partially visible planet.
static func planet_edge_opacity(at: Vector2, dimensions: Vector2) -> float:
	var edge := minf(minf(at.x, dimensions.x - at.x), minf(at.y, dimensions.y - at.y))
	var span := minf(dimensions.x, dimensions.y)
	return lerpf(0.65, 1.0, smoothstep(-0.06 * span, 0.14 * span, edge))


func update(map: Control, delta: float) -> void:
	var camera = map.camera
	var mode: int = map.settings.starfront_label_mode
	# Celestial names stay on this plane even at shallow chart angles; the
	# strategic far view still replaces all local text.
	var active: bool = mode != 2 and not map.focused and not map.introducing and not map.inspection_active \
		and not map.presentation_blocked and not map.report_suspended and map.is_visible_in_tree() \
		and camera.viewing == &"overview"
	if not active:
		detail = Detail.OVERVIEW
		if visible: hide()
		_tick = 0.0
		_camera_idle = 0.0
		_sync_homeworld(map)
		return
	var ratio: float = camera.zoom_scale / camera.chart_fitted_overview_zoom(map.settings)
	_zoom_opacity = zoom_name_opacity(ratio)
	_primary_opacity = smoothstep(ZOOM_LABELS_ON, 0.94, ratio)
	_close_opacity = smoothstep(CLOSE_FADE_START, CLOSE_FADE_END, ratio)
	_regional_opacity = smoothstep(REGIONAL_START, REGIONAL_END, ratio)
	var next := _detail_at(ratio)
	if next != detail:
		detail = next
		_tick = 0.0
	if detail == Detail.FAR:
		footprints.clear()
		hide()
		_sync_homeworld(map)
		return
	var camera_moved: bool = not _camera_pose.is_equal_approx(camera.global_transform)
	_camera_idle = 0.0 if camera_moved or map.pinching or map.dragging else _camera_idle + delta
	if _size != map.size: _anchor_slots.clear()
	_tick -= delta
	if camera_moved or not visible or _tick <= 0.0 or _mode != mode or _size != map.size:
		show()
		_tick = 0.08
		_mode = mode
		_size = map.size
		_camera_pose = camera.global_transform
		_layout(map, camera)
		_sync_homeworld(map)


# Match the fallback visibility in the same frame as the chart fade.
func _sync_homeworld(map: Control) -> void:
	if is_instance_valid(map.defense_effects): map.defense_effects._place_homeworld()


func _detail_at(ratio: float) -> Detail:
	if detail == Detail.CLOSE and ratio >= CLOSE_FADE_START or ratio >= CLOSE_FADE_END:
		return Detail.CLOSE
	if ratio <= ZOOM_LABELS_OFF or (detail == Detail.FAR and ratio <= ZOOM_LABELS_ON):
		return Detail.FAR
	if detail >= Detail.REGIONAL and ratio >= REGIONAL_START or ratio >= REGIONAL_END:
		return Detail.REGIONAL
	return Detail.OVERVIEW


func _layout(map: Control, camera: Camera3D) -> void:
	var previously_visible := {}
	for key in labels:
		previously_visible[key] = labels[key].visible
		labels[key].hide()
	for node in status_labels.values(): node.hide()
	for node in site_markers.values(): node.hide()
	_site_subjects.clear()
	_statuses.clear()
	footprints.clear()
	_reserved.clear()
	_usable = Rect2(Vector2(18, 30), map.size - Vector2(36, 68))
	var offset: Vector2 = map.global_position
	for rect: Rect2 in map.hud_regions:
		_reserved.append(Rect2(rect.position - offset, rect.size).grow(4))
	if is_instance_valid(map.defense_effects) and map.defense_effects.home_panel.is_visible_in_tree() and not _homeworld_plane_available(map):
		var panel: Rect2 = map.defense_effects.home_panel.get_global_rect()
		_reserved.append(Rect2(panel.position - offset, panel.size).grow(7))
	if map.feedback.direction_arrow.visible:
		_reserve_disc(map.feedback.direction_arrow.position, 35.0)
	for item: Dictionary in map.edge_contacts.contacts:
		_reserve_disc(item.position, 26.0)
	for marker in map.markers.values():
		if not marker.is_visible_in_tree(): continue
		var rect: Rect2 = marker.get_global_rect()
		_reserved.append(Rect2(rect.position - offset, rect.size).grow(4))
		if marker.planet_name.is_visible_in_tree():
			var name_rect: Rect2 = marker.planet_name.get_global_rect()
			_reserved.append(Rect2(name_rect.position - offset, name_rect.size).grow(4))

	var right := camera.global_basis.x
	right.y = 0
	right = right.normalized()
	var subjects: Array[Dictionary] = []
	for planet: Dictionary in map.visual_data.planets:
		var root: Node3D = map.planet_nodes.get(planet.index)
		if not is_instance_valid(root) or camera.is_position_behind(root.global_position): continue
		var center := camera.unproject_position(root.global_position)
		var body_box := _sphere_box(camera, root.global_position, float(root.get_meta("radius", planet.radius * 1.5)) * 1.035)
		var halo := root.get_node_or_null("OccupationHalo") as MeshInstance3D
		if is_instance_valid(halo) and halo.visible and halo.mesh is PlaneMesh:
			body_box = body_box.merge(_project_ring(camera, halo, halo.mesh.size.x * 0.48))
		for ring in root.find_children("*Ring*", "MeshInstance3D", true, false):
			if ring.visible and ring.mesh != null:
				body_box = body_box.merge(_project_aabb(camera, ring.global_transform, ring.get_aabb()))
		body_box = _reserve_body(body_box, center)
		if not Rect2(Vector2.ZERO, map.size).grow(36).intersects(body_box): continue
		if planet.index == 0:
			if _homeworld_plane_available(map):
				var telemetry = map.defense_effects
				var integrity: String = "%d / %d" % [roundi(telemetry.integrity_bar.value), roundi(telemetry.integrity_bar.max_value)]
				subjects.append({"key": 0, "center": center, "body_box": body_box,
					"text": "HOMEWORLD", "ink": FRIENDLY, "priority": -3,
					"subtitle": "INTEGRITY  " + integrity, "status_ink": FRIENDLY, "subtitle_opacity": 1.0, "critical": true, "primary": true, "name_opacity": planet_edge_opacity(center, map.size)})
			continue
		var selected: bool = planet.encounter >= 0 and planet.encounter == map.selected_index
		var marker: Control = map.markers.get(planet.encounter)
		# The planet is the primary object; the pre-seeded site is a purely
		# cosmetic location, never a second destination.
		if is_instance_valid(marker) and marker.visible and root.has_meta("chart_planet_site") and _close_opacity > 0.015:
			_site_subjects.append({"root": root, "radius": float(planet.radius), "body_box": body_box,
				"center": center, "site": root.get_meta("chart_planet_site")})
		var post: Dictionary = map.defense_view.get("invasion", {}).get("planets", {}).get(str(planet.encounter), {})
		var occupied: bool = not post.is_empty() and not post.get("liberated", false)
		var liberated: bool = not post.is_empty() and post.get("liberated", false)
		var text: String = str(post.get("name", planet.name)).to_upper()
		if text.is_empty(): continue
		subjects.append({"key": planet.index, "center": center, "body_box": body_box,
			"text": text,
			"ink": GAS_GIANT_INK if planet.get("type") == "gas_giant" and not occupied and not liberated else INK,
			"primary": true, "name_opacity": planet_edge_opacity(center, map.size),
			"status_ink": ENEMY if occupied else (FRIENDLY if liberated else CLASS_INK), "status_priority": occupied,
			"priority": -1 if selected else (0 if occupied or liberated else 2),
			"subtitle": "OCCUPIED" if occupied else ("LIBERATED" if liberated else PoiText.planet_subtitle(str(planet.get("type", "")))),
			"subtitle_opacity": 1.0 if selected or occupied else (_regional_opacity if planet.get("type") != "gas_giant" else maxf(_regional_opacity, _primary_opacity * 0.72))})
	for index in map.markers:
		var marker: Control = map.markers[index]
		if not marker.is_visible_in_tree() or not marker.has_meta("chart_poi_title") or map.visual_data.assignments.has(index): continue
		var model: Node3D = map.objects.get(index)
		if not is_instance_valid(model) or camera.is_position_behind(model.global_position): continue
		var title: String = str(marker.get_meta("chart_poi_title"))
		if title.is_empty(): continue
		var center := camera.unproject_position(model.global_position)
		var body_box := _sphere_box(camera, model.global_position, float(model.get_meta("radius", 0.65)))
		var static_box := _project_aabb(camera, model.global_transform, _local_bounds(model))
		if static_box.has_area(): body_box = body_box.merge(static_box)
		var ring: MeshInstance3D = map.selection_rings.get(index)
		if is_instance_valid(ring) and ring.visible:
			body_box = body_box.merge(_project_ring(camera, ring, ring.radius))
		body_box = _reserve_body(body_box, center)
		var selected: bool = index == map.selected_index
		var kind: String = str(marker.get_meta("chart_poi_kind"))
		var name_opacity := poi_name_opacity(kind, marker.completed, selected, _regional_opacity,
			_regional_opacity if _mode == 0 else _close_opacity)
		if name_opacity <= 0.001: continue
		subjects.append({"key": POI_KEY_BASE + index, "center": center, "body_box": body_box,
			"text": title.to_upper(), "ink": poi_ink(kind), "name_opacity": name_opacity,
			"status_ink": SECONDARY_INK,
			"priority": -2 if selected else (4 if marker.completed else 3),
			"subtitle": PoiText.subtitle(kind, marker.completed),
			"subtitle_opacity": 1.0 if selected else _close_opacity})
	var star: Node3D = map.objects.get(-100)
	if is_instance_valid(star) and not camera.is_position_behind(star.global_position):
		var center := camera.unproject_position(star.global_position)
		var body_box := _reserve_body(_sphere_box(camera, star.global_position, maxf(2.7, map._stellar_radius)), center)
		subjects.append({"key": -1, "center": center, "body_box": body_box, "text": str(map.visual_data.name).to_upper(),
			"ink": STAR_INK, "priority": 1, "primary": true, "name_opacity": planet_edge_opacity(center, map.size)})
	subjects.sort_custom(func(a, b): return a.priority < b.priority if a.priority != b.priority else a.key < b.key)
	# Every celestial title gets a placement attempt before any optional
	# status or PoI tag. Secondary text cannot push a planet name out.
	for subject in subjects:
		if subject.get("primary", false):
			_place(subject, camera, right, previously_visible.get(subject.key, false))
	for status in _statuses:
		_place_status(status, camera, right)
	_statuses.clear()
	for subject in subjects:
		if footprints.size() >= MAX_LABELS: break
		if not subject.get("primary", false):
			_place(subject, camera, right, previously_visible.get(subject.key, false))
	for status in _statuses:
		_place_status(status, camera, right)
	# Service sites are deliberately last in the chart's hierarchy. Allow
	# one local site even when the ordinary title budget is full, but only
	# in remaining free space. Prefer the planet being inspected near the
	# screen centre instead of filling the map with extra service labels.
	var screen_center: Vector2 = _usable.get_center()
	_site_subjects.sort_custom(func(a, b):
		var da: float = a.center.distance_squared_to(screen_center)
		var db: float = b.center.distance_squared_to(screen_center)
		return int(a.site.encounter) < int(b.site.encounter) if is_equal_approx(da, db) else da < db)
	var local_sites := 0
	for subject in _site_subjects:
		if local_sites >= MAX_LOCAL_SITES: break
		if _place_site(subject, camera, right, previously_visible): local_sites += 1


func _homeworld_plane_available(map: Control) -> bool:
	if not homeworld_plane or not is_instance_valid(map.defense_effects): return false
	var purchase: Node = map.defense_effects.home_panel.find_child("DefensiveConstruction", true, false)
	return not is_instance_valid(purchase) or not purchase.visible


func shows_homeworld() -> bool:
	var name: Label3D = labels.get(0)
	return visible and is_instance_valid(name) and name.visible and name.modulate.a > 0.015


func _reserve_disc(center: Vector2, radius: float) -> Rect2:
	var box := Rect2(center - Vector2.ONE * radius, Vector2.ONE * radius * 2.0)
	_reserved.append(box)
	return box


# Cache only the model-local static mesh box, not screen coordinates. No
# per-frame recursive traversal of station geometry. Selection/occupation
# rings are separately projected from their actual live transforms.
func _local_bounds(model: Node3D) -> AABB:
	var key := model.get_instance_id()
	if _model_bounds.has(key): return _model_bounds[key]
	var bounds := AABB()
	var valid := false
	var meshes: Array[Node] = model.find_children("*", "MeshInstance3D", true, false)
	if model is MeshInstance3D: meshes.push_front(model)
	var inverse := model.global_transform.affine_inverse()
	for mesh: MeshInstance3D in meshes:
		if mesh.mesh == null or not mesh.is_visible_in_tree(): continue
		var part: AABB = (inverse * mesh.global_transform) * mesh.get_aabb()
		if not part.has_volume() and not part.has_surface(): continue
		bounds = bounds.merge(part) if valid else part
		valid = true
	_model_bounds[key] = bounds
	return bounds


func _project_aabb(camera: Camera3D, transform: Transform3D, box: AABB) -> Rect2:
	if not box.has_surface(): return Rect2()
	var result := Rect2()
	var first := true
	for i in range(8):
		var point := transform * box.get_endpoint(i)
		if camera.is_position_behind(point): return Rect2()
		var screen := camera.unproject_position(point)
		result = Rect2(screen, Vector2.ZERO) if first else result.expand(screen)
		first = false
	return result


func _sphere_box(camera: Camera3D, center: Vector3, radius: float) -> Rect2:
	var result := Rect2(camera.unproject_position(center), Vector2.ZERO)
	for axis in [camera.global_basis.x, camera.global_basis.y]:
		for sign_value in [-1.0, 1.0]:
			result = result.expand(camera.unproject_position(center + Vector3(axis) * radius * sign_value))
	return result


func _project_ring(camera: Camera3D, ring: Node3D, radius: float) -> Rect2:
	var result := Rect2(camera.unproject_position(ring.global_position), Vector2.ZERO)
	for i in range(16):
		var angle := TAU * float(i) / 16.0
		var point := ring.to_global(Vector3(cos(angle) * radius, 0.0, sin(angle) * radius))
		if not camera.is_position_behind(point): result = result.expand(camera.unproject_position(point))
	return result


func _reserve_body(box: Rect2, center: Vector2) -> Rect2:
	var result := box.merge(Rect2(center - Vector2.ONE * 10, Vector2.ONE * 20)).grow(3)
	_reserved.append(result)
	return result


# Every role has one authored world-space size. Zoom, tilt and viewport
# affect only the natural projection and visibility, never the glyph geometry.
static func is_site_key(key: int) -> bool:
	return key <= SITE_KEY_BASE + 1000


static func label_world_pixel_size(key: int, secondary := false) -> float:
	var size_factor := 0.52 if is_site_key(key) else (POI_SCALE_FACTOR if key <= -9000 else (1.13 if key == 0 else 1.0))
	return REFERENCE_WORLD_PER_PIXEL * (STATUS_SCALE if secondary else TYPE_SCALE) * size_factor


func _plane_point(camera: Camera3D, at: Vector2) -> Variant:
	return Plane(Vector3.UP, PLANE_Y).intersects_ray(camera.project_ray_origin(at), camera.project_ray_normal(at))


func _place(s: Dictionary, camera: Camera3D, right: Vector3, was_visible: bool) -> void:
	var center: Vector2 = s.center
	var pixel_size := label_world_pixel_size(s.key)
	s["name_size"] = pixel_size
	s["status_size"] = label_world_pixel_size(s.key, true)
	var estimated := _projected_box(s.text, camera, right, center, pixel_size, false, s.key)
	if not estimated.has_area(): return
	# Place the actual outlined footprint beside its ring, not an arbitrary
	# text origin. A close label shouldn't fade just because its own planet
	# is nearby. The surrounding planets and HUD still have priority.
	var body: Rect2 = s.body_box
	var gap := 5.0 if s.key == 0 else 3.0
	var right_x := body.end.x + gap - estimated.position.x
	var left_x := body.position.x - gap - estimated.end.x
	var centered_x := center.x - estimated.get_center().x
	var below_y := body.end.y + gap - estimated.position.y
	var above_y := body.position.y - gap - estimated.end.y
	var shifts := [Vector2(right_x, -3), Vector2(left_x, -3), Vector2(right_x, 18),
		Vector2(left_x, 18), Vector2(centered_x, below_y), Vector2(centered_x, above_y),
		Vector2(right_x + 12, -24), Vector2(left_x - 12, -24)]
	var primary: bool = s.get("primary", false)
	if primary:
		# Additional bounded, world-plane placements around partly visible
		# bodies. Try the ordinary adjacent slots first.
		shifts.append_array([Vector2(right_x, -48), Vector2(left_x, -48), Vector2(right_x, 48), Vector2(left_x, 48),
			Vector2(right_x, -84), Vector2(left_x, -84), Vector2(right_x, 84), Vector2(left_x, 84),
			Vector2(centered_x + 45, above_y), Vector2(centered_x - 45, above_y),
			Vector2(centered_x + 45, below_y), Vector2(centered_x - 45, below_y)])
	var cached: int = _anchor_slots.get(s.key, -1)
	if cached >= 0 and cached < shifts.size() and _place_name(s, camera, right, center + shifts[cached]): return
	# Keep the anchor side during a gesture. If it no longer fits, hide it
	# before choosing an alternative; don't bounce between candidate slots.
	if not primary and cached >= 0 and (_camera_idle < 0.22 or was_visible): return
	# The preference changes only trial order, not cached slot identity.
	var order: Array = [1, 0, 3, 2, 4, 5, 7, 6] if s.get("site_prefer_left", false) else range(shifts.size())
	if primary and s.get("site_prefer_left", false): order.append_array(range(8, shifts.size()))
	for i in order:
		if i == cached: continue
		if _place_name(s, camera, right, center + shifts[i]):
			_anchor_slots[s.key] = i
			return


func _place_name(s: Dictionary, camera: Camera3D, right: Vector3, at: Vector2) -> bool:
	var size: float = s.name_size
	var primary: bool = s.get("primary", false)
	var box := _projected_box(s.text, camera, right, at, size, false, s.key)
	if not box.has_area(): return false
	if primary and not _usable.encloses(box) and _usable.grow(110).intersects(box):
		# Nudge the same flat label into a safe adjacent space near the edge.
		# This does not resize it or create an off-screen indicator.
		for attempt in range(2):
			var inner := _usable.grow(-3.0)
			var correction := Vector2.ZERO
			if box.position.x < inner.position.x: correction.x = inner.position.x - box.position.x
			elif box.end.x > inner.end.x: correction.x = inner.end.x - box.end.x
			if box.position.y < inner.position.y: correction.y = inner.position.y - box.position.y
			elif box.end.y > inner.end.y: correction.y = inner.end.y - box.end.y
			at += correction
			box = _projected_box(s.text, camera, right, at, size, false, s.key)
			if not box.has_area(): return false
			if inner.encloses(box): break
	var emphasis: float = _primary_opacity * float(s.get("name_opacity", 1.0)) if primary else minf(_zoom_opacity, s.get("name_opacity", 1.0))
	var alpha := emphasis * _clearance_opacity(box, Rect2(), s.body_box)
	var sub_at := at
	if s.get("subtitle_opacity", 0.0) > 0.0:
		sub_at = _subtitle_position(s.subtitle, camera, right, at, box, float(s.status_size))
	if not _paint(labels, s.key, s.text, s.ink, camera, right, at, alpha): return false
	footprints.append(box)
	_reserved.append(box)
	if s.get("subtitle_opacity", 0.0) > 0.0:
		var status := {"key": s.key, "text": s.subtitle, "ink": s.get("status_ink", SECONDARY_INK),
			"at": sub_at, "name_box": box, "body_box": s.body_box,
			"opacity": minf(alpha, emphasis * s.subtitle_opacity), "size": s.status_size}
		_statuses.append(status)
	return true


# Fit against the projected upper edge, not half the projected height. The
# latter assumes perspective is symmetric around the left-aligned text origin.
func _subtitle_position(value: String, camera: Camera3D, right: Vector3,
		at: Vector2, name_box: Rect2, size: float) -> Vector2:
	var sub_at := at
	var target_y := name_box.end.y + SUBTITLE_GAP
	for i in range(3):
		var bounds := _projected_box(value, camera, right, sub_at, size, true)
		if not bounds.has_area(): return at
		var correction := target_y - bounds.position.y
		if absf(correction) < 0.05: break
		sub_at.y += correction
	return sub_at


func _place_status(s: Dictionary, camera: Camera3D, right: Vector3) -> void:
	var at: Vector2 = s.at
	var size: float = s.size
	var box := _projected_box(s.text, camera, right, at, size, true)
	if not box.has_area() or box.position.y < s.name_box.end.y: return
	var alpha: float = s.opacity * _clearance_opacity(box, s.name_box, s.body_box)
	if _paint(status_labels, s.key, s.text, s.ink, camera, right, at, alpha, true):
		_reserved.append(box)


# Regional navigation names active services and significant phenomena first.
# Minor wrecks/ruins remain symbols until local inspection; selection always
# overrides that hierarchy while the extreme-far name cutoff stays intact.
static func poi_name_opacity(kind: String, completed: bool, selected: bool,
		regional: float, local: float) -> float:
	if selected: return 1.0
	if completed: return local
	if kind in ["trading_outpost", "fuel_depot", "mining_operation", "research_station",
			"sensor_relay", "distress_signal", "spatial_anomaly", "unstable_wormhole",
			"radiation_nebula", "quarantined_colony"]:
		return regional
	return local


static func poi_ink(kind: String) -> Color:
	if kind in ["spatial_anomaly", "unstable_wormhole", "radiation_nebula"]:
		return ANOMALY
	if kind in ["trading_outpost", "fuel_depot", "sensor_relay", "research_station", "mining_operation"]:
		return FRIENDLY
	if kind in ["raider_cache", "pirate_debris_field"]:
		return ENEMY
	return NEUTRAL


static func label_face(key: int, secondary := false) -> Font:
	return StatusFace if secondary else (PoiFace if key <= -9000 else NameFace)


func _text_width(value: String, secondary := false, subject_key := -1) -> float:
	var key := ("status:" if secondary else ("poi:" if subject_key <= -9000 else "name:")) + value
	var face: Font = label_face(subject_key, secondary)
	if not _text_widths.has(key):
		_text_widths[key] = face.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
	return float(_text_widths[key])


# Measure the real projected footprint of constant-world-size, left-aligned
# text. Perspective and tilt may change projected size, but never font geometry.
func _projected_box(value: String, camera: Camera3D, right: Vector3, at: Vector2,
		pixel_size: float, secondary := false, subject_key := -1) -> Rect2:
	var origin: Variant = _plane_point(camera, at)
	if origin == null: return Rect2()
	var face: Font = label_face(subject_key, secondary)
	var width := _text_width(value, secondary, subject_key)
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


func _clearance_opacity(box: Rect2, ignore := Rect2(), own_body := Rect2()) -> float:
	var room := minf(minf(box.position.x - _usable.position.x, box.position.y - _usable.position.y),
		minf(_usable.end.x - box.end.x, _usable.end.y - box.end.y))
	if room <= 0.0: return 0.0
	for other in _reserved:
		if other == ignore: continue
		var gap := maxf(maxf(other.position.x - box.end.x, box.position.x - other.end.x),
			maxf(other.position.y - box.end.y, box.position.y - other.end.y))
		if gap <= 0.0: return 0.0
		if other != own_body: room = minf(room, gap)
	return smoothstep(0.0, CLEARANCE_FADE, room)


func _paint(group: Dictionary, key: int, value: String, ink: Color, camera: Camera3D,
		right: Vector3, at: Vector2, alpha: float, secondary := false) -> bool:
	if alpha <= 0.015: return false
	var origin: Variant = _plane_point(camera, at)
	if origin == null: return false
	var label: Label3D = group.get(key)
	if not is_instance_valid(label):
		label = Label3D.new()
		label.font = label_face(key, secondary)
		label.font_size = FONT_SIZE
		label.pixel_size = label_world_pixel_size(key, secondary)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.outline_size = STATUS_OUTLINE if secondary else NAME_OUTLINE
		label.billboard = BaseMaterial3D.BILLBOARD_DISABLED
		label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(label)
		group[key] = label
	if label.text != value:
		label.text = value
		if key <= -9000 and not secondary and not is_site_key(key): _size_poi_tag(label)
	if key <= -9000 and not secondary and not is_site_key(key):
		var tag: MeshInstance3D = label.get_node("PoiTag")
		tag.material_override.set_shader_parameter("tint", Color(ink, alpha))
	label.modulate = Color(ink, alpha)
	label.outline_modulate = Color(OUTLINE, alpha)
	label.global_transform = Transform3D(Basis(right, -right.cross(Vector3.UP), Vector3.UP), origin)
	label.show()
	return true


# This geometry is authored in label-local world units, once per name string.
# It remains flat and fixed, fades with its text, and never owns input.
func _size_poi_tag(label: Label3D) -> void:
	var tag := label.get_node_or_null("PoiTag") as MeshInstance3D
	if tag == null:
		tag = MeshInstance3D.new()
		tag.name = "PoiTag"
		tag.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var material := ShaderMaterial.new()
		material.shader = TagShader
		material.render_priority = -2
		tag.material_override = material
		tag.mesh = QuadMesh.new()
		label.add_child(tag)
	var width := _text_width(label.text, false, POI_KEY_BASE)
	var height := PoiFace.get_height(FONT_SIZE)
	var extent := Vector2(width + 2.0 * TAG_PAD_X, height + 2.0 * TAG_PAD_Y)
	tag.mesh.size = extent * label.pixel_size
	tag.position = Vector3(width * label.pixel_size * 0.5, 0.0, -0.004)
	tag.material_override.set_shader_parameter("border_uv", Vector2.ONE * 1.25 / extent)



# The dot sits just above the actual surface (or in orbit for a gas giant).
# Its small descriptor uses the existing flat chart plane and collision
# system; if the descriptor cannot fit, the quiet dot can still identify it.
func _place_site(subject: Dictionary, camera: Camera3D, right: Vector3, previously_visible: Dictionary) -> bool:
	var surface := subject.root.get_node_or_null("Surface") as Node3D
	if surface == null: return false
	var site: Dictionary = subject.site
	var at := Site.world_point(surface, subject.radius, site)
	if camera.is_position_behind(at): return false
	var point := camera.unproject_position(at)
	var dot_box := _sphere_box(camera, at, SITE_MARKER_RADIUS).grow(2.0)
	var alpha := minf(_close_opacity, _zoom_opacity) * Site.facing_alpha(surface, site, at, camera.global_position)
	alpha *= _clearance_opacity(dot_box, subject.body_box)
	if alpha <= 0.015: return false
	var key: int = SITE_KEY_BASE + int(site.encounter)
	var ink := poi_ink(str(site.kind))
	_reserved.append(dot_box)
	_place({"key": key, "center": point, "body_box": subject.body_box,
		"text": PoiText.subtitle(str(site.kind), false), "ink": ink,
		"name_opacity": alpha * 0.82, "site_prefer_left": point.x < subject.center.x},
		camera, right, previously_visible.get(key, false))
	var dot: MeshInstance3D = site_markers.get(key)
	if not is_instance_valid(dot):
		dot = MeshInstance3D.new()
		dot.name = "PlanetSite%d" % int(site.encounter)
		if _site_mesh == null:
			_site_mesh = SphereMesh.new()
			_site_mesh.radius = SITE_MARKER_RADIUS
			_site_mesh.height = SITE_MARKER_RADIUS * 2.0
			_site_mesh.radial_segments = 8
			_site_mesh.rings = 4
		dot.mesh = _site_mesh
		dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		dot.material_override = material
		add_child(dot)
		site_markers[key] = dot
	dot.global_position = at
	dot.material_override.albedo_color = Color(ink, alpha)
	dot.show()
	return true
