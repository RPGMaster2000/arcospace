extends RefCounted
## Small, non-authoritative presentation layer; no combat RNG, no rule changes.
const Sound = preload("res://scripts/audio/sfx.gd")
const Persistent = preload("res://scripts/combat/persistent_effects.gd")
const ALLY = Color("80e1ed")
const ENEMY = Color("ff9c8b")
const ARMOR = Color("83bfff")
const REPAIR = Color("a5f2ae")
const KEYS = ["materials", "energy", "crew", "synthesizer", "reactor", "quarters"]
const LABELS = ["M", "E", "C", "Synth", "Reactor", "Quarters"]
var host: Control
var world: Node3D
var groups: Array[Dictionary]
var map: Control
var card_scene: PackedScene
var overlay: PanelContainer
var title: Label
var result: Label
var face_mount: Control
var face: Control
var fx_root: Node3D

func setup(owner: Control, field: Node3D, formations: Array[Dictionary], map_control: Control, template: PackedScene) -> void:
	host = owner
	world = field
	groups = formations
	map = map_control
	card_scene = template
	fx_root = Node3D.new()
	world.add_child(fx_root)
	overlay = PanelContainer.new()
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.025, 0.06, 0.09, 0.96)
	style.border_color = Color("698a9d")
	style.set_border_width_all(2)
	style.set_corner_radius_all(7)
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	overlay.add_theme_stylebox_override("panel", style)
	host.add_child(overlay)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 4)
	overlay.add_child(column)
	title = Label.new()
	title.add_theme_font_size_override("font_size", 16)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(title)
	face_mount = Control.new()
	face_mount.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(face_mount)
	result = Label.new()
	result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	result.add_theme_font_size_override("font_size", 14)
	result.custom_minimum_size.x = 280
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(result)
	map.resized.connect(_layout)
	overlay.hide()

func _layout() -> void:
	if not is_instance_valid(overlay): return
	var scale_factor := clampf((map.size.y - 85.0) / 294.0, 0.32, 0.68)
	face_mount.custom_minimum_size = Vector2(198, 294) * scale_factor
	if is_instance_valid(face):
		face.scale = Vector2.ONE * scale_factor
		face.position.x = maxf(0.0, (face_mount.size.x - 198.0 * scale_factor) * 0.5)
	var bounds := map.get_global_rect()
	overlay.position = bounds.position - host.global_position + Vector2(maxf(6.0, bounds.size.x - 322.0), 6.0)
	overlay.size.x = 310

func clear() -> void:
	hide_order()
	for item in fx_root.get_children(): item.queue_free()

func show_order(card: Resource, caption: String, hidden: bool, discard: bool, color: Color) -> void:
	hide_order()
	title.text = caption
	title.add_theme_color_override("font_color", color)
	result.text = "Hidden trap" if hidden else ("Discard · reserve recovery" if discard else card.description)
	face_mount.visible = not hidden
	if not hidden:
		var view = card_scene.instantiate()
		view.use_collection_face()
		view.card_data = card
		face_mount.add_child(view)
		face = view
		face.mouse_filter = Control.MOUSE_FILTER_IGNORE
		view.disabled = true
		for child in face.find_children("*", "Control", true, false): child.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.show()
	_layout()

func support_pulse(lane: int, side: String) -> void:
	_pulse(lane, side, ALLY if side == "player" else ENEMY)

func order_result(text: String) -> void:
	result.text = text
	_layout()

func hide_order() -> void:
	if is_instance_valid(face):
		face.hide()
		face.queue_free()
	face = null
	if is_instance_valid(overlay): overlay.hide()

static func _signed(amount: int) -> String:
	return "+%d" % amount if amount > 0 else str(amount)

static func formation_delta(before: Dictionary, after: Dictionary) -> String:
	var changes := PackedStringArray()
	for key in ["hull", "shields"]:
		var delta := int(after.get(key, 0)) - int(before.get(key, 0))
		if delta != 0: changes.append(_signed(delta) + (" HP" if key == "hull" else " ARM"))
	return " · ".join(changes)

static func shared_delta(before: Dictionary, after: Dictionary) -> String:
	var changes := PackedStringArray()
	for i in KEYS.size():
		var delta := int(after.get(KEYS[i], 0)) - int(before.get(KEYS[i], 0))
		if delta != 0: changes.append(_signed(delta) + " " + LABELS[i])
	return " · ".join(changes)

static func effect_delta(before: Dictionary, after: Dictionary) -> String:
	var changes := PackedStringArray()
	var old: Dictionary = before.get(Persistent.ACTIVE, {})
	var current: Dictionary = after.get(Persistent.ACTIVE, {})
	for key in current:
		if current[key] != old.get(key, {}):
			changes.append(Persistent.describe(current[key]))
	for key in old:
		if not current.has(key): changes.append(str(old[key].get("kind", key)).replace("_", " ").capitalize() + " spent")
	return " · ".join(changes)

func shared_sounds(before: Dictionary, after: Dictionary) -> void:
	var gains := [&"materials_gain", &"energy_gain", &"crew_gain"]
	var lost := false
	var production_up := false
	var production_down := false
	for i in KEYS.size():
		var delta := int(after.get(KEYS[i], 0)) - int(before.get(KEYS[i], 0))
		if i < 3:
			if delta > 0: Sound.play(gains[i], host, 0.65)
			elif delta < 0: lost = true
		else:
			production_up = production_up or delta > 0
			production_down = production_down or delta < 0
	if lost: Sound.play(&"resource_drain", host, 0.55)
	if production_up: Sound.play(&"production_gain", host, 0.75)
	if production_down: Sound.play(&"production_loss", host, 0.75)

func _ink(color: Color) -> StandardMaterial3D:
	var ink := StandardMaterial3D.new()
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.albedo_color = color
	ink.emission_enabled = true
	ink.emission = color
	return ink

func _point(lane: int, side: String) -> Vector3:
	var group: Node3D = groups[lane][side]
	return group.position + Vector3(0, 0.65, 0)

func tracer(lane: int, side: String, orbital: bool) -> void:
	var target_side := "enemy" if side == "player" else "player"
	var finish := _point(lane, target_side)
	var start := _point(lane, side) if not orbital else finish + Vector3(-1.5 if side == "player" else 1.5, 6.0, 0)
	var direction := finish - start
	if direction.length_squared() < 0.001: return
	var shot := MeshInstance3D.new()
	var shape := BoxMesh.new()
	shape.size = Vector3(0.075, 0.075, 0.55 if orbital else 0.32)
	shot.mesh = shape
	shot.material_override = _ink(ALLY if side == "player" else ENEMY)
	fx_root.add_child(shot)
	shot.position = start
	shot.look_at_from_position(start, finish, Vector3.UP)
	var tween := shot.create_tween()
	tween.tween_property(shot, "position", finish, 0.38 if orbital else 0.5)
	tween.tween_callback(shot.queue_free)

func float_text(lane: int, side: String, text: String, color: Color, seconds := 1.6) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = 44
	label.outline_size = 10
	label.pixel_size = 0.009
	label.modulate = color
	label.outline_modulate = Color("101820")
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	fx_root.add_child(label)
	label.position = _point(lane, side) + Vector3(0, 0.85, 0)
	var tween := label.create_tween()
	tween.tween_property(label, "position:y", label.position.y + 0.8, seconds)
	tween.tween_callback(label.queue_free)

func _pulse(lane: int, side: String, color: Color) -> void:
	var ring := MeshInstance3D.new()
	var mesh := TorusMesh.new()
	mesh.inner_radius = 0.55
	mesh.outer_radius = 0.68
	mesh.rings = 16
	mesh.ring_segments = 8
	ring.mesh = mesh
	ring.material_override = _ink(color)
	fx_root.add_child(ring)
	ring.position = _point(lane, side) + Vector3(0, -0.45, 0)
	var tween := ring.create_tween()
	tween.tween_property(ring, "scale", Vector3(2.4, 1, 2.4), 0.65)
	tween.tween_callback(ring.queue_free)

func formation_effect(lane: int, side: String, before: Dictionary, after: Dictionary) -> void:
	var hp := int(after.hull) - int(before.hull)
	var armor := int(after.shields) - int(before.shields)
	var detail := formation_delta(before, after)
	if detail.is_empty(): return
	var color := REPAIR if hp > 0 else (ENEMY if hp < 0 else ARMOR)
	float_text(lane, side, detail, color)
	_pulse(lane, side, color)
	if hp < 0:
		Sound.play(&"ship_destroyed" if after.hull <= 0 else &"hull_hit", host, 0.75)
	elif hp > 0: Sound.play(&"hull_repair", host, 0.75)
	if armor < 0: Sound.play(&"shield_break" if after.shields == 0 else &"shield_hit", host, 0.65)
	elif armor > 0: Sound.play(&"shield_restore", host, 0.7)
