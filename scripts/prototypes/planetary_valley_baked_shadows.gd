extends RefCounted
## Low-cost static, seed-local shadow approximation. At scene construction,
## sweep a height map of terrain and visible static mesh bounds along the sun.
## No secondary viewport, light, shadow-map pass or per-frame rebake.
const SIDE := 385
const HALF := 84.0
const SPACING := HALF * 2.0 / float(SIDE - 1)
const DARKNESS := 0.52
static var _contact_mesh: PlaneMesh

# The height map is in local terrain coordinates. March away from the sun one
# major-axis row at a time; interpolate the two upstream columns. Their
# propagated horizon already includes all earlier terrain and proxy casters.
static func sweep(ground: PackedFloat32Array, blockers: PackedFloat32Array,
		side: int, spacing: float, toward_sun: Vector3) -> PackedFloat32Array:
	var result := PackedFloat32Array()
	result.resize(side * side)
	if ground.size() != result.size() or blockers.size() != result.size():
		return result
	var along := Vector2(toward_sun.x, toward_sun.z)
	var major_x := absf(along.x) >= absf(along.y)
	var major := along.x if major_x else along.y
	var minor := along.y if major_x else along.x
	if absf(major) < 0.0001:
		for i in result.size():
			result[i] = smoothstep(0.08, 0.62, blockers[i] - ground[i])
		return result
	var direction := 1 if major > 0 else -1
	var offset := minor / absf(major)
	var rise := maxf(toward_sun.y, 0.05) * spacing / absf(major)
	var horizon := PackedFloat32Array()
	horizon.resize(side * side)
	for row in side:
		var u := side - 1 - row if direction > 0 else row
		var prev := u + direction
		for v in side:
			var idx := v * side + u if major_x else u * side + v
			var h := blockers[idx]
			if prev >= 0 and prev < side:
				var p := float(v) + offset
				var low := floori(p)
				var high := low + 1
				var alpha := p - float(low)
				if low >= 0 and low < side and high >= 0 and high < side:
					var ai := low * side + prev if major_x else prev * side + low
					var bi := high * side + prev if major_x else prev * side + high
					h = maxf(h, lerpf(horizon[ai], horizon[bi], alpha) - rise)
				elif low >= 0 and low < side:
					var ai := low * side + prev if major_x else prev * side + low
					h = maxf(h, horizon[ai] - rise)
				elif high >= 0 and high < side:
					var bi := high * side + prev if major_x else prev * side + high
					h = maxf(h, horizon[bi] - rise)
			horizon[idx] = h
			result[idx] = smoothstep(0.08, 0.62, h - ground[idx])
	return result


static func soften(mask: PackedFloat32Array, side: int, center_weight:=2.0) -> PackedFloat32Array:
	var horizontal := PackedFloat32Array()
	var result := PackedFloat32Array()
	horizontal.resize(mask.size())
	result.resize(mask.size())
	for z in side:
		for x in side:
			var i := z * side + x
			horizontal[i] = (mask[z * side + maxi(0, x - 1)] + center_weight * mask[i] + mask[z * side + mini(side - 1, x + 1)]) / (center_weight+2.0)
	for z in side:
		for x in side:
			var i := z * side + x
			result[i] = (horizontal[maxi(0, z - 1) * side + x] + center_weight * horizontal[i] + horizontal[mini(side - 1, z + 1) * side + x]) / (center_weight+2.0)
	return result


# Opaque architecture uses conservative bounding boxes; organic canopies and
# rock contacts taper outward, rather than casting giant rectangular silhouettes.
static func stamp(blockers: PackedFloat32Array, ground: PackedFloat32Array,
		box: AABB, organic: bool, side := SIDE, spacing := SPACING, half := HALF, max_relief := INF) -> void:
	var center := box.get_center()
	var extent := Vector2(maxf(box.size.x * 0.5, spacing * 0.5), maxf(box.size.z * 0.5, spacing * 0.5))
	var at := Vector2(center.x, center.z)
	var low := ((at - extent + Vector2.ONE * half) / spacing).floor()
	var high := ((at + extent + Vector2.ONE * half) / spacing).ceil()
	for z in range(maxi(0, int(low.y)), mini(side - 1, int(high.y)) + 1):
		for x in range(maxi(0, int(low.x)), mini(side - 1, int(high.x)) + 1):
			var i := z * side + x
			var p := Vector2(float(x) * spacing - half, float(z) * spacing - half)
			var local := (p - at) / extent
			var edge := local.length() if organic else maxf(absf(local.x), absf(local.y))
			if edge > 1.15:
				continue
			var top := box.end.y
			if organic:
				top = lerpf(maxf(box.position.y, ground[i]), top, 1.0 - 0.55 * clampf(edge, 0.0, 1.0))
			blockers[i] = maxf(blockers[i], minf(top,ground[i]+max_relief))


static func _stamp_batch(field: Node3D, node: MultiMeshInstance3D, organic: bool,
		blockers: PackedFloat32Array, ground: PackedFloat32Array) -> int:
	var batch := node.multimesh
	if batch == null or batch.mesh == null or not node.visible:
		return 0
	var count := batch.instance_count if batch.visible_instance_count < 0 else batch.visible_instance_count
	var poses: Array = node.get_meta("grounding_transforms", [])
	var local := field.global_transform.affine_inverse() * node.global_transform
	for i in count:
		var placement: Transform3D = poses[i] if i < poses.size() else batch.get_instance_transform(i)
		# Embedded rock faces already share the terrain relief. Their wide
		# AABBs must not cast a long black stripe down the whole cliff.
		var relief := 1.65 if str(node.name).begins_with("GeologyOutcrop") else INF
		stamp(blockers, ground, (local * placement) * batch.mesh.get_aabb(), organic,SIDE,SPACING,HALF,relief)
	return count


# Checkpoint and roadside structures are siblings of the valley field, not
# TerminalBases children. Include their visible opaque mesh bounds once; only
# this static battlefield subtree is supplied (never moving formations).
# Rasterize actual projected faces of roadside installations instead of
# enclosing boxes, which otherwise turn open gates/fences into large blobs.
# One-time CPU work; same single sampled R8 mask.
static func _collect_faces(node: MeshInstance3D, local: Transform3D, faces: Array) -> void:
	for surface in node.mesh.get_surface_count():
		var arrays:=node.mesh.surface_get_arrays(surface)
		if arrays.is_empty():continue
		var verts:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
		var ids:PackedInt32Array=arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
		faces.append([verts, ids, local])


static func _stamp_mesh(node: MeshInstance3D, local: Transform3D, blockers: PackedFloat32Array, ground: PackedFloat32Array) -> void:
	var faces := []
	_collect_faces(node, local, faces)
	_stamp_faces(faces, blockers, ground)


static func _stamp_faces(faces: Array, blockers: PackedFloat32Array, ground: PackedFloat32Array) -> void:
	for face in faces:
		var verts: PackedVector3Array = face[0]
		var ids: PackedInt32Array = face[1]
		var local: Transform3D = face[2]
		var world:=PackedVector3Array()
		world.resize(verts.size())
		for k in verts.size():world[k]=local*verts[k]
		var count:=ids.size() if not ids.is_empty() else world.size()
		for i in range(0,count-2,3):
			var a:=world[ids[i] if not ids.is_empty() else i]
			var b:=world[ids[i+1] if not ids.is_empty() else i+1]
			var c:=world[ids[i+2] if not ids.is_empty() else i+2]
			var p:=Vector2(a.x,a.z);var q:=Vector2(b.x,b.z);var r:=Vector2(c.x,c.z)
			var u:=q-p;var v:=r-p;var area:=u.cross(v)
			if absf(area)<.00001:continue
			var lo:=((p.min(q).min(r)+Vector2.ONE*HALF)/SPACING).floor()
			var hi:=((p.max(q).max(r)+Vector2.ONE*HALF)/SPACING).ceil()
			for z in range(maxi(0,int(lo.y)),mini(SIDE-1,int(hi.y))+1):
				for x in range(maxi(0,int(lo.x)),mini(SIDE-1,int(hi.x))+1):
					var at:=Vector2(float(x)*SPACING-HALF,float(z)*SPACING-HALF)-p
					var w1:=at.cross(v)/area;var w2:=u.cross(at)/area
					if w1<-.015 or w2<-.015 or w1+w2>1.015:continue
					var cell:=z*SIDE+x
					var top:=a.y+(b.y-a.y)*w1+(c.y-a.y)*w2
					blockers[cell]=maxf(blockers[cell],minf(top,ground[cell]+1.30))

static func _collect_static_scene(field: Node3D, scenery: Node3D, faces: Array) -> int:
	var count:=0
	if scenery==null: return count
	for child in scenery.get_children():
		if child==field:continue
		var parts:=child.find_children("*","MeshInstance3D",true,false)
		if child is MeshInstance3D:parts.append(child)
		for part in parts:
			var node:=part as MeshInstance3D
			if node.mesh==null or not node.is_visible_in_tree():continue
			var mat:=node.get_active_material(0) if node.mesh.get_surface_count()>0 else null
			if mat is BaseMaterial3D and mat.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED:continue
			var local:=field.global_transform.affine_inverse()*node.global_transform
			var box:AABB=local*node.mesh.get_aabb()
			# Ignore thin road markings, and cap proxy height on open arches or
			# destroyable checkpoint structures: a modest contact/cast shadow
			# remains plausible when their permanent pad and wreck are visible.
			if box.size.y<.14:continue
			_collect_faces(node, local, faces)
			count+=1
	return count

# Only numeric buffers cross the worker boundary. Collect actual mesh bounds
# on the main thread between sampling the terrain and sweeping the horizon.
static func _resample(field: Object, output: Dictionary) -> void:
	var ground := PackedFloat32Array()
	ground.resize(SIDE * SIDE)
	for z in SIDE:
		for x in SIDE:
			ground[z * SIDE + x] = field.height_at(float(x) * SPACING - HALF, float(z) * SPACING - HALF)
	output.ground = ground


static func _visibility(ground: PackedFloat32Array, blockers: PackedFloat32Array, toward: Vector3, output: Dictionary) -> void:
	_stamp_faces(output.faces, blockers, ground)
	output.faces.clear()
	var mask := soften(sweep(ground, blockers, SIDE, SPACING, toward), SIDE, 4.0)
	var bytes := PackedByteArray()
	bytes.resize(mask.size())
	var shaded := 0
	for i in mask.size():
		bytes[i] = clampi(roundi(mask[i] * 255.0), 0, 255)
		if bytes[i] > 16:
			shaded += 1
	output.mask = mask
	output.bytes = bytes
	output.shaded = shaded


static func bake(field: Node3D, sun: DirectionalLight3D, scenery: Node3D=null) -> Dictionary:
	var output := {}
	_resample(field, output)
	_casters(field, sun, scenery, output)
	_visibility(output.ground, output.blockers, output.toward, output)
	for road in field.road_meshes: _shade_road(field, road, output.mask)
	return _apply(field, output)


static func bake_covered(field: Node3D, sun: DirectionalLight3D, scenery: Node3D, budget) -> Dictionary:
	var output := {}
	if not await budget.compute(_resample.bind(field.field, output)): return {}
	_casters(field, sun, scenery, output)
	if not await budget.compute(_visibility.bind(output.ground, output.blockers, output.toward, output)): return {}
	for road in field.road_meshes:
		_shade_road(field, road, output.mask)
		if not await budget.step(): return {}
	return _apply(field, output)


static func _casters(field: Node3D, sun: DirectionalLight3D, scenery: Node3D, output: Dictionary) -> void:
	var ground: PackedFloat32Array = output.ground
	var blockers := ground.duplicate()
	var count := 0
	# All scatter is static; only the instances actually shown by the selected
	# mobile density are included. Roads/terrain aren't treated as occluders.
	for child in field.get_children():
		if child is MultiMeshInstance3D:
			count += _stamp_batch(field, child, true, blockers, ground)
	var bases := field.get_node_or_null("TerminalBases")
	if bases != null:
		for node in bases.find_children("*", "MeshInstance3D", true, false):
			var mesh_node := node as MeshInstance3D
			if mesh_node.mesh == null or not mesh_node.visible:
				continue
			var mat := mesh_node.get_active_material(0) if mesh_node.mesh.get_surface_count() > 0 else null
			if mat is BaseMaterial3D and mat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				continue
			var local := field.global_transform.affine_inverse() * mesh_node.global_transform
			stamp(blockers, ground, local * mesh_node.mesh.get_aabb(), false)
			count += 1
		for node in bases.find_children("*", "MultiMeshInstance3D", true, false):
			count += _stamp_batch(field, node, false, blockers, ground)
	output.faces = []
	var checkpoint_casters := _collect_static_scene(field, scenery, output.faces)
	count+=checkpoint_casters
	var toward := (field.global_basis.inverse() * sun.global_basis.z).normalized()
	field.set_meta("baked_sun_direction",toward)
	output.merge({"blockers": blockers, "toward": toward, "count": count, "checkpoint_casters": checkpoint_casters})


static func _apply(field: Node3D, output: Dictionary) -> Dictionary:
	var count: int = output.count
	var checkpoint_casters: int = output.checkpoint_casters
	var bytes: PackedByteArray = output.bytes
	var shaded: int = output.shaded
	var image := Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_R8, bytes)
	var texture := ImageTexture.create_from_image(image)
	var ground_mesh := field.get_node("SculptedLiteTerrain") as MeshInstance3D
	var material := ground_mesh.material_override as ShaderMaterial
	material.set_shader_parameter("baked_shadow_mask", texture)
	material.set_shader_parameter("baked_shadow_origin", Vector2(field.global_position.x, field.global_position.z))
	material.set_shader_parameter("baked_shadow_darkness", DARKNESS)
	material.set_shader_parameter("baked_shadow_enabled", true)
	return {"image": image, "texture": texture, "casters": count, "checkpoint_casters": checkpoint_casters, "shaded_pixels": shaded}


static func sample(mask: PackedFloat32Array, at: Vector2, side := SIDE,
		spacing := SPACING, half := HALF) -> float:
	var p := ((at + Vector2.ONE * half) / spacing).clamp(Vector2.ZERO, Vector2.ONE * float(side - 1))
	var a := Vector2i(p.floor())
	var x := mini(a.x + 1, side - 1)
	var z := mini(a.y + 1, side - 1)
	var t := p - Vector2(a)
	return lerpf(lerpf(mask[a.y * side + a.x], mask[a.y * side + x], t.x),
		lerpf(mask[z * side + a.x], mask[z * side + x], t.x), t.y)


static func _shade_road(field: Node3D, road: MeshInstance3D, mask: PackedFloat32Array) -> void:
	var source := road.mesh
	if source == null:
		return
	var result := ArrayMesh.new()
	if road.material_override is BaseMaterial3D:
		road.material_override.vertex_color_use_as_albedo = true
	for i in source.get_surface_count():
		var arrays := source.surface_get_arrays(i)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var colors := PackedColorArray()
		colors.resize(vertices.size())
		for j in vertices.size():
			var p := field.to_local(road.to_global(vertices[j]))
			var shade := 1.0 - DARKNESS * sample(mask, Vector2(p.x, p.z))
			colors[j] = Color(shade, shade, shade)
		arrays[Mesh.ARRAY_COLOR] = colors
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var material := source.surface_get_material(i)
		if material is BaseMaterial3D:
			material.vertex_color_use_as_albedo = true
		result.surface_set_material(i, material)
	if result.get_surface_count() > 0:
		road.mesh = result


static func _contact() -> PlaneMesh:
	if _contact_mesh != null:
		return _contact_mesh
	var shader := Shader.new()
	shader.code = "shader_type spatial; render_mode unshaded, cull_disabled, depth_draw_never; void fragment() { vec2 p=(UV-vec2(0.5,0.33))*vec2(2.0,2.7); float contact=1.0-smoothstep(0.12,0.92,length(p)); vec2 q=(UV-vec2(0.5,0.57))*vec2(2.0,2.0); float tail=1.0-smoothstep(0.05,0.92,length(q)); ALBEDO=vec3(0.045,0.055,0.075); ALPHA=max(0.70*contact,0.40*tail); }"
	var material := ShaderMaterial.new()
	material.shader = shader
	_contact_mesh = PlaneMesh.new()
	_contact_mesh.size = Vector2(1.25, 1.15)
	_contact_mesh.material = material
	return _contact_mesh


# Six small contact patches in one instanced draw per group, updated only on
# formation placement/visibility changes, not by a per-frame shadow renderer.
static func add_contacts(group: Node3D) -> void:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = _contact()
	batch.instance_count = 6
	batch.visible_instance_count = 0
	var instance := MultiMeshInstance3D.new()
	instance.name = "BakedContactShadows"
	instance.multimesh = batch
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	group.add_child(instance)


static func move_contacts(group: Node3D, field: Node3D) -> void:
	var instance := group.get_node_or_null("BakedContactShadows") as MultiMeshInstance3D
	if instance == null:
		return
	for i in 6:
		var unit := group.get_child(i) as Node3D
		instance.multimesh.set_instance_transform(i, contact_pose(group,field,unit))


static func contact_pose(group: Node3D, field: Node3D, unit:Node3D) -> Transform3D:
	var at := field.to_local(unit.global_position)
	var dx: float = field.height_at(at.x + 0.35, at.z) - field.height_at(at.x - 0.35, at.z)
	var dz: float = field.height_at(at.x, at.z + 0.35) - field.height_at(at.x, at.z - 0.35)
	var normal := Vector3(-dx / 0.7, 1, -dz / 0.7).normalized()
	var scale_factor := unit.scale.x / 1.12
	var toward:Vector3=field.get_meta("baked_sun_direction",Vector3(0,1,0))
	var away:=Vector3(-toward.x,0,-toward.z)
	var stretch:=1.0+clampf(away.length()*.54/maxf(.25,toward.y),0.0,1.20)
	if away.length_squared()<.0001:away=Vector3.BACK
	away=away.normalized()
	var tangent:Vector3=(away-normal*away.dot(normal)).normalized()
	var right:=normal.cross(tangent).normalized()
	var local_basis:=Basis(right*scale_factor,normal,tangent*scale_factor*stretch)
	var basis:=group.global_basis.inverse()*field.global_basis*local_basis
	var center:=at+away*(.17*stretch*scale_factor)
	var pos:=group.to_local(field.to_global(Vector3(center.x,field.height_at(center.x,center.z)+.085,center.z)))
	return Transform3D(basis,pos)


static func show_contacts(group: Node3D, count: int) -> void:
	var instance := group.get_node_or_null("BakedContactShadows") as MultiMeshInstance3D
	if instance != null:
		instance.multimesh.visible_instance_count = clampi(count, 0, 6)
