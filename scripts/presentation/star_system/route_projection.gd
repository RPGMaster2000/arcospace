extends MeshInstance3D
# The mesh reads the very same path as movement. The full route is visible immediately.
const Routes = preload("res://scripts/expedition/poi_navigation.gd")
const Preferences = preload("res://scripts/ui/menu_preferences.gd")
const Appearance = preload("res://shaders/starfront_route_projection.gdshader")

var points := PackedVector3Array()
var distance := 0.0
var revealed := 0.0
var consumed := 0.0
var _reduced := false
var material := ShaderMaterial.new()
var destination_orb := MeshInstance3D.new()

func _ready() -> void:
	material.shader = Appearance
	material_override = material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var orb := SphereMesh.new()
	orb.radius = 0.26
	orb.height = 0.52
	orb.radial_segments = 12
	orb.rings = 6
	var ink := StandardMaterial3D.new()
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ink.albedo_color = Color(0.20, 0.80, 1.0, 0.72)
	destination_orb.mesh = orb
	destination_orb.material_override = ink
	destination_orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	destination_orb.name = "DestinationOrb"
	add_child(destination_orb)
	hide()

func project(path: PackedVector3Array) -> void:
	# A zero-length revisit clears the ribbon without clearing the movement path.
	points = path.duplicate()
	distance = Routes.length(path)
	consumed = 0.0
	_reduced = Preferences.ui_motion() == 0
	revealed = distance
	material.set_shader_parameter("motion", 0.0 if _reduced else 1.0)
	material.set_shader_parameter("reveal", revealed)
	material.set_shader_parameter("consumed", consumed)
	if distance <= 0.0001:
		clear()
		return
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var edges := PackedVector3Array()
	for i in path.size():
		var incoming := (path[i] - path[maxi(0, i - 1)]).cross(Vector3.UP).normalized()
		var outgoing := (path[mini(path.size() - 1, i + 1)] - path[i]).cross(Vector3.UP).normalized()
		var side := (incoming + outgoing).normalized()
		var reference := outgoing if not outgoing.is_zero_approx() else incoming
		edges.append(side * (0.19 / maxf(0.5, side.dot(reference))))
	var at := 0.0
	for i in range(1, path.size()):
		var first := path[i - 1] + Vector3.UP * 0.08
		var last := path[i] + Vector3.UP * 0.08
		var length := first.distance_to(last)
		if length <= 0.0001: continue
		var start_edge := edges[i - 1]
		var end_edge := edges[i]
		var vertices := [first - start_edge, first + start_edge, last + end_edge, first - start_edge, last + end_edge, last - end_edge]
		var uv := [Vector2(at, 0), Vector2(at, 1), Vector2(at + length, 1), Vector2(at, 0), Vector2(at + length, 1), Vector2(at + length, 0)]
		for j in 6:
			surface.set_uv(uv[j])
			surface.add_vertex(vertices[j])
		at += length
	mesh = surface.commit()
	destination_orb.position = path[-1] + Vector3.UP * 0.15
	show()

func advance(_delta: float, ship_at: Vector3) -> void:
	if not visible: return
	var traversed := 0.0
	var best := INF
	var nearest := consumed
	for i in range(1, points.size()):
		var at := Geometry3D.get_closest_point_to_segment(ship_at, points[i - 1], points[i])
		var error := at.distance_squared_to(ship_at)
		if error < best:
			best = error
			nearest = traversed + points[i - 1].distance_to(at)
		traversed += points[i - 1].distance_to(points[i])
	if nearest > consumed:
		consumed = nearest
		material.set_shader_parameter("consumed", consumed)
	var reduced := Preferences.ui_motion() == 0
	if _reduced != reduced:
		_reduced = reduced
		material.set_shader_parameter("motion", 0.0 if reduced else 1.0)

func clear() -> void:
	hide()
	points.clear()
	mesh = null
