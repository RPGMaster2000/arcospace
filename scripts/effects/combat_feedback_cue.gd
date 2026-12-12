extends Node3D
## One cosmetic cue. Meshes are shared and material opacity is local to this instance.
static var ring_mesh: TorusMesh
static var spark_mesh: ImmediateMesh
static var core_mesh: SphereMesh
static var hex_mesh: ImmediateMesh
var ink: Color
var material: StandardMaterial3D
var core: MeshInstance3D
var ring: MeshInstance3D
var sparks: MeshInstance3D


func animate(kind: StringName, color: Color, extent: float, seconds: float, reduced: bool,
		travel: Vector3, replacement: PackedScene) -> void:
	if replacement != null:
		add_child(replacement.instantiate())
		scale = Vector3.ONE * extent
		get_tree().create_timer(seconds, false).timeout.connect(queue_free)
		return
	_prepare_meshes()
	ink = color
	material = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(ink, 0.0)
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	if kind not in [&"plasma", &"crew", &"hull_hit", &"destroyed", &"disruption", &"failure", &"transfer"]:
		ring = _part(hex_mesh if kind in [&"materials", &"production", &"command"] else ring_mesh)
	core = _part(core_mesh)
	if not reduced and kind in [&"hull_hit", &"shield_break", &"destroyed", &"disruption", &"failure", &"trap"]:
		sparks = _part(spark_mesh)
	var secondary: MeshInstance3D
	if not reduced and kind in [&"energy", &"emp", &"overdrive", &"shield_restore"]:
		secondary = _part(ring_mesh)
		secondary.rotation_degrees = Vector3(22.0 if kind == &"energy" else 0.0, 0.0, 0.0)
	var start := position
	var closing := kind in [&"charge", &"repair", &"shield_restore", &"crew"]
	var tween := create_tween()
	tween.tween_method(func(t: float):
		var spread := lerpf(1.48, 0.24, t) if closing else lerpf(0.24, 1.68, ease(t, -0.5))
		if reduced: spread = lerpf(0.70, 0.95, t)
		if ring != null: ring.scale = Vector3.ONE * extent * spread
		if secondary != null: secondary.scale = ring.scale * (0.61 + 0.26 * t)
		if sparks != null: sparks.scale = Vector3.ONE * extent * (0.42 + t * 1.05)
		core.scale = Vector3(1.0, 3.2 if kind == &"plasma" else 0.28, 1.0) * extent * (0.45 - t * 0.34)
		material.albedo_color = Color(ink, (0.54 if reduced else 0.88) * (1.0 - smoothstep(0.15, 1.0, t)))
		var ascent := Vector3.UP * 0.52 * t if kind == &"crew" and not reduced else Vector3.ZERO
		position = start + travel * t + ascent, 0.0, 1.0, seconds)
	tween.tween_callback(queue_free)


func _part(mesh: Mesh) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(part)
	return part


static func _prepare_meshes() -> void:
	if ring_mesh != null: return
	ring_mesh = TorusMesh.new()
	ring_mesh.inner_radius = 0.88
	ring_mesh.outer_radius = 1.0
	ring_mesh.rings = 24
	ring_mesh.ring_segments = 5
	core_mesh = SphereMesh.new()
	core_mesh.radial_segments = 12
	core_mesh.rings = 6
	spark_mesh = ImmediateMesh.new()
	spark_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	for ray in 12:
		var angle := TAU * ray / 12.0
		var direction := Vector3(cos(angle), sin(angle * 3.0) * 0.34, sin(angle))
		spark_mesh.surface_add_vertex(direction * (0.65 + float(ray % 3) * 0.1))
		spark_mesh.surface_add_vertex(direction * (1.15 + float(ray % 4) * 0.22))
	spark_mesh.surface_end()
	hex_mesh = ImmediateMesh.new()
	hex_mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	for corner in 7:
		var angle := TAU * corner / 6.0
		hex_mesh.surface_add_vertex(Vector3(cos(angle), 0.0, sin(angle)))
	hex_mesh.surface_end()
