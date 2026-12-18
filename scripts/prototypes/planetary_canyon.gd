extends MeshInstance3D
## Bounded, visual-only LiteTerrain audition. The combat floor and roads stay flat.
const Sampler = preload("res://third_party/liteterrain/terrain_gen.gd")
const Biomes = preload("res://third_party/liteterrain/terrain_biomes.gd")
const SEED := 57031
const SIDE := 97
const STEP := 2.5
const HALF := STEP * (SIDE - 1) * 0.5
const FLOOR := -0.07


func build() -> void:
	var gen := Sampler.new()
	var biomes := Biomes.new()
	biomes.desert_on = false
	biomes.salt_on = false
	biomes.mountains_on = false
	biomes.canyon_threshold = 0.23
	biomes.canyon_scale = 105.0
	biomes.mask_offset = Biomes.offset_for_seed(SEED)
	gen.gen_seed = SEED
	gen.apply_params({"scale": 92.0, "power": 2.0, "amplitude": 38.0, "mountains": 0.4,
		"canyon": true, "riser": 0.27, "gorge": 65.0, "width": 0.32})
	gen.begin_sampling(biomes)
	var heights := gen.sample_grid(-HALF, -HALF, SIDE, STEP)
	gen.free()
	var vertices := PackedVector3Array()
	var colors := PackedColorArray()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	vertices.resize(SIDE * SIDE)
	normals.resize(SIDE * SIDE)
	colors.resize(SIDE * SIDE)
	for z in SIDE:
		for x in SIDE:
			var i := z * SIDE + x
			var wx := x * STEP - HALF
			var wz := z * STEP - HALF
			# Outside the authored 58×44 slab, fade into a stepped horseshoe.
			var edge := maxf(absf(wx) - 30.0, absf(wz) - 23.0)
			var blend := smoothstep(0.0, 25.0, edge)
			var far_wall := smoothstep(20.0, 63.0, -wz)
			var relief := clampf(heights[i] * 0.65, 0.0, 14.0)
			var y := FLOOR + blend * (relief + far_wall * 13.0 + 1.0)
			vertices[i] = Vector3(wx, y, wz)
			var bands := 0.5 + 0.5 * sin(y * 1.8 + wx * 0.041)
			var earth := Color("a95738").lerp(Color("d38655"), bands)
			colors[i] = Color("ae7953").lerp(earth, blend).darkened(far_wall * 0.13)
			if x < SIDE - 1 and z < SIDE - 1:
				indices.append_array(PackedInt32Array([i, i + 1, i + SIDE, i + 1, i + SIDE + 1, i + SIDE]))
	for z in SIDE:
		for x in SIDE:
			var dx := vertices[z * SIDE + mini(x + 1, SIDE - 1)] - vertices[z * SIDE + maxi(x - 1, 0)]
			var dz := vertices[mini(z + 1, SIDE - 1) * SIDE + x] - vertices[maxi(z - 1, 0) * SIDE + x]
			normals[z * SIDE + x] = dz.cross(dx).normalized()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var surface := ArrayMesh.new()
	surface.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh = surface
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 1.0
	material_override = material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
