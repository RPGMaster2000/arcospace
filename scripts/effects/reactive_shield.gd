extends Node3D
## Localized curved patches. A small fixed pool allows consecutive hits to overlap.
const SHADER = preload("res://shaders/reactive_shield.gdshader")
const MAX_HITS := 2
static var _patch: PlaneMesh
var surface: MeshInstance3D
var patches: Array[MeshInstance3D] = []
var revisions: Array[int] = [0, 0]
var next_patch := 0


func _init() -> void:
	if _patch == null:
		_patch = PlaneMesh.new()
		_patch.subdivide_width = 8
		_patch.subdivide_depth = 8


static func intercept(surface_mesh: MeshInstance3D, origin: Vector3, aim: Vector3) -> Vector3:
	var bounds := surface_mesh.get_aabb()
	var center := bounds.get_center()
	var radii := bounds.size * 0.5
	var source := (surface_mesh.to_local(origin) - center) / radii
	var step := (surface_mesh.to_local(aim) - center) / radii - source
	var a := step.length_squared()
	var b := source.dot(step)
	var discriminant := b * b - a * (source.length_squared() - 1.0)
	if a > 0.000001 and discriminant >= 0.0:
		var t := (-b - sqrt(discriminant)) / a
		if t >= 0.0 and t <= 1.0:
			return origin.lerp(aim, t)
	# Misses, an origin inside the shell and zero-length cues use the source-facing point.
	var direction := source.normalized() if not source.is_zero_approx() else Vector3.RIGHT
	return surface_mesh.to_global(center + radii * direction)


func flash(timeline: Tween, point: Vector3, incoming: Vector3, color: Color, strength: float,
		seconds: float, compact: bool) -> void:
	var slot := next_patch
	next_patch = (next_patch + 1) % MAX_HITS
	revisions[slot] += 1
	var revision := revisions[slot]
	if slot == patches.size():
		var mesh := MeshInstance3D.new()
		mesh.name = "ShieldContact"
		mesh.mesh = _patch
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mesh.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		var material := ShaderMaterial.new()
		material.shader = SHADER
		mesh.material_override = material
		add_child(mesh)
		patches.append(mesh)
	var patch := patches[slot]
	var ink := patch.material_override as ShaderMaterial
	var bounds := surface.get_aabb()
	var radii := bounds.size * 0.5
	var contact := ((surface.to_local(point) - bounds.get_center()) / radii).normalized()
	if contact.is_zero_approx(): contact = Vector3.RIGHT
	var approach := surface.global_basis.inverse() * incoming / radii
	var tangent := approach.slide(contact).normalized()
	if tangent.is_zero_approx():
		tangent = contact.cross(Vector3.UP if absf(contact.y) < 0.9 else Vector3.RIGHT).normalized()
	ink.set_shader_parameter("surface_center", bounds.get_center())
	ink.set_shader_parameter("surface_radius", radii)
	ink.set_shader_parameter("contact", contact)
	ink.set_shader_parameter("tangent", tangent)
	ink.set_shader_parameter("bitangent", contact.cross(tangent))
	ink.set_shader_parameter("tint", color)
	ink.set_shader_parameter("extent", lerpf(0.32, 0.66, smoothstep(0.7, 2.35, strength)))
	ink.set_shader_parameter("intensity", strength * (0.72 if compact else 1.0))
	ink.set_shader_parameter("compact", compact)
	ink.set_shader_parameter("age", 0.0)
	patch.custom_aabb = bounds.grow(0.05)
	patch.transform = surface.transform
	patch.show()
	timeline.tween_method(func(age: float):
		if revision == revisions[slot]:
			patch.transform = surface.transform
			ink.set_shader_parameter("age", age), 0.0, 1.0, maxf(0.04, seconds))
	timeline.tween_callback(func():
		if revision == revisions[slot]: patch.hide())


func clear() -> void:
	for index in patches.size():
		revisions[index] += 1
		patches[index].hide()
	next_patch = 0
