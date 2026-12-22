extends Node3D

const Installations = preload("res://scripts/expedition/defense_installations.gd")

const READY := Color(0.25, 0.85, 0.72, 0.45)
const COVERED := Color(0.6, 1.0, 0.36, 0.85)
const PREVIEW := Color(0.36, 0.73, 1.0, 0.75)

var rings: Dictionary = {}

func refresh(value: Dictionary) -> void:
	for id in value.get("turrets", {}):
		var turret: Dictionary = value.turrets[id]
		var center := _point(turret.position)
		if not rings.has(id):
			var model := _model()
			if str(id).begins_with(Installations.FREE_PREFIX):
				# Keep the authoritative root/range centered on the PoI; show the
				# weapon above the existing rocky body instead of inside its mesh.
				var height := preload("res://scripts/expedition/system_layout.gd").planetary_radius("mining_operation")
				for part in model.get_children(): part.position.y += height
			model.position = center
			add_child(model)
			var ring := _ring(turret.radius, READY)
			model.add_child(ring)
			rings[id] = ring
		var covered: bool = value.units.any(func(unit):
			return unit.status == "active" and (not unit.mothership or value.revealed) \
				and Installations.covers(turret, _point(unit.position)))
		rings[id].material_override.albedo_color = COVERED if covered else READY

static func _point(at: Array) -> Vector3:
	return Vector3(at[0], at[1], at[2])

static func _ring(radius: float, tint: Color) -> MeshInstance3D:
	var geometry := ImmediateMesh.new()
	geometry.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for index in range(65):
		var angle := TAU * float(index) / 64.0
		var direction := Vector3(cos(angle), 0, sin(angle))
		geometry.surface_add_vertex(direction * (radius - 0.07) + Vector3.UP * 0.05)
		geometry.surface_add_vertex(direction * (radius + 0.07) + Vector3.UP * 0.05)
	geometry.surface_end()
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = tint
	var ring := MeshInstance3D.new()
	ring.mesh = geometry
	ring.material_override = material
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return ring

static func _model() -> Node3D:
	var model := Node3D.new()
	model.name = "KineticTurret"
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color("64d7ad")
	for part in [
		[Vector3(0.85, 0.22, 0.85), Vector3(0, 0.11, 0)],
		[Vector3(0.48, 0.45, 0.52), Vector3(0, 0.43, 0)],
		[Vector3(0.18, 0.16, 0.8), Vector3(-0.18, 0.65, 0.28)],
		[Vector3(0.18, 0.16, 0.8), Vector3(0.18, 0.65, 0.28)],
	]:
		var mesh := BoxMesh.new()
		mesh.size = part[0]
		var instance := MeshInstance3D.new()
		instance.mesh = mesh
		instance.material_override = material
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		instance.position = part[1]
		model.add_child(instance)
	return model
