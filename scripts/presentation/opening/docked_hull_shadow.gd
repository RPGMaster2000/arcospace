extends RefCounted
## Parked hulls have fixed transforms and a berth-local service key. Project
## the actual hull triangles once, soften the silhouette, then apply it only
## onto existing deck surfaces. No dynamic light, extra viewport or shadowmap.
const SIZE := Vector2i(96, 144)
const DECK := Rect2(-4.35, -7.05, 8.7, 12.7)
const KEY := Vector3(2.4, 7.5, 4.0)
const ACTIVE_ALPHA := 0.58
const INACTIVE_ALPHA := 0.28
static var _cache: Dictionary = {}
static var _receiver: ArrayMesh


static func mount(bay: Node3D, model: Node3D) -> MeshInstance3D:
	var key: String = model.scene_file_path
	if not _cache.has(key):
		_cache[key] = _bake(bay, model)
	var baked: Dictionary = _cache[key]
	var shadow := MeshInstance3D.new()
	shadow.name = "DockedHullShadow"
	if _receiver == null: _receiver = _build_receiver()
	shadow.mesh = _receiver
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(0.015, 0.021, 0.035, INACTIVE_ALPHA)
	material.albedo_texture = baked.texture
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	shadow.material_override = material
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shadow.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	shadow.set_meta("shadow_mask", baked.image)
	bay.add_child(shadow)
	return shadow


static func set_alpha(shadow: MeshInstance3D, alpha: float) -> void:
	var material := shadow.material_override as StandardMaterial3D
	material.albedo_color.a = alpha
	shadow.visible = alpha > 0.005


static func _project(point: Vector3, y: float) -> Vector2:
	# Berth-local point-light projection; the key's height is above every hull.
	var t := (KEY.y - y) / maxf(KEY.y - point.y, 0.6)
	var hit := KEY + (point - KEY) * t
	return (Vector2(hit.x, hit.z) - DECK.position) / DECK.size * Vector2(SIZE) - Vector2.ONE * 0.5


static func _stamp(mask: PackedByteArray, a: Vector2, b: Vector2, c: Vector2) -> void:
	var u := b - a
	var v := c - a
	var area := u.cross(v)
	if absf(area) < 0.0001: return
	var min_at := a.min(b).min(c).floor()
	var max_at := a.max(b).max(c).ceil()
	for y in range(maxi(0, int(min_at.y)), mini(SIZE.y - 1, int(max_at.y)) + 1):
		for x in range(maxi(0, int(min_at.x)), mini(SIZE.x - 1, int(max_at.x)) + 1):
			if mask[y * SIZE.x + x] == 255: continue
			var at := Vector2(x, y) - a
			var w1 := at.cross(v) / area
			var w2 := u.cross(at) / area
			if w1 >= -0.01 and w2 >= -0.01 and w1 + w2 <= 1.01:
				mask[y * SIZE.x + x] = 255


static func _triangle_surfaces(mesh: ArrayMesh) -> bool:
	for i in mesh.get_surface_count():
		if mesh.surface_get_primitive_type(i) != Mesh.PRIMITIVE_TRIANGLES: return false
	return true


static func _stamp_faces(mask: PackedByteArray, local: Transform3D, faces: PackedVector3Array) -> void:
	for i in range(0, faces.size() - 2, 3):
		_stamp(mask, _project(local * faces[i], -0.15),
			_project(local * faces[i + 1], -0.15), _project(local * faces[i + 2], -0.15))


static func _bake(bay: Node3D, model: Node3D) -> Dictionary:
	var mask := PackedByteArray()
	mask.resize(SIZE.x * SIZE.y)
	var inverse := bay.global_transform.affine_inverse()
	for part: MeshInstance3D in model.hull_meshes():
		if part.mesh == null or not part.visible: continue
		var local := inverse * part.global_transform
		# Imported hulls reuse indexed vertices across many triangles. Project
		# each vertex once per surface and discard the scratch array immediately.
		var mesh := part.mesh as ArrayMesh
		if mesh != null and _triangle_surfaces(mesh):
			for surface in mesh.get_surface_count():
				var data := mesh.surface_get_arrays(surface)
				var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
				if data[Mesh.ARRAY_INDEX] == null or data[Mesh.ARRAY_INDEX].is_empty():
					_stamp_faces(mask, local, vertices)
					continue
				var indices: PackedInt32Array = data[Mesh.ARRAY_INDEX]
				var projected := PackedVector2Array()
				projected.resize(vertices.size())
				for i in vertices.size():
					projected[i] = _project(local * vertices[i], -0.15)
				for i in range(0, indices.size() - 2, 3):
					_stamp(mask, projected[indices[i]], projected[indices[i+1]], projected[indices[i+2]])
		else:
			_stamp_faces(mask, local, part.mesh.get_faces())
	# Two separable weighted passes supply a very small penumbra; sampling
	# remains linear, not hard binary pixels. A single RGBA mask per hull.
	var horizontal := PackedByteArray()
	horizontal.resize(mask.size())
	for y in SIZE.y:
		for x in SIZE.x:
			var i := y * SIZE.x + x
			horizontal[i] = roundi((mask[y * SIZE.x + maxi(0, x-1)] + mask[i]*2.0
				+ mask[y * SIZE.x + mini(SIZE.x-1, x+1)]) / 4.0)
	var bytes := PackedByteArray()
	bytes.resize(mask.size() * 4)
	bytes.fill(255)
	for y in SIZE.y:
		for x in SIZE.x:
			var i := y * SIZE.x + x
			var alpha := roundi((horizontal[maxi(0, y-1) * SIZE.x + x] + horizontal[i]*2.0
				+ horizontal[mini(SIZE.y-1, y+1) * SIZE.x + x]) / 4.0)
			bytes[i*4 + 3] = alpha
	var image := Image.create_from_data(SIZE.x, SIZE.y, false, Image.FORMAT_RGBA8, bytes)
	return {"image": image, "texture": ImageTexture.create_from_image(image)}


static func _build_receiver() -> ArrayMesh:
	# These two quads sit 0.008 above the actual top of the main deck and
	# raised central plate. The raised opaque plate hides the lower quad.
	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for surface in [[DECK, -0.217], [Rect2(-2.95, -5.0, 5.9, 10.0), -0.072]]:
		var rect: Rect2 = surface[0]
		var y: float = surface[1]
		var start := vertices.size()
		for p in [rect.position, Vector2(rect.position.x, rect.end.y),
				rect.end, Vector2(rect.end.x, rect.position.y)]:
			vertices.append(Vector3(p.x, y, p.y))
			uvs.append((p - DECK.position) / DECK.size)
			normals.append(Vector3.UP)
		for index in [0, 1, 2, 0, 2, 3]: indices.append(start + index)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
