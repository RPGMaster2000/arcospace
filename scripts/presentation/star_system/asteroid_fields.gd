extends RefCounted
## Stateless renderer of authoritative region records. No colliders, input nodes,
## simulation or saved mesh transforms. Android changes counts, never geometry.
const Regions = preload("res://scripts/expedition/asteroid_regions.gd")
const BELT_COUNT = 1100
const LOCAL_COUNT = 340
const ANDROID_BELT_COUNT = 440
const ANDROID_LOCAL_COUNT = 136
const EXTENDED_COUNT = 620
const ANDROID_EXTENDED_COUNT = 248
const ROCK_TEXTURE = preload("res://third_party/valley_polyhaven/rocks_ground_01_diff.jpg")
static var _shared_rock: ArrayMesh

static func build(instances: Array, mobile: bool = OS.has_feature("android"), exclusions: Array = []) -> Node3D:
	var root := Node3D.new()
	root.name = "AsteroidFields"
	var mesh := rock_mesh()
	for item in instances:
		if not item is Dictionary or item.get("type") != Regions.TYPE or not Regions.valid(item) or not Regions.valid_visual(item.get("visual")): continue
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.use_colors = true
		multimesh.mesh = mesh
		var layout: Array = sample_layout(item, mobile, exclusions)
		multimesh.instance_count = layout.size()
		for index in range(layout.size()):
			multimesh.set_instance_transform(index, layout[index].transform)
			multimesh.set_instance_color(index, layout[index].color)
		var field := MultiMeshInstance3D.new()
		field.name = item.id
		field.multimesh = multimesh
		field.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(field)
	return root


# One shared low-poly rock, using the existing sphere's triangle budget and UVs.
# Flat faces and deterministic inward dents break the rounded cereal silhouette.
# Every vertex fits inside the original unit sphere, so clearance is unchanged.
static func rock_mesh() -> ArrayMesh:
	if _shared_rock != null:
		return _shared_rock
	var source := SphereMesh.new()
	source.radius = 1.0
	source.height = 2.0
	source.radial_segments = 6
	source.rings = 3
	var arrays := source.get_mesh_arrays()
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for i in vertices.size():
		var direction := vertices[i].normalized()
		# Evaluate in object space so UV seam duplicates deform identically.
		var radius := 0.83 + 0.13 * sin(direction.dot(Vector3(4.7, 7.3, 5.1))) \
			+ 0.04 * cos(direction.dot(Vector3(-8.1, 3.2, 6.7)))
		vertices[i] = direction * clampf(radius, 0.64, 1.0)
	var material := StandardMaterial3D.new()
	material.albedo_texture = ROCK_TEXTURE
	material.vertex_color_use_as_albedo = true
	material.roughness = 1.0
	material.metallic_specular = 0.10
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(material)
	for offset in range(0, indices.size(), 3):
		var a := vertices[indices[offset]]
		var b := vertices[indices[offset + 1]]
		var c := vertices[indices[offset + 2]]
		var normal := (c - a).cross(b - a)
		if normal.length_squared() < 0.00000001:
			continue
		normal = normal.normalized()
		if normal.dot(a + b + c) < 0.0:
			normal = -normal
		for i in range(3):
			var index := indices[offset + i]
			surface.set_normal(normal)
			surface.set_uv(uvs[index])
			surface.add_vertex(vertices[index])
	# Retain shared corners only where normals/UVs match; one draw per field.
	surface.index()
	_shared_rock = surface.commit()
	return _shared_rock


# CPU layout is also testable with Godot's headless dummy rendering server.
static func sample_layout(item: Dictionary, mobile: bool, exclusions: Array = []) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(item.visual.seed)
	var belt: bool = item.region.shape == "belt"
	var base_count: int = (ANDROID_BELT_COUNT if mobile else BELT_COUNT) if belt else (ANDROID_LOCAL_COUNT if mobile else LOCAL_COUNT)
	if item.configuration.get("subtype") == "extended": base_count = ANDROID_EXTENDED_COUNT if mobile else EXTENDED_COUNT
	var density: float = clampf(float(item.visual.density), 0.5, 1.5)
	var layout: Array = []
	for index in range(roundi(base_count * density)):
		var at: Vector3 = Regions.sample(item, rng)
		var size: float = rng.randf_range(0.045, 0.125)
		var rotation := Basis.from_euler(Vector3(rng.randf_range(0, TAU), rng.randf_range(0, TAU), rng.randf_range(0, TAU)))
		var scale := Vector3(size * rng.randf_range(0.65, 1.4), size * rng.randf_range(0.55, 1.1), size * rng.randf_range(0.7, 1.3))
		var shade: float = rng.randf_range(0.7, 1.3)
		var tint: Array = item.visual.tint
		var saved_tint := Color(float(tint[0]), float(tint[1]), float(tint[2]))
		# Keep a hint of the seeded hue but avoid saturated brown. The neutral
		# stone texture, matte surface and actual system lighting supply detail.
		var stone := Color(0.62, 0.63, 0.65).lerp(saved_tint, 0.20)
		var color := Color(stone.r * shade, stone.g * shade, stone.b * shade)
		# Sphere bounds include every rotated mesh vertex. Rejection never changes
		# subsequent samples or containment, and Android retains a desktop prefix.
		if not clear_position(at, maxf(scale.x, maxf(scale.y, scale.z)), exclusions): continue
		layout.append({"transform": Transform3D(rotation.scaled_local(scale), at), "color": color})
	return layout


static func clear_position(at: Vector3, radius: float, exclusions: Array) -> bool:
	for body in exclusions:
		if at.distance_squared_to(body.position) <= pow(float(body.radius) + radius + 0.22, 2): return false
	return true
