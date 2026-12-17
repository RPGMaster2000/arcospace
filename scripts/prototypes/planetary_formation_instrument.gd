extends Node3D
## Presentation-only instrument: real meshes and fixed angled text in world space.
const TRAP_KEY := "armed_trap"
const ARMOR_INK := Color("77b9ff")
const TRAP_INK := Color("ba82ff")
const SEGMENTS := 6
var health: Label3D
var armor: Label3D
var designation: Label3D
var plaque: Node3D
var health_segments: Array[MeshInstance3D] = []
var armor_segments: Array[MeshInstance3D] = []
var trap_card: Node3D
var trap_caption: Label3D
var ink := Color.WHITE
var _revealing := false
var _armed := false
var _present := false
var _reveal_tween: Tween
var _flash: Tween
var _last_hull := -1
var _last_armor := -1


func configure(tint: Color) -> void:
	ink = tint
	position = Vector3(0, 1.55, 0)
	# Tilt a physical plaque toward the tactical camera; never billboard.
	rotation_degrees.x = -38.0
	plaque = Node3D.new()
	plaque.scale = Vector3.ONE * 1.35
	add_child(plaque)
	_box(plaque, Vector3.ZERO, Vector3(2.18, 0.98, 0.10), Color("101b2c"))
	_box(plaque, Vector3(-1.04, 0, 0.065), Vector3(0.055, 0.86, 0.05), ink)
	_label(plaque, "HP", Vector3(-0.74, 0.27, 0.07), ink, 24)
	_label(plaque, "ARM", Vector3(-0.74, -0.22, 0.07), ARMOR_INK, 22)
	health = _label(plaque, "36", Vector3(0.78, 0.27, 0.07), Color.WHITE, 28)
	armor = _label(plaque, "8", Vector3(0.78, -0.22, 0.07), Color.WHITE, 28)
	designation = _label(plaque, "", Vector3(0, 0.66, 0.07), ink, 25)
	for i in range(SEGMENTS):
		var x := -0.40 + float(i) * 0.175
		health_segments.append(_box(plaque, Vector3(x, 0.27, 0.083), Vector3(0.145, 0.14, 0.065), ink))
		armor_segments.append(_box(plaque, Vector3(x, -0.22, 0.083), Vector3(0.145, 0.14, 0.065), ARMOR_INK))
	trap_card = Node3D.new()
	add_child(trap_card)
	trap_card.position = Vector3(0, 1.48, 0)
	_box(trap_card, Vector3.ZERO, Vector3(0.76, 1.06, 0.10), Color("422263"))
	_box(trap_card, Vector3(0, 0, 0.06), Vector3(0.64, 0.93, 0.035), Color("211335"))
	_box(trap_card, Vector3(0, 0.40, 0.09), Vector3(0.48, 0.035, 0.025), TRAP_INK)
	_box(trap_card, Vector3(0, -0.40, 0.09), Vector3(0.48, 0.035, 0.025), TRAP_INK)
	var diamond := _box(trap_card, Vector3(0, 0, 0.09), Vector3(0.30, 0.30, 0.04), TRAP_INK)
	diamond.rotation.z = PI / 4.0
	trap_caption = _label(trap_card, "TRAP", Vector3(0, -0.22, 0.13), Color.WHITE, 20)
	trap_card.hide()


func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	return material


func _box(parent: Node3D, at: Vector3, dimensions: Vector3, color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var shape := BoxMesh.new()
	shape.size = dimensions
	node.mesh = shape
	node.material_override = _material(color)
	node.position = at
	parent.add_child(node)
	return node


func _label(parent: Node3D, value: String, at: Vector3, color: Color, font_size: int) -> Label3D:
	var label := Label3D.new()
	label.text = value
	label.font_size = font_size
	label.pixel_size = 0.009
	label.modulate = color
	label.outline_size = 5
	label.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	label.double_sided = false
	label.position = at
	parent.add_child(label)
	return label


func orient(camera: Camera3D) -> void:
	# Two fixed faces, selected only when orbiting behind the instrument.
	# The plaque retains its own physical depth, tilt and perspective.
	var direction := camera.global_position - global_position
	if direction.z > 0.35: rotation_degrees.y = 0.0
	elif direction.z < -0.35: rotation_degrees.y = 180.0


func _fill(bars: Array[MeshInstance3D], value: float, color: Color) -> void:
	for i in bars.size():
		var material := bars[i].material_override as StandardMaterial3D
		material.albedo_color = color if value * bars.size() > float(i) else Color("293747")


func sync(formation: Dictionary, present: bool, active: bool, animate: bool) -> void:
	_present = present
	visible = present or _revealing
	plaque.visible = present
	_armed = present and active and formation.has(TRAP_KEY)
	trap_card.visible = _armed or _revealing
	if not _revealing: trap_caption.text = "TRAP"
	if not present: return
	var hp := int(formation.hull)
	var protection := int(formation.shields)
	health.text = str(hp)
	armor.text = str(protection)
	designation.text = str(formation.get("designation", ""))
	_fill(health_segments, float(hp) / maxf(1.0, formation.hull_capacity), ink)
	var capacity := float(formation.get("armor_capacity", maxf(8.0, protection)))
	_fill(armor_segments, float(protection) / maxf(1.0, capacity), ARMOR_INK)
	if animate and _last_hull >= 0 and (_last_hull != hp or _last_armor != protection):
		if _flash != null and _flash.is_valid(): _flash.kill()
		health.modulate = Color("ffac98") if hp < _last_hull else Color("c2ffdb")
		armor.modulate = Color("a6d9ff")
		_flash = create_tween().set_parallel(true)
		_flash.tween_property(health, "modulate", Color.WHITE, 0.65)
		_flash.tween_property(armor, "modulate", Color.WHITE, 0.65)
	_last_hull = hp
	_last_armor = protection


func reveal_trap(caption: String) -> void:
	if _reveal_tween != null and _reveal_tween.is_valid(): _reveal_tween.kill()
	_revealing = true
	show()
	trap_card.show()
	trap_caption.text = caption
	trap_caption.font_size = 17
	trap_card.rotation.y = 0.0
	_reveal_tween = create_tween()
	_reveal_tween.tween_property(trap_card, "rotation:y", TAU, 0.55)
	_reveal_tween.tween_interval(0.9)
	_reveal_tween.tween_callback(func():
		_revealing = false
		trap_card.visible = _armed
		trap_caption.text = "TRAP"
		trap_caption.font_size = 20
		visible = _present)


func reset_feedback() -> void:
	if _reveal_tween != null and _reveal_tween.is_valid(): _reveal_tween.kill()
	if _flash != null and _flash.is_valid(): _flash.kill()
	_revealing = false
	trap_card.rotation.y = 0.0
	trap_caption.font_size = 20
	health.modulate = Color.WHITE
	armor.modulate = Color.WHITE
	_last_hull = -1
	_last_armor = -1
