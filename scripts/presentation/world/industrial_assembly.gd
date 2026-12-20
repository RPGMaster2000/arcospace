extends RefCounted
## Batches repeated decorative parts by mesh and material. Local transforms
## stay with the mounting node, including moving doors and docking machinery.

static var _unit_box := BoxMesh.new()
static var _scene_parts: Dictionary = {}
var _groups: Dictionary = {}


func box(at: Vector3, extent: Vector3, material: Material, rotation := Vector3.ZERO) -> void:
	_add(_unit_box, material, Transform3D(Basis.from_euler(rotation).scaled_local(extent), at))


func between(start: Vector3, end: Vector3, width: float, depth: float, material: Material) -> void:
	var axis := end - start
	if axis.is_zero_approx(): return
	var frame := Basis(Quaternion(Vector3.UP, axis.normalized()))
	_add(_unit_box, material, Transform3D(frame.scaled_local(Vector3(width, axis.length(), depth)), (start + end) * 0.5))


func kit(scene: PackedScene, placement: Transform3D, material: Material = null) -> void:
	if not _scene_parts.has(scene):
		var model := scene.instantiate() as Node3D
		var parts: Array[Dictionary] = []
		_collect(model, Transform3D.IDENTITY, parts)
		model.free()
		_scene_parts[scene] = parts
	for part: Dictionary in _scene_parts[scene]:
		_add(part.mesh, material if material != null else part.material, placement * part.pose)


static func _collect(node: Node3D, prior: Transform3D, parts: Array[Dictionary]) -> void:
	var pose := prior * node.transform
	if node is MeshInstance3D and node.mesh != null and node.mesh.get_surface_count() == 1:
		parts.append({"mesh": node.mesh, "material": node.get_active_material(0), "pose": pose})
	for child in node.get_children():
		if child is Node3D: _collect(child, pose, parts)


func _add(mesh: Mesh, material: Material, pose: Transform3D) -> void:
	var key := [mesh, material]
	if not _groups.has(key): _groups[key] = []
	_groups[key].append(pose)


func mount(parent: Node3D, title: String, shadows := false, retain_poses := false) -> Node3D:
	var assembly := Node3D.new()
	assembly.name = title
	parent.add_child(assembly)
	for key: Array in _groups:
		var transforms: Array = _groups[key]
		if transforms.size() == 1:
			var part := MeshInstance3D.new()
			part.mesh = key[0]
			part.material_override = key[1]
			part.cast_shadow = int(shadows)
			part.transform = transforms[0]
			assembly.add_child(part)
			continue
		var instances := MultiMesh.new()
		instances.transform_format = MultiMesh.TRANSFORM_3D
		instances.mesh = key[0]
		instances.instance_count = transforms.size()
		for i in transforms.size():
			instances.set_instance_transform(i, transforms[i])
		var batch := MultiMeshInstance3D.new()
		batch.multimesh = instances
		# Headless rendering discards GPU instance transforms. Keep CPU
		# poses only for callers that verify physical clearance.
		if retain_poses: batch.set_meta("assembly_poses", transforms)
		batch.material_override = key[1]
		batch.cast_shadow = int(shadows)
		assembly.add_child(batch)
	return assembly
