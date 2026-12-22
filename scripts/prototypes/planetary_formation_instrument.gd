extends Node3D
## Presentation-only instrument: real meshes and fixed angled text in world space.
const TRAP_KEY := "armed_trap"
const ARMOR_INK := Color("77b9ff")
const TRAP_INK := Color("ba82ff")
var health: Label3D
var armor: Label3D
var designation: Label3D
var plaque: Node3D
var health_fill: MeshInstance3D
var armor_fill: MeshInstance3D
const BAR_WIDTH := 1.65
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
	# Minimal physical bars, no tiny tilted number boards. Exact numbers live
	# in the fixed-pixel HUD while these bars locate formations in the scene.
	_box(plaque, Vector3(0, 0.14, 0), Vector3(BAR_WIDTH, 0.15, 0.045), Color("101b2c"))
	_box(plaque, Vector3(0, -0.07, 0), Vector3(BAR_WIDTH, 0.10, 0.045), Color("101b2c"))
	health_fill = _box(plaque, Vector3(0, 0.14, 0.03), Vector3(BAR_WIDTH, 0.11, 0.045), ink)
	armor_fill = _box(plaque, Vector3(0, -0.07, 0.03), Vector3(BAR_WIDTH, 0.075, 0.045), ARMOR_INK)
	# Retain accessible authoritative text values for instrument state/feedback,
	# but do not draw tiny redundant labels over the battlefield.
	health = _label(plaque, "36", Vector3.ZERO, Color.WHITE, 40)
	armor = _label(plaque, "8", Vector3.ZERO, Color.WHITE, 36)
	designation = _label(plaque, "", Vector3.ZERO, ink, 25)
	health.hide()
	armor.hide()
	designation.hide()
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
	# The plaque retains its own physical depth, tilt and perspective.
	var direction := camera.global_position - global_position
	if direction.z > 0.35: rotation_degrees.y = 0.0
	elif direction.z < -0.35: rotation_degrees.y = 180.0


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
	_set_bar(health_fill, hp, int(formation.get("hull_capacity", hp)))
	_set_bar(armor_fill, protection, int(formation.get("armor_capacity", 8)))
	if animate and _last_hull >= 0 and (_last_hull != hp or _last_armor != protection):
		if _flash != null and _flash.is_valid(): _flash.kill()
		var hp_material := health_fill.material_override as StandardMaterial3D
		var armor_material := armor_fill.material_override as StandardMaterial3D
		hp_material.albedo_color = Color("ffac98") if hp < _last_hull else Color("c2ffdb")
		armor_material.albedo_color = Color("a6d9ff")
		_flash = create_tween().set_parallel(true)
		_flash.tween_property(hp_material, "albedo_color", ink, 0.65)
		_flash.tween_property(armor_material, "albedo_color", ARMOR_INK, 0.65)
	_last_hull = hp
	_last_armor = protection


func _set_bar(fill: MeshInstance3D, value: int, maximum: int) -> void:
	var fraction := clampf(float(value) / maxf(1.0, float(maximum)), 0.0, 1.0)
	fill.visible = fraction > 0.0
	fill.scale.x = maxf(0.001, fraction)
	fill.position.x = -BAR_WIDTH * (1.0 - fraction) * 0.5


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
	(health_fill.material_override as StandardMaterial3D).albedo_color = ink
	(armor_fill.material_override as StandardMaterial3D).albedo_color = ARMOR_INK
	_last_hull = -1
	_last_armor = -1
