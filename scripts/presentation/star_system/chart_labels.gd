extends Node3D
## Presentation only. The existing Control markers still own input and fallback.
const Face = preload("res://assets/fonts/ui/Exo2.ttf")
const INK := Color("c5dded")
const ENEMY := Color("efa09e")
const FRIENDLY := Color("98d5ee")
const FONT_SIZE := 34
const TYPE_SCALE := 0.53
const CLOSE_SCALE := 0.61
enum Detail { FAR, MID, CLOSE }
var detail := Detail.MID
const PLANE_Y := 0.18
const MAX_LABELS := 10

var labels: Dictionary = {}
var replaced: Array[Node] = []
var footprints: Array[Rect2] = []
var _reserved: Array[Rect2] = []
var _usable := Rect2()
var _tick := 0.0
var _mode := -1
var _size := Vector2.ZERO


func update(map: Control, delta: float) -> void:
	var camera = map.camera
	var mode: int = map.settings.starfront_label_mode
	# At shallow angles keep the normal screen-facing labels. They also remain
	# the fallback whenever a planet has no safe chart slot.
	var active: bool = mode != 2 and not map.focused and not map.introducing and not map.inspection_active \
		and not map.presentation_blocked and not map.report_suspended and map.is_visible_in_tree() \
		and camera.viewing == &"overview" and absf(camera.global_basis.z.y) >= 0.40
	if not active:
		detail = Detail.MID
		if visible: hide()
		_tick = 0.0
		return
	var ratio: float = camera.zoom_scale / camera.fitted_overview_zoom(map.settings)
	var next := _detail_at(ratio, mode)
	if next != detail:
		detail = next
		_tick = 0.0
	_tick -= delta
	if not visible or _tick <= 0.0 or _mode != mode or _size != map.size:
		show()
		_tick = 0.08
		_mode = mode
		_size = map.size
		_layout(map, camera)
	# The original renderer recomputes label visibility on every frame.
	for original in replaced:
		if is_instance_valid(original): original.hide()


func _detail_at(ratio: float, mode: int) -> Detail:
	if detail == Detail.CLOSE and ratio >= 1.48 or ratio >= 1.65:
		return Detail.CLOSE
	if mode == 1 and (ratio <= 0.82 or detail == Detail.FAR and ratio < 0.88):
		return Detail.FAR
	return Detail.MID


func _layout(map: Control, camera: Camera3D) -> void:
	for node in labels.values(): node.hide()
	replaced.clear()
	footprints.clear()
	_reserved.clear()
	_usable = Rect2(Vector2(18, 30), map.size - Vector2(36, 68))
	var offset: Vector2 = map.global_position
	for rect: Rect2 in map.hud_regions:
		_reserved.append(Rect2(rect.position - offset, rect.size).grow(4))
	if is_instance_valid(map.defense_effects) and map.defense_effects.home_panel.is_visible_in_tree():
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
		var limb := camera.unproject_position(root.global_position + right * float(planet.radius) * 1.65)
		var radius := maxf(10.0, center.distance_to(limb))
		_reserve_disc(center, radius + 4)
		if planet.index == 0: continue # Homeworld already has a permanent readout.
		var selected: bool = planet.encounter >= 0 and planet.encounter == map.selected_index
		if detail == Detail.FAR and not selected: continue
		var old := root.get_node_or_null("OverviewName") as Label3D
		var marker: Control = map.markers.get(planet.encounter)
		var post: Dictionary = map.defense_view.get("invasion", {}).get("planets", {}).get(str(planet.encounter), {})
		var occupied: bool = not post.is_empty() and not post.get("liberated", false)
		var liberated: bool = not post.is_empty() and post.get("liberated", false)
		if not occupied and not liberated and not (is_instance_valid(marker) and marker.visible) \
				and not (is_instance_valid(old) and old.visible): continue
		var text: String = str(post.get("name", planet.name)).to_upper()
		if text.is_empty(): continue
		subjects.append({"key": planet.index, "center": center, "radius": radius,
			"text": ("!  " if occupied else ("+  " if liberated else "")) + text,
			"ink": ENEMY if occupied else (FRIENDLY if liberated else INK),
			"priority": -1 if selected else (0 if occupied or liberated else 2),
			"subtitle": ("OCCUPIED" if occupied else ("LIBERATED" if liberated else "PLANET"))
				if detail == Detail.CLOSE or selected else "",
			"marker": marker, "old": old})
	var star: Node3D = map.objects.get(-100)
	if detail != Detail.FAR and is_instance_valid(star) and not camera.is_position_behind(star.global_position):
		var center := camera.unproject_position(star.global_position)
		var limb := camera.unproject_position(star.global_position + right * 2.7)
		var radius := maxf(30.0, center.distance_to(limb))
		_reserve_disc(center, radius)
		subjects.append({"key": -1, "center": center, "radius": radius, "text": str(map.visual_data.name).to_upper(),
			"ink": Color("ecd7aa"), "priority": 1, "marker": null, "old": null})
	subjects.sort_custom(func(a, b): return a.priority < b.priority if a.priority != b.priority else a.key < b.key)
	for subject in subjects:
		if footprints.size() >= MAX_LABELS: break
		_place(subject, camera, right)


func _reserve_disc(center: Vector2, radius: float) -> void:
	_reserved.append(Rect2(center - Vector2.ONE * radius, Vector2.ONE * radius * 2.0))


func _place(s: Dictionary, camera: Camera3D, right: Vector3) -> void:
	var line2: String = s.get("subtitle", "")
	if not line2.is_empty() and _place_text(s, camera, right, s.text + "\n" + line2, true):
		return
	_place_text(s, camera, right, s.text, false)


func _place_text(s: Dictionary, camera: Camera3D, right: Vector3, value: String, two_lines: bool) -> bool:
	var scale := CLOSE_SCALE if detail == Detail.CLOSE else TYPE_SCALE
	var width := 42.0
	for line in value.split("\n"):
		width = maxf(width, Face.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x * scale)
	var center: Vector2 = s.center
	var r: float = s.radius + 12.0
	var plane := Plane(Vector3.UP, PLANE_Y)
	for shift: Vector2 in [Vector2(r, -3), Vector2(-r - width, -3), Vector2(r, 18),
			Vector2(-r - width, 18), Vector2(-width * 0.5, r + 4), Vector2(-width * 0.5, -r - 9),
			Vector2(r + 16, -24), Vector2(-r - width - 16, -24)]:
		var at := center + shift
		var box := Rect2(at - Vector2(3, 17 if two_lines else 10), Vector2(width + 8, 35 if two_lines else 24))
		if not _usable.encloses(box) or _reserved.any(func(rect): return rect.intersects(box)): continue
		var origin: Variant = plane.intersects_ray(camera.project_ray_origin(at), camera.project_ray_normal(at))
		var next := at + Vector2(10, 0)
		var neighbor: Variant = plane.intersects_ray(camera.project_ray_origin(next), camera.project_ray_normal(next))
		if origin == null or neighbor == null: continue
		var label: Label3D = labels.get(s.key)
		if not is_instance_valid(label):
			label = Label3D.new()
			label.font = Face
			label.font_size = FONT_SIZE
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			label.outline_size = 8
			label.outline_modulate = Color("07101c")
			label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(label)
			labels[s.key] = label
		label.text = value
		label.modulate = s.ink
		label.pixel_size = origin.distance_to(neighbor) / 10.0 * scale
		label.global_transform = Transform3D(Basis(right, -right.cross(Vector3.UP), Vector3.UP), origin)
		label.show()
		footprints.append(box)
		_reserved.append(box)
		if is_instance_valid(s.old): replaced.append(s.old)
		if is_instance_valid(s.marker) and is_instance_valid(s.marker.planet_name): replaced.append(s.marker.planet_name)
		return true
	return false
