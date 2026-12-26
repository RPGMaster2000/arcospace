extends RefCounted
## Decorative, static rover models with one shared mesh surface each. The
## six original unit roots remain authoritative for movement and durability.
const ALLIED := preload("res://third_party/quaternius_rovers/allied_rover.glb")
const HOSTILE := preload("res://third_party/quaternius_rovers/hostile_rover.glb")
const PALETTE := preload("res://third_party/quaternius_rovers/faction_palette.png")
static var _paint: StandardMaterial3D
const OUTLINE_NAME := "FormationOutline"
const ALLIED_INK := Color("54c8ce")
const HOSTILE_INK := Color("ed6559")

# Per-assault immutable geometry and paint. Keep transforms, visibility and
# feedback on the individual instances, including every independent trap.
class Parts:
	enum Finish { STEEL, LAMP, TRAP }
	var shapes: Dictionary[Vector3, BoxMesh] = {}
	var finishes := [{}, {}, {}]

	func box(parent: Node3D, at: Vector3, dimensions: Vector3, tint: Color, finish := Finish.STEEL) -> MeshInstance3D:
		if not shapes.has(dimensions):
			var shape := BoxMesh.new()
			shape.size = dimensions
			shapes[dimensions] = shape
		var paints: Dictionary = finishes[finish]
		if not paints.has(tint):
			var material := StandardMaterial3D.new()
			material.albedo_color = tint
			if finish == Finish.TRAP:
				material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			else:
				material.roughness = .88
				if finish == Finish.LAMP:
					material.emission_enabled = true
					material.emission = tint
			paints[tint] = material
		var part := MeshInstance3D.new()
		part.mesh = shapes[dimensions]
		part.material_override = paints[tint]
		if finish == Finish.TRAP: part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.position = at
		parent.add_child(part)
		return part


class Outline extends MeshInstance3D:
	var footprint := PackedVector2Array()
	var relative := Transform3D.IDENTITY


static func add_vehicle(unit: Node3D, enemy: bool) -> void:
	var model: Node3D = (HOSTILE if enemy else ALLIED).instantiate()
	model.name = "RoverVisual"
	# The mesh faces +X, just like the original graybox. The opposing
	# formation faces back toward the approaching player along the same road.
	if enemy: model.rotation.y = PI
	unit.add_child(model)
	# Explicit shared atlas material, independent of glTF vertex color import.
	if _paint == null:
		_paint = StandardMaterial3D.new()
		_paint.albedo_texture = PALETTE
		_paint.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		_paint.roughness = .82
		_paint.metallic = .08
	for mesh in model.find_children("*", "MeshInstance3D", true, false):
		(mesh as MeshInstance3D).material_override = _paint
	if model is MeshInstance3D: (model as MeshInstance3D).material_override = _paint

static func add_outline(group: Node3D, enemy: bool) -> void:
	var mark := Outline.new()
	mark.name = OUTLINE_NAME
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ink := StandardMaterial3D.new()
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.cull_mode = BaseMaterial3D.CULL_DISABLED
	ink.albedo_color = HOSTILE_INK if enemy else ALLIED_INK
	mark.material_override = ink
	mark.visible = false
	group.add_child(mark)

# Build a quiet ground-conforming ribbon around the surviving silhouettes.
# Only selected/acting formations display it; no per-frame overlap scans.
# Sample the actual visible heightfield at each edge, not the group origin.
static func update_outline(group: Node3D, field: Node3D, enabled: bool) -> void:
	var mark := group.get_node_or_null(OUTLINE_NAME) as Outline
	if mark == null: return
	group.set_meta("outline_enabled", enabled)
	if not enabled or not is_instance_valid(field):
		mark.hide()
		return
	var points := PackedVector2Array()
	for i in 6:
		var unit := group.get_child(i) as Node3D
		if not unit.visible: continue
		for x in [-.45, .45]:
			for z in [-.40, .40]:
				var p := field.to_local(unit.to_global(Vector3(x,0,z)))
				points.append(Vector2(p.x,p.z))
	if points.size() < 3:
		mark.hide()
		return
	# Terrain is immutable for this formation's lifetime. Reuse the ribbon
	# across HUD refreshes, invalidating on movement or a changed survivor set.
	var relative := field.global_transform.affine_inverse() * group.global_transform
	if mark.mesh != null and points == mark.footprint and relative == mark.relative:
		mark.show()
		return
	var hull := Geometry2D.convex_hull(points)
	var vertices := PackedVector3Array()
	for i in range(hull.size()-1):
		var a := hull[i]
		var b := hull[i+1]
		if a.is_equal_approx(b): continue
		var n := (b-a).normalized().orthogonal() * .035
		var steps := maxi(1, ceili(a.distance_to(b)/.28))
		for j in steps:
			var p := a.lerp(b,float(j)/steps)
			var q := a.lerp(b,float(j+1)/steps)
			var v0 := _ground_point(group,field,p+n)
			var v1 := _ground_point(group,field,q+n)
			var v2 := _ground_point(group,field,q-n)
			var v3 := _ground_point(group,field,p-n)
			vertices.append_array(PackedVector3Array([v0,v1,v2,v0,v2,v3]))
	if vertices.is_empty():
		mark.hide()
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	var ribbon := ArrayMesh.new()
	ribbon.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	mark.footprint = points
	mark.relative = relative
	mark.mesh = ribbon
	mark.show()

static func _ground_point(group: Node3D, field: Node3D, p: Vector2) -> Vector3:
	return group.to_local(field.to_global(Vector3(p.x,field.height_at(p.x,p.y)+.095,p.y)))
