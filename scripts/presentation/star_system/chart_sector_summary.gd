extends Node3D
## Distant strategic information on the same flat chart plane as local names.
## All values are derived from the committed snapshot (no gameplay mutation).
const VisualSystem = preload("res://scripts/presentation/star_system/visual_system.gd")
const Chart = preload("res://scripts/presentation/star_system/chart_labels.gd")
const HEADER_SIZE := 0.098
const VALUE_SIZE := 0.190
const RIM_GAP := 14.0
const GROUP_GAP := 0.18
const HEADINGS := ["HOMEWORLD", "OCCUPIED PLANETS", "HOSTILE SHIPS"]
var headers: Array[Label3D] = []
var values: Array[Label3D] = []
var footprints: Array[Rect2] = []
var rim := Rect2()
var opacity := 0.0
var _tick := 0.0
var _pose := Transform3D.IDENTITY
var _size := Vector2.ZERO
var _slots := [-1, -1, -1]


static func snapshot_values(snapshot: Dictionary, displayed_integrity: float = -1.0) -> Array:
	var max_health := maxf(1.0, float(snapshot.get("maximum_integrity", 100.0)))
	var integrity: float = float(snapshot.get("integrity", max_health)) if displayed_integrity < 0.0 else displayed_integrity
	var occupied := 0
	for post in snapshot.get("invasion", {}).get("planets", {}).values():
		if not post.get("liberated", false): occupied += 1
	var hostile := 0
	if not snapshot.get("complete", false):
		for unit in snapshot.get("units", []):
			if unit.get("status", "") == "active" and (not unit.get("mothership", false) or snapshot.get("revealed", false)):
				hostile += 1
	return [clampi(roundi(100.0 * integrity / max_health), 0, 100), occupied, hostile]


func _ready() -> void:
	for heading in HEADINGS:
		var header := _label(true)
		header.text = heading
		headers.append(header)
		values.append(_label(false))
	hide()


func _label(secondary: bool) -> Label3D:
	var text := Label3D.new()
	text.font = Chart.StatusFace if secondary else Chart.NameFace
	text.font_size = Chart.FONT_SIZE
	text.pixel_size = HEADER_SIZE if secondary else VALUE_SIZE
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	text.outline_size = Chart.STATUS_OUTLINE if secondary else Chart.NAME_OUTLINE
	text.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	text.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(text)
	return text


func shows_integrity() -> bool:
	return is_visible_in_tree() and opacity > 0.30 and footprints.size() == 3


# The existing far plane fits celestial geometry, not distant chart text.
# Include the actual extents of the accepted groups; only when visible.
func required_far_depth(camera: Camera3D) -> float:
	if not is_visible_in_tree() or footprints.size() != 3: return 0.0
	var forward := -camera.global_basis.z
	var needed := 0.0
	for i in headers.size():
		for label in [headers[i], values[i]]:
			var width: float = (label.font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.font_size).x + label.outline_size * 2.0) * label.pixel_size
			var height: float = (label.font.get_height(label.font_size) + label.outline_size * 2.0) * label.pixel_size
			var center_depth: float = forward.dot(label.global_position - camera.global_position)
			var extent: float = absf(forward.dot(label.global_basis.x)) * width + absf(forward.dot(label.global_basis.y)) * height * 0.5
			needed = maxf(needed, center_depth + extent + 2.0)
	return ceilf(needed)


func update(map: Control, delta: float) -> void:
	var camera = map.camera
	var chart = map.chart_labels
	var ratio: float = camera.zoom_scale / camera.chart_fitted_overview_zoom(map.settings)
	var active: bool = ratio < Chart.ZOOM_LABELS_ON and map.settings.starfront_label_mode != 2 		and not map.focused and not map.introducing and not map.inspection_active 		and not map.presentation_blocked and not map.report_suspended and map.is_visible_in_tree() 		and camera.viewing == &"overview" and absf(camera.global_basis.z.y) >= 0.40
	opacity = 1.0 - smoothstep(0.78, Chart.ZOOM_LABELS_ON, ratio) if active else 0.0
	if opacity <= 0.015 or not is_instance_valid(map.defense_effects) or not chart._homeworld_plane_available(map):
		hide()
		footprints.clear()
		_slots = [-1, -1, -1]
		_tick = 0.0
		return
	var numbers := snapshot_values(map.defense_view, map.defense_effects.integrity_bar.value)
	var strings := ["%d%%" % numbers[0], "%02d" % numbers[1], "%02d" % numbers[2]]
	var changed := false
	for i in values.size():
		if values[i].text != strings[i]:
			changed = true
			values[i].text = strings[i]
	var moving: bool = not _pose.is_equal_approx(camera.global_transform) or _size != map.size
	_tick -= delta
	if moving or changed or _tick <= 0.0:
		_tick = 0.08
		_pose = camera.global_transform
		_size = map.size
		if moving or not rim.has_area(): rim = _rim_bounds(map, camera, chart)
		if not _place(map, camera, chart):
			hide()
			return
	if footprints.size() != 3: return
	for i in values.size():
		var ink: Color = Chart.FRIENDLY if i == 0 or numbers[i] == 0 else Chart.ENEMY
		if i == 0 and numbers[i] < 35: ink = Chart.ENEMY
		headers[i].modulate = Color(Chart.SECONDARY_INK, opacity * 0.9)
		values[i].modulate = Color(ink, opacity)
		headers[i].outline_modulate = Color(Chart.OUTLINE, opacity)
		values[i].outline_modulate = Color(Chart.OUTLINE, opacity)
	show()


func _rim_bounds(map: Control, camera: Camera3D, chart: Node3D) -> Rect2:
	var result := Rect2()
	var first := true
	var orbits: Array = map.visual_data.planets.duplicate()
	orbits.append_array(map.visual_data.poi_orbits.values())
	for orbit in orbits:
		for i in range(24):
			var world := VisualSystem.orbit_point(orbit, TAU * float(i) / 24.0)
			if camera.is_position_behind(world): continue
			var screen := camera.unproject_position(world)
			result = Rect2(screen, Vector2.ZERO) if first else result.expand(screen)
			first = false
	for planet in map.planet_nodes.values():
		if camera.is_position_behind(planet.global_position): continue
		var body: Rect2 = chart._sphere_box(camera, planet.global_position, float(planet.get_meta("radius", 1.0)) * 1.15)
		if body.has_area(): result = body if first else result.merge(body)
		first = false
	return result.grow(RIM_GAP) if not first else Rect2()


func _place(map: Control, camera: Camera3D, chart: Node3D) -> bool:
	footprints.clear()
	if not rim.has_area(): return false
	var right := camera.global_basis.x
	right.y = 0.0
	right = right.normalized()
	var up := -right.cross(Vector3.UP)
	var safe := Rect2(Vector2(24, 32), map.size - Vector2(48, 72))
	var reserved: Array[Rect2] = []
	for rect in map.hud_regions:
		reserved.append(Rect2(rect.position - map.global_position, rect.size).grow(6))
	for marker in map.markers.values():
		if marker.is_visible_in_tree():
			var rect: Rect2 = marker.get_global_rect()
			reserved.append(Rect2(rect.position - map.global_position, rect.size).grow(5))
	for contact in map.edge_contacts.contacts:
		reserved.append(Rect2(contact.position - Vector2(25, 25), Vector2(50, 50)))
	if map.feedback.direction_arrow.visible:
		reserved.append(Rect2(map.feedback.direction_arrow.position - Vector2(32, 32), Vector2(64, 64)))
	var middle := rim.get_center()
	var left_x := (safe.position.x + rim.position.x) * 0.5
	var right_x := (safe.end.x + rim.end.x) * 0.5
	var top_y := (safe.position.y + rim.position.y) * 0.5
	var bottom_y := (safe.end.y + rim.end.y) * 0.5
	var dy: float = map.size.y * 0.135
	var dx: float = map.size.x * 0.20
	# Prefer a quiet left-side Homeworld and two right-side operational
	# readouts. Fall back to the remaining perimeter on narrower displays.
	var candidates := [
		[Vector2(left_x, middle.y), Vector2(left_x, middle.y - dy), Vector2(left_x, middle.y + dy), Vector2(right_x,middle.y),Vector2(middle.x,top_y),Vector2(middle.x,bottom_y)],
		[Vector2(right_x, middle.y - dy), Vector2(right_x, middle.y - dy * 1.65), Vector2(right_x, middle.y - dy * 0.45), Vector2(right_x, middle.y), Vector2(left_x, middle.y - dy), Vector2(middle.x - dx, top_y), Vector2(middle.x + dx, bottom_y)],
		[Vector2(right_x, middle.y + dy), Vector2(right_x, middle.y + dy * 1.6), Vector2(right_x, middle.y + dy * 0.48), Vector2(left_x, middle.y + dy), Vector2(middle.x + dx, top_y), Vector2(middle.x - dx, bottom_y)]
	]
	var basis := Basis(right, up, Vector3.UP)
	for i in values.size():
		var placed := false
		var order := range(candidates[i].size())
		if _slots[i] >= 0:
			order.erase(_slots[i])
			order.push_front(_slots[i])
		# Explore nearby orbit-adjacent slots before falling back to the
		# middle of the free perimeter. This avoids unnecessarily distant text.
		for snug in [true, false]:
			for slot in order:
				var at: Vector2 = candidates[i][slot]
				var layout := _group_layout(chart, camera, right, up, i, at)
				if layout.is_empty(): continue
				var box: Rect2 = layout.box
				if snug:
					if is_equal_approx(at.x, left_x):
						at.x += rim.position.x - 12.0 - box.end.x
					elif is_equal_approx(at.x, right_x):
						at.x += rim.end.x + 12.0 - box.position.x
					layout = _group_layout(chart, camera, right, up, i, at)
					if layout.is_empty(): continue
					box = layout.box
				if not safe.encloses(box) or box.intersects(rim) or reserved.any(func(other): return other.intersects(box)): continue
				headers[i].global_transform = Transform3D(basis, layout.header)
				values[i].global_transform = Transform3D(basis, layout.value)
				footprints.append(box)
				reserved.append(box.grow(8))
				_slots[i] = slot
				placed = true
				break
			if placed: break
		if not placed:
			_slots[i] = -1
			footprints.clear()
			return false
	return true


func _group_layout(chart: Node3D, camera: Camera3D, right: Vector3, up: Vector3, i: int, center: Vector2) -> Dictionary:
	var origin: Variant = chart._plane_point(camera, center)
	if origin == null: return {}
	var head := headers[i]
	var value := values[i]
	var head_w := head.font.get_string_size(head.text, HORIZONTAL_ALIGNMENT_LEFT, -1, head.font_size).x * head.pixel_size
	var value_w := value.font.get_string_size(value.text, HORIZONTAL_ALIGNMENT_LEFT, -1, value.font_size).x * value.pixel_size
	var head_h := head.font.get_height(head.font_size) * head.pixel_size
	var value_h := value.font.get_height(value.font_size) * value.pixel_size
	var header_at: Vector3 = origin - right * head_w * 0.5 + up * (value_h * 0.5 + GROUP_GAP * 0.5)
	var value_at: Vector3 = origin - right * value_w * 0.5 - up * (head_h * 0.5 + GROUP_GAP * 0.5)
	var a: Rect2 = chart._projected_box(head.text, camera, right, camera.unproject_position(header_at), HEADER_SIZE, true)
	var b: Rect2 = chart._projected_box(value.text, camera, right, camera.unproject_position(value_at), VALUE_SIZE)
	if not a.has_area() or not b.has_area(): return {}
	return {"box":a.merge(b), "header":header_at, "value":value_at}


