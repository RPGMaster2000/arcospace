extends Node3D
## Physical trap reveal and authoritative values for screen-space formation readouts.
const TRAP_KEY := "armed_trap"
const TRAP_INK := Color("ba82ff")
var durability_values: Dictionary = {}
var designation := ""
var trap_card: Node3D
var trap_caption: Label3D
var _revealing := false
var _armed := false
var _present := false
var _reveal_tween: Tween


func configure(_tint: Color) -> void:
	position = Vector3(0, 2.15, 0)
	# Tilt the physical trap card toward the tactical camera; never billboard.
	rotation_degrees.x = -38.0
	trap_card = Node3D.new()
	add_child(trap_card)
	trap_card.position = Vector3(0, 1.0, 0)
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
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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
	# The trap card retains its own physical depth, tilt and perspective.
	var direction := camera.global_position - global_position
	if direction.z > 0.35: rotation_degrees.y = 0.0
	elif direction.z < -0.35: rotation_degrees.y = 180.0


func sync(formation: Dictionary, present: bool, active: bool, _animate: bool) -> void:
	_present = present
	visible = present or _revealing
	_armed = present and active and formation.has(TRAP_KEY)
	trap_card.visible = _armed or _revealing
	if not _revealing: trap_caption.text = "TRAP"
	durability_values = {"hull": int(formation.hull), "hull_capacity": int(formation.get("hull_capacity", formation.hull)), "shields": int(formation.shields)}
	designation = str(formation.get("designation", ""))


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
	_revealing = false
	trap_card.rotation.y = 0.0
	trap_caption.font_size = 20
	durability_values.clear()
