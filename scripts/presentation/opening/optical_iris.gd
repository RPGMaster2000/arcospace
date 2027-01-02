extends RefCounted
## Pure presentation helper: the host owns transition timing, loading,
## focus and pause. Normalize actual 3D projections, not a fixed screen point.
const SHADER = preload("res://shaders/optical_iris.gdshader")
const DURATION_SCALE := 1.30
const PLATE := Color("07121f")


static func projected_uv(camera: Camera3D, point: Vector3) -> Vector2:
	if not is_instance_valid(camera) or not camera.is_inside_tree() or camera.is_position_behind(point):
		return Vector2(0.5, 0.5)
	var viewport := camera.get_viewport().get_visible_rect()
	if viewport.size.x <= 0.0 or viewport.size.y <= 0.0:
		return Vector2(0.5, 0.5)
	var uv := (camera.unproject_position(point) - viewport.position) / viewport.size
	return uv.clamp(Vector2.ZERO, Vector2.ONE) if uv.is_finite() else Vector2(0.5, 0.5)


static func control_uv(view: Control, local_uv := Vector2(0.5, 0.5)) -> Vector2:
	if not is_instance_valid(view) or not view.is_inside_tree():
		return Vector2(0.5, 0.5)
	var frame := view.get_viewport().get_visible_rect()
	if frame.size.x <= 0.0 or frame.size.y <= 0.0: return Vector2(0.5, 0.5)
	var rect := view.get_global_rect()
	return ((rect.position + rect.size * local_uv - frame.position) / frame.size).clamp(Vector2.ZERO, Vector2.ONE)


static func battle_ship_uv(board: Node) -> Vector2:
	if not is_instance_valid(board) or not is_instance_valid(board.battle_camera) or not is_instance_valid(board.cinematic_director):
		return Vector2(0.5, 0.5)
	var camera: Camera3D = board.battle_camera
	var view: Control = board.get_node("BattleView")
	for ship in [board.cinematic_director.player, board.cinematic_director.enemy]:
		if not is_instance_valid(ship) or not ship.is_visible_in_tree(): continue
		var bounds: AABB = board._ship_bounds.get(ship, AABB())
		var point: Vector3 = ship.to_global(bounds.get_center())
		if camera.is_position_behind(point): continue
		var screen := camera.unproject_position(point)
		if camera.get_viewport().get_visible_rect().has_point(screen):
			return control_uv(view, projected_uv(camera, point))
	return control_uv(view)


static func map_ship_uv(map: Control) -> Vector2:
	if not is_instance_valid(map) or not is_instance_valid(map.ship) or not is_instance_valid(map.camera):
		return Vector2(0.5, 0.5)
	return control_uv(map, projected_uv(map.camera, map.ship.global_position))


static func material_for(plate: ColorRect) -> ShaderMaterial:
	var shader := ShaderMaterial.new()
	shader.shader = SHADER
	shader.set_shader_parameter("plate", PLATE)
	plate.material = shader
	return shader


static func set_frame(plate: ColorRect, shader: ShaderMaterial, uv: Vector2, openness: float) -> void:
	var size := plate.size
	shader.set_shader_parameter("aspect", maxf(size.x, 1.0) / maxf(size.y, 1.0))
	shader.set_shader_parameter("anchor", uv.clamp(Vector2.ZERO, Vector2.ONE))
	shader.set_shader_parameter("openness", clampf(openness, 0.0, 1.0))
