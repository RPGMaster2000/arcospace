extends RefCounted

static func build(detailed := false) -> Node3D:
	var root := Node3D.new()
	root.name = "IncomingMissile"
	root.set_meta("radius", 0.48)
	_part(root, 0.13, 0.025, 0.57, -0.13, Color("e7d5bb"), 24 if detailed else 8)
	_part(root, 0.04, 0.12, 0.72, 0.46, Color(1.0, 0.42, 0.13, 0.55), 24 if detailed else 8)
	if detailed:
		_part(root, 0.132, 0.124, 0.065, 0.04, Color("9b5854"), 24)
		_part(root, 0.12, 0.12, 0.065, 0.17, Color("ffc586"), 24)
	return root

static func shot(parent: Node3D, from: Vector3, to: Vector3, destroyed: bool) -> void:
	var line := ImmediateMesh.new()
	line.surface_begin(Mesh.PRIMITIVE_LINES)
	line.surface_add_vertex(from + Vector3.UP * 0.45)
	line.surface_add_vertex(to + Vector3.UP * 0.18)
	line.surface_end()
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color("ffd697") if destroyed else Color("faac6e")
	var trace := MeshInstance3D.new()
	trace.mesh = line
	trace.material_override = material
	trace.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(trace)
	trace.get_tree().create_timer(0.28).timeout.connect(trace.queue_free)

# Chart-scale burst: no combat scene, transient lights, particles or gameplay
# callbacks. Bound to the world root so teardown removes it automatically.
static func destroy(parent: Node3D, at: Vector3) -> Node3D:
	var effect := Node3D.new()
	effect.name = "MissileInterceptionBurst"
	parent.add_child(effect)
	effect.position = at
	var pulse := SphereMesh.new()
	pulse.radius = 0.5
	pulse.height = 1.0
	pulse.radial_segments = 12
	pulse.rings = 6
	var ring := TorusMesh.new()
	ring.inner_radius = 0.46
	ring.outer_radius = 0.50
	ring.rings = 20
	ring.ring_segments = 5
	var core := _burst_part(effect, pulse, Color("ffe6ba"))
	var halo := _burst_part(effect, pulse, Color(1.0, 0.45, 0.15, 0.45))
	var wave := _burst_part(effect, ring, Color(1.0, 0.70, 0.28, 0.85))
	core.scale = Vector3.ONE * 0.24
	halo.scale = Vector3.ONE * 0.45
	wave.scale = Vector3.ONE * 0.40
	var motion := effect.create_tween().set_parallel(true)
	motion.tween_property(core, "scale", Vector3.ONE * 0.76, 0.18)
	motion.tween_property(core.material_override, "albedo_color:a", 0.0, 0.26)
	motion.tween_property(halo, "scale", Vector3.ONE * 1.60, 0.44)
	motion.tween_property(halo.material_override, "albedo_color:a", 0.0, 0.44)
	motion.tween_property(wave, "scale", Vector3.ONE * 2.35, 0.65)
	motion.tween_property(wave.material_override, "albedo_color:a", 0.0, 0.65)
	motion.chain().tween_callback(effect.queue_free)
	return effect


static func _burst_part(parent: Node3D, mesh: Mesh, tint: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = tint
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node


static func _part(root: Node3D, rear: float, front: float, length: float, at: float, tint: Color, segments := 8) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = front
	mesh.bottom_radius = rear
	mesh.height = length
	mesh.radial_segments = segments
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	if tint.a < 1.0:
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var model := MeshInstance3D.new()
	model.mesh = mesh
	model.material_override = material
	model.rotation.x = -PI * 0.5
	model.position.z = at
	model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(model)
