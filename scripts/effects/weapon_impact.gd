extends Node3D
## Bounded contact accents shared by hull feedback, destruction and local utility playback.

const Optics := preload("res://scripts/effects/weapon_optics.gd")
static var shards: Array[ImmediateMesh] = []

var burst: MeshInstance3D
var wave: MeshInstance3D
var rays: MeshInstance3D
var volume: float
var treatment: String
var spark_ink: Color


func configure(kind: String, ink: Color, hot: Color, radius: float, compact: bool, directed := false) -> void:
	treatment = kind
	volume = radius
	spark_ink = hot.lerp(ink, 0.55)
	var electrical := kind == "arc" or kind == "shatter"
	var material := Optics.layer(Optics.STAR if electrical else Optics.RADIANT, ink, hot)
	if electrical:
		material.set_shader_parameter("rays", 11 if kind == "shatter" else 7)
		material.set_shader_parameter("sharp", 12.0)
		material.set_shader_parameter("halo", 0.3)
	else:
		material.set_shader_parameter("profile", 0 if kind in ["blast", "torpedo", "plasma", "embers", "breach"] else 4)
		material.set_shader_parameter("power", 1.65 if kind in ["blast", "torpedo"] else 1.35)
		material.set_shader_parameter("body", 0.20 if kind == "shock" else 0.42)
		material.set_shader_parameter("halo", 0.46 if kind == "exotic" else 0.20)
		material.set_shader_parameter("spin", -1.32 if kind == "exotic" else 0.17)
	burst = Optics.quad(material)
	add_child(burst)
	if kind in ["torpedo", "shock", "exotic", "shatter"] or (kind in ["blast", "plasma"] and not compact):
		wave = Optics.quad(Optics.layer(Optics.WAVE, ink, hot))
		add_child(wave)
	if kind in ["shock", "arc", "embers", "breach", "shatter", "blast"] or (directed and kind in ["flash", "torpedo"]):
		rays = MeshInstance3D.new()
		if shards.is_empty(): _make_shards()
		rays.mesh = shards[0 if compact else 1]
		rays.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var ray_material := StandardMaterial3D.new()
		ray_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ray_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		ray_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		rays.material_override = ray_material
		if directed: rays.rotation.y = PI
		add_child(rays)
	advance(0.0)


func advance(progress: float) -> void:
	if burst == null: return
	var expansion := lerpf(0.62, 1.45, smoothstep(0.0, 0.55, progress))
	burst.scale = Vector3.ONE * volume * expansion
	burst.material_override.set_shader_parameter("age", progress)
	if wave != null:
		wave.scale = Vector3.ONE * volume * (2.1 if treatment == "torpedo" else 1.55)
		wave.material_override.set_shader_parameter("age", progress)
	if rays != null:
		var scale_x := volume * lerpf(0.24, 1.25, progress)
		rays.scale = Vector3(scale_x, scale_x, scale_x * (1.4 if treatment == "shock" else 0.55))
		rays.material_override.albedo_color = Color(spark_ink * 1.3, (1.0 - progress) * 0.84)


static func _make_shards() -> void:
	for count in [8, 16]:
		var mesh := ImmediateMesh.new()
		mesh.surface_begin(Mesh.PRIMITIVE_LINES)
		for i in count:
			var angle := float(i) * 2.399963
			var direction := Vector3(cos(angle), sin(angle), 0.11 + 0.82 * float(i % 5) / 5.0)
			var length := 0.49 + float(i % 7) * 0.058
			mesh.surface_add_vertex(direction * length * 0.67)
			mesh.surface_add_vertex(direction * length)
		mesh.surface_end()
		shards.append(mesh)
