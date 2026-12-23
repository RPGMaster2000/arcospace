extends SceneTree
const Bake = preload("res://scripts/prototypes/planetary_valley_baked_shadows.gd")
const Options = preload("res://scripts/prototypes/planetary_valley_launch_options.gd")
const TerrainShader = preload("res://scripts/prototypes/planetary_valley_terrain.gdshader")
var checks := 0
var failures := 0

class TestField extends Node3D:
	var road_meshes: Array[MeshInstance3D] = []
	func height_at(_x: float, _z: float) -> float:
		return 0.0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func run() -> void:
	const N := 17
	var ground := PackedFloat32Array()
	ground.resize(N * N)
	var blockers := ground.duplicate()
	blockers[8 * N + 8] = 4.0
	for direction in [Vector3(1,1,0), Vector3(-1,1,0), Vector3(0,1,1), Vector3(0,1,-1)]:
		var result := Bake.sweep(ground, blockers, N, 1.0, direction.normalized())
		var step := Vector2i(int(direction.x), int(direction.z))
		var away := Vector2i(8,8) - step
		var sunward := Vector2i(8,8) + step
		check(result[away.y * N + away.x] > 0.8, "Proxy casts shadow away from the sun")
		check(result[sunward.y * N + sunward.x] == 0.0, "Sunward ground stays illuminated")
		check(result == Bake.sweep(ground, blockers, N, 1.0, direction.normalized()), "Same inputs reproduce identical shadow mask")
	var noon := Bake.sweep(ground, blockers, N, 1.0, Vector3(1,2,0).normalized())
	var dusk := Bake.sweep(ground, blockers, N, 1.0, Vector3(1,0.35,0).normalized())
	check(dusk[8 * N + 3] > 0.8 and noon[8 * N + 3] == 0.0, "Low sun produces a longer cast shadow")
	var ridge := ground.duplicate()
	for z in N: ridge[z*N+8] = 3.0
	var terrain_shadow := Bake.sweep(ridge, ridge, N, 1.0, Vector3(1,1,0).normalized())
	check(terrain_shadow[8*N+7] > 0.8 and terrain_shadow[8*N+9] == 0.0, "Terrain ridge itself casts a static shadow")
	var flat := Bake.sweep(ground, ground, N, 1.0, Vector3(1,1,0).normalized())
	check(flat.count(0.0)==N*N, "Flat empty terrain has no false shadows")
	var softened := Bake.soften(dusk,N)
	check(softened[8*N+8] < 1.0 and softened[7*N+7] > 0.0, "Soft mask edges avoid hard pixel look")
	var stamp_grid := ground.duplicate()
	Bake.stamp(stamp_grid, ground, AABB(Vector3(-0.75,0,-0.75),Vector3(1.5,2,1.5)),false,N,1.0,8.0)
	check(stamp_grid[8*N+8]==2.0 and stamp_grid[0]==0.0, "Box occluder is local and bounded")
	check(Options.mode(Options.Shadows.AUTO,true)==Options.Shadows.BAKED and Options.mode(Options.Shadows.AUTO,false)==Options.Shadows.REALTIME, "Automatic profile is mobile-only")
	check(Options.mode(Options.Shadows.REALTIME,true)==Options.Shadows.REALTIME and Options.mode(Options.Shadows.OFF,true)==Options.Shadows.OFF, "Explicit graphics choices override device default")

	var field := TestField.new()
	root.add_child(field)
	var terrain := MeshInstance3D.new()
	terrain.name = "SculptedLiteTerrain"
	terrain.mesh = PlaneMesh.new()
	var material := ShaderMaterial.new()
	material.shader = TerrainShader
	terrain.material_override = material
	field.add_child(terrain)
	var road := MeshInstance3D.new()
	road.mesh = PlaneMesh.new()
	var road_mat := StandardMaterial3D.new()
	road.material_override = road_mat
	road.position.y = 0.055
	field.add_child(road)
	field.road_meshes.append(road)
	var original: PackedVector3Array = road.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var bases := Node3D.new()
	bases.name = "TerminalBases"
	field.add_child(bases)
	var building := MeshInstance3D.new()
	building.mesh = BoxMesh.new()
	building.mesh.size = Vector3(2,3,2)
	building.position = Vector3(2,1.5,2)
	bases.add_child(building)
	var vegetation := MultiMeshInstance3D.new()
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	var tree := BoxMesh.new()
	tree.size = Vector3(1,4,1)
	batch.mesh = tree
	batch.instance_count = 2
	batch.visible_instance_count = 1
	var poses: Array[Transform3D] = [Transform3D(Basis.IDENTITY, Vector3(-3,2,-3)), Transform3D(Basis.IDENTITY, Vector3(50,2,50))]
	vegetation.multimesh = batch
	vegetation.set_meta("grounding_transforms", poses)
	field.add_child(vegetation)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35,-45,0)
	root.add_child(sun)
	sun.shadow_enabled = false
	var start := Time.get_ticks_msec()
	# A disconnected shape in a single mesh must not fill its empty AABB.
	# Old rectangle stamping would cover the center between the two panels.
	var panels:=MeshInstance3D.new()
	var surface:=ArrayMesh.new()
	var arrays:=[];arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=PackedVector3Array([Vector3(-3,1,-1),Vector3(-1,1,-1),Vector3(-2,1,1),Vector3(1,1,-1),Vector3(3,1,-1),Vector3(2,1,1)])
	surface.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	panels.mesh=surface
	var flat_grid:=PackedFloat32Array();flat_grid.resize(Bake.SIDE*Bake.SIDE)
	var face_grid:=flat_grid.duplicate()
	Bake._stamp_mesh(panels,Transform3D.IDENTITY,face_grid,flat_grid)
	var middle:=int((Bake.SIDE-1)*.5)
	var left:=middle-roundi(2.0/Bake.SPACING)
	check(face_grid[middle*Bake.SIDE+left]>.9 and face_grid[middle*Bake.SIDE+middle]==0.0,"Triangle shadow raster preserves the gap inside an object's AABB")
	panels.free()
	var first := Bake.bake(field,sun)
	print("Baked shadow fixture: %d ms"% (Time.get_ticks_msec()-start))
	check(first.casters == 2, "Only visible scatter plus a static building contribute")
	check(first.shaded_pixels > 0 and first.image.get_width() == Bake.SIDE and first.image.get_format() == Image.FORMAT_R8, "One bounded map, populated with actual proxy shadows")
	check(material.get_shader_parameter("baked_shadow_enabled") and material.get_shader_parameter("baked_shadow_mask") == first.texture, "Actual terrain shader receives the baked resource")
	check(road.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] == original and road_mat.vertex_color_use_as_albedo, "Road is shaded without moving any geometry")
	var colors: PackedColorArray = road.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	check(colors.size() == original.size(), "Road preserves one shadow color for every conforming vertex")
	var again := Bake.bake(field,sun)
	check(first.image.get_data() == again.image.get_data(), "Same seeded static scene and light bake deterministically")
	check(not sun.shadow_enabled, "Bake does not enable a realtime shadow map")
	# Reproduce missing checkpoint shadows: their visible structure is outside
	# the field's TerminalBases subtree, with a hidden destroyed replacement.
	var scenery:=Node3D.new()
	root.add_child(scenery)
	var checkpoint:=MeshInstance3D.new()
	checkpoint.mesh=BoxMesh.new()
	checkpoint.mesh.size=Vector3(3,2,3)
	checkpoint.position=Vector3(-12,1,6)
	scenery.add_child(checkpoint)
	var hidden:=MeshInstance3D.new()
	hidden.mesh=BoxMesh.new()
	hidden.position=Vector3(30,1,30)
	scenery.add_child(hidden)
	hidden.hide()
	var with_checkpoint:=Bake.bake(field,sun,scenery)
	check(with_checkpoint.checkpoint_casters==1 and with_checkpoint.casters==first.casters+1,"Visible sibling checkpoint included, hidden wreck excluded")
	var px:=Vector2i(((Vector2(-12,6)+Vector2.ONE*Bake.HALF)/Bake.SPACING).round())
	check(with_checkpoint.image.get_pixelv(px).r>first.image.get_pixelv(px).r+.35,"Actual missing checkpoint contact appears in the baked mask")
	check(with_checkpoint.image.get_width()==Bake.SIDE and with_checkpoint.image.get_format()==Image.FORMAT_R8,"No additional terrain shadow texture")
	scenery.free()

	var group := Node3D.new()
	root.add_child(group)
	for i in 6:
		var unit := Node3D.new()
		unit.position = Vector3(i,0.11,0)
		group.add_child(unit)
	Bake.add_contacts(group)
	Bake.move_contacts(group,field)
	Bake.show_contacts(group,3)
	var contacts := group.get_node("BakedContactShadows") as MultiMeshInstance3D
	check(contacts.multimesh.instance_count == 6 and contacts.multimesh.visible_instance_count == 3 and contacts.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "Moving units use one visible-count-limited shadow batch")

	var pose:=Bake.contact_pose(group,field,group.get_child(0))
	var toward:Vector3=field.get_meta("baked_sun_direction")
	var away:=Vector3(-toward.x,0,-toward.z).normalized()
	check(pose.basis.z.normalized().dot(away)>.99 and pose.basis.z.length()>pose.basis.x.length(),"One projected shadow batch stretches away from the actual sun")
	check(pose.origin.dot(away)>0.0,"Vehicle shadow center shifts toward the nighttime side")
	Bake.show_contacts(group,0)
	check(contacts.multimesh.visible_instance_count == 0, "Destroyed/hidden units have no contact shadows")
	group.free()
	field.free()
	sun.free()
	print("Planetary Valley Baked Shadows: %d checks, %d failures"%[checks,failures])
	quit(1 if failures else 0)
