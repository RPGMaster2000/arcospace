extends Node3D
## A single bounded discharge. BattleEffects supplies the clock and the resolved endpoint.

const BEAM := &"beam"
const HEAVY := &"heavy_beam"
const PLASMA := &"plasma"
const MISSILE := &"missile"
const KINETIC := &"kinetic"
const ELECTRIC := &"electric"
const BOARDING := &"boarding"
const FAMILIES := [BEAM, HEAVY, PLASMA, MISSILE, KINETIC, ELECTRIC, BOARDING]
const PROFILES := {
	BEAM: [Color("76cdff"), &"weapon_discharge", 0.045],
	HEAVY: [Color("ffbb65"), &"weapon_heavy", 0.078],
	PLASMA: [Color("61f8db"), &"weapon_plasma", 0.070],
	MISSILE: [Color("ffb36b"), &"weapon_missile", 0.031],
	KINETIC: [Color("ffe5b6"), &"weapon_kinetic", 0.025],
	ELECTRIC: [Color("b8a1ff"), &"weapon_electric", 0.028],
	BOARDING: [Color("ff8059"), &"weapon_boarding", 0.035],
}
const ORB := preload("res://third_party/combat_vfx/qzforge/projectile_orb.gdshader")
const NOISE := preload("res://third_party/combat_vfx/qzforge/noise.png")
const ENVELOPE := preload("res://shaders/combat_beam_envelope.gdshader")
static var rod := CylinderMesh.new()
static var quad := QuadMesh.new()
static var sphere := SphereMesh.new()
static var meshes_configured := false

var family: StringName
var contact: Vector3
var core: MeshInstance3D
var trail: MeshInstance3D
var flash: MeshInstance3D
var arcs: Array[MeshInstance3D] = []
var size: float
var tint: Color
var reach: float
var budget: int


func configure(options: Dictionary, compact: bool) -> void:
	family = StringName(options.get("family", BEAM))
	var profile: Array = PROFILES.get(family, PROFILES[BEAM])
	tint = options.get("color", profile[0])
	var maximum := 3 if compact else 6
	budget = clampi(int(options.get("budget", maximum)), 0, maximum)
	var magnitude := int(options.get("magnitude", 5))
	size = profile[2] * clampf(0.78 + sqrt(float(maxi(magnitude, 0))) * 0.11, 0.8, 1.65)
	size *= clampf(float(options.get("scale", 1.0)), 0.35, 2.0)
	if not meshes_configured:
		sphere.radius = 0.5
		sphere.height = 1.0
		sphere.radial_segments = 12
		sphere.rings = 6
		rod.top_radius = 0.5
		rod.bottom_radius = 0.5
		rod.height = 1.0
		rod.radial_segments = 8
		rod.rings = 1
		meshes_configured = true
	var use_qz: bool = family == PLASMA and not compact and options.get("variant", "default") != "original"
	var beam := family == BEAM or family == HEAVY or family == ELECTRIC
	core = _part(quad if use_qz else rod if beam else sphere, tint.lerp(Color.WHITE, 0.70))
	if use_qz:
		var material := ShaderMaterial.new()
		material.shader = ORB
		material.set_shader_parameter("noise_tex", NOISE)
		material.set_shader_parameter("col_yellow", tint)
		material.set_shader_parameter("col_orange", tint.darkened(0.22))
		material.set_shader_parameter("col_red", tint.darkened(0.42))
		material.set_shader_parameter("col_deep", tint.darkened(0.65))
		core.material_override = material
	if family != BOARDING:
		trail = _part(rod, tint * 1.25, 0.50)
		flash = _part(sphere, tint * 1.2, 0.58)
	if family in [BEAM, HEAVY] and not compact:
		var envelope := ShaderMaterial.new()
		envelope.shader = ENVELOPE
		envelope.set_shader_parameter("ink", tint)
		trail.material_override = envelope
	if family == ELECTRIC:
		for i in range(budget):
			arcs.append(_part(rod, tint * (1.45 if i % 2 == 0 else 1.1), 0.68))


func _part(mesh: Mesh, color: Color, opacity := 1.0) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if opacity < 1.0:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.albedo_color = Color(color, opacity)
	part.material_override = material
	add_child(part)
	return part


func update_discharge(origin: Vector3, endpoint: Vector3, progress: float) -> void:
	contact = endpoint
	global_position = origin
	if origin.distance_squared_to(endpoint) < 0.00001:
		return
	var forward := origin.direction_to(endpoint)
	var up := Vector3.RIGHT if absf(forward.dot(Vector3.UP)) > 0.98 else Vector3.UP
	look_at(endpoint, up)
	reach = origin.distance_to(endpoint)
	var pulse := clampf(1.0 - smoothstep(0.72, 1.0, progress), 0.04, 1.0)
	if flash != null:
		flash.position.z = -size
		flash.scale = Vector3.ONE * (size * (1.4 + 2.4 * (1.0 - smoothstep(0.0, 0.35, progress))))
		flash.visible = progress < 0.35
	match family:
		BEAM, HEAVY:
			_line(core, Vector3.ZERO, Vector3.FORWARD * reach, size * pulse)
			_line(trail, Vector3.ZERO, Vector3.FORWARD * reach, size * pulse * (2.1 + 0.21 * sin(progress * 21.0)))
		ELECTRIC:
			_line(core, Vector3.ZERO, Vector3.FORWARD * reach, size * 0.6 * pulse)
			_line(trail, Vector3.ZERO, Vector3.FORWARD * reach, size * pulse * 1.9)
			var last := Vector3.ZERO
			for i in range(arcs.size()):
				var fraction := float(i + 1) / float(arcs.size())
				var wiggle := sin(PI * fraction) * size * 4.8
				var bend := Vector3(sin(i * 3.8 + progress * 27.0) * wiggle,
					cos(i * 4.0 + progress * 23.0) * wiggle, -reach * fraction)
				_line(arcs[i], last, bend, size * pulse * 0.65)
				last = bend
		BOARDING:
			core.position = Vector3.FORWARD * maxf(0.0, reach - size * 0.9)
			core.scale = Vector3.ONE * size * (0.25 + 2.7 * smoothstep(0.60, 1.0, progress))
			core.visible = progress > 0.60
		_:
			var flight := lerpf(progress, progress * progress, 0.55 if family == MISSILE else 0.1)
			var travel := reach * flight
			var lift := sin(flight * PI) * minf(reach * 0.085, 0.40) if family == MISSILE else 0.0
			core.position = Vector3(0, lift, -travel)
			core.scale = Vector3.ONE * size * (4.4 if family == PLASMA else 1.65)
			if family != PLASMA: core.scale.z *= 4.5 if family == KINETIC else 2.8
			_line(trail, core.position + Vector3.BACK * minf(travel, 0.17 if family == PLASMA else 0.47),
				core.position, size * (1.0 if family == PLASMA else 0.64))


func _line(part: MeshInstance3D, start: Vector3, end: Vector3, width: float) -> void:
	var segment := end - start
	part.visible = segment.length_squared() > 0.00001
	if not part.visible: return
	part.position = (start + end) * 0.5
	part.quaternion = Quaternion(Vector3.UP, segment.normalized())
	part.scale = Vector3(width, segment.length(), width)


static func projectile_sound(id: StringName) -> StringName:
	return PROFILES.get(id, PROFILES[BEAM])[1]
