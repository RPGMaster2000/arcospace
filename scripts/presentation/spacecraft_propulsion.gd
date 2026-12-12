extends Node3D
## Ship-local render and audio state. The mounting host owns all movement and timing.
const Nozzle = preload("res://scripts/presentation/propulsion_nozzle.gd")
const EngineLoop = preload("res://scripts/audio/engine_loop.gd")
const PlumeShader = preload("res://shaders/propulsion_plume.gdshader")
const Preferences = preload("res://scripts/ui/menu_preferences.gd")

enum Mode { OFFLINE, STANDBY, IDLE, MANEUVER, SUSTAINED, ACCELERATE, DECELERATE, FTL_CHARGE, FTL_DEPART, DISRUPTED }
const REPRESENTATIVE_THRUST := [0.0, 0.04, 0.14, 0.3, 0.42, 0.83, 0.18, 0.68, 1.0, 0.2]

class Aperture:
	var mount: MeshInstance3D
	var material: StandardMaterial3D
	var authored_color := Color.WHITE
	var anchor: Nozzle
	var point: Vector3
	var direction := Vector3.LEFT
	var radius: float
	var length: float
	var jet: MeshInstance3D
	var plume: ShaderMaterial
	var preview_offset := Vector3.ZERO
	var preview_active := true
	var mount_transform: Transform3D
	var last_power := -1.0
	var last_color := Color.TRANSPARENT
	var last_aperture_color := Color.TRANSPARENT
	var last_aperture := -1.0
	var last_style := Vector4(-1.0, -1.0, -1.0, -1.0)

static var _plume_mesh: ArrayMesh
var nozzles: Array[Aperture] = []
var materials: Array[StandardMaterial3D] = []
var colors: Array[Color] = []
var settings: Resource
var mode := Mode.IDLE
var requested_thrust := 0.14
var thrust := 0.14
var audio_level := 0.0
var audio: EngineLoop
var length_scale := 1.0
var width_scale := 1.0
var aperture_gain := 1.0
var glow := 1.0
var pulse_scale := 1.0
var color_override := Color.TRANSPARENT
var audio_gain_db := 0.0
var audio_pitch := 1.0
var compact := OS.has_feature("android")
var reduced_override := -1
var legacy_preview := false
var _phase := 0.0


func bind(body: Node3D, tuning: Resource, authored_meshes: Array[MeshInstance3D]) -> void:
	settings = tuning
	if _plume_mesh == null: _plume_mesh = _make_plume_mesh()
	var explicit := {}
	for marker in body.find_children("*", "Marker3D", true, false):
		if marker is not Nozzle: continue
		var entry := Aperture.new()
		entry.anchor = marker
		entry.mount = marker.engine_mesh
		if entry.mount != null: explicit[entry.mount] = true
		_add_nozzle(entry)
	for part in authored_meshes:
		# Assemblies are mechanical housings. Some scenes call their working nozzle AuxEngine.
		var label := String(part.name)
		if not (label.begins_with("Engine") or label.begins_with("AuxEngine")) or label.begins_with("EngineAssembly"):
			continue
		if part.mesh == null or explicit.has(part): continue
		var bounds := part.get_aabb()
		var entry := Aperture.new()
		entry.mount = part
		entry.mount_transform = global_transform.affine_inverse() * part.global_transform
		entry.point = Vector3(bounds.position.x, bounds.get_center().y, bounds.get_center().z)
		entry.radius = maxf(0.022, minf(bounds.size.y, bounds.size.z) * 0.40)
		entry.length = clampf(entry.radius * 8.7, 0.26, 2.4)
		_add_nozzle(entry)
	rebind_materials()


static func _make_plume_mesh() -> ArrayMesh:
	const SIDES := 12
	var body := CylinderMesh.new()
	body.top_radius = 0.14
	body.bottom_radius = 1.0
	body.cap_bottom = false
	body.cap_top = false
	body.height = 1.0
	body.radial_segments = SIDES
	body.rings = 2
	var arrays := body.get_mesh_arrays()
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	# An aft-facing luminous aperture shares the plume draw and sits just clear of the hull.
	var center := vertices.size()
	vertices.append(Vector3(0, -0.473, 0))
	normals.append(Vector3.UP)
	uv.append(Vector2(0, -2))
	for side in SIDES:
		var phase := side * TAU / SIDES
		var radial := Vector2(cos(phase), sin(phase))
		vertices.append(Vector3(radial.x * 0.88, -0.473, radial.y * 0.88))
		normals.append(Vector3.UP)
		uv.append(Vector2(radial.x, radial.y - 2.0))
		indices.append_array(PackedInt32Array([center, center + 1 + side, center + 1 + (side + 1) % SIDES]))
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TANGENT] = null
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _add_nozzle(entry: Aperture) -> void:
	entry.jet = MeshInstance3D.new()
	entry.jet.name = "Exhaust"
	entry.jet.mesh = _plume_mesh
	entry.jet.custom_aabb = AABB(Vector3(-1, 0, -1), Vector3(2, 1, 2))
	entry.jet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	entry.jet.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	entry.plume = ShaderMaterial.new()
	entry.plume.shader = PlumeShader
	entry.jet.material_override = entry.plume
	add_child(entry.jet)
	nozzles.append(entry)


func rebind_materials() -> void:
	materials.clear()
	colors.clear()
	var owned := {}
	for entry in nozzles:
		if entry.mount != null and entry.mount.material_override is StandardMaterial3D:
			if not owned.has(entry.mount):
				var local: StandardMaterial3D = entry.mount.material_override
				if local != entry.material: local = local.duplicate()
				local.emission_enabled = true
				entry.mount.material_override = local
				owned[entry.mount] = local
				materials.append(local)
				colors.append(local.emission if local != entry.material else entry.authored_color)
			entry.material = owned[entry.mount]
			entry.authored_color = colors[materials.find(entry.material)]
		else:
			entry.material = null
			entry.authored_color = Color(0.28, 0.65, 1.0)
		entry.last_color = Color.TRANSPARENT
		entry.last_aperture_color = Color.TRANSPARENT
		entry.last_power = -1.0
	if is_inside_tree(): _render(1.0)


func command(state: Mode, power := -1.0, sound := 0.0, immediate := false) -> void:
	mode = state
	requested_thrust = 0.0 if state == Mode.OFFLINE else clampf(
		REPRESENTATIVE_THRUST[state] if power < 0.0 else power, 0.0, 1.0)
	audio_level = clampf(sound, 0.0, 1.0)
	if immediate: thrust = requested_thrust


func update_presentation(delta: float, emission_multiplier: float, boost: bool, damaged := false) -> void:
	_phase += delta
	var target := 1.0 if boost and mode == Mode.IDLE else requested_thrust
	var time: float = settings.engine_ftl_transition_duration if boost or mode >= Mode.FTL_CHARGE else 0.22
	thrust = move_toward(thrust, target, delta / maxf(0.03, time))
	_render(emission_multiplier, damaged)
	if audio_level > 0.0 and audio == null:
		audio = EngineLoop.new()
		audio.name = "EngineLoop"
		add_child(audio)
	if audio != null:
		audio.gain_db = audio_gain_db
		audio.pitch_multiplier = audio_pitch
		audio.drive(audio_level * smoothstep(0.0, 0.85, thrust) if is_visible_in_tree() else 0.0)


func stop_audio() -> void:
	audio_level = 0.0
	if audio != null: audio.reset()


func _render(emission_multiplier: float, damaged := false) -> void:
	var reduced := Preferences.ui_motion() == 0 if reduced_override < 0 else reduced_override > 0
	var pulse: float = settings.engine_pulse_amplitude * pulse_scale
	var base_energy: float = settings.engine_glow_intensity * aperture_gain * emission_multiplier
	var sample := floorf(_phase * 24.0) / 24.0
	var shimmer: float = sin(sample * TAU * settings.engine_pulse_speed) * pulse if not reduced else 0.0
	for entry in nozzles:
		var active := entry.preview_active and (entry.anchor == null or entry.anchor.active)
		var intensity := entry.anchor.intensity if entry.anchor != null else 1.0
		var power := clampf(thrust * intensity, 0.0, 1.0) if active else 0.0
		if (mode == Mode.DISRUPTED or (damaged and mode == Mode.IDLE)) and not reduced:
			power *= 0.55 + 0.45 * smoothstep(-0.2, 0.9, sin(_phase * 19.1 + entry.point.z * 12.0))
		var tint := entry.authored_color
		if entry.anchor != null and entry.anchor.exhaust_color.a > 0.0: tint = entry.anchor.exhaust_color
		if settings.override_engine_color: tint = settings.engine_glow_color
		if color_override.a > 0.0: tint = color_override
		var color_changed := tint != entry.last_color
		if entry.material != null:
			if tint != entry.last_aperture_color:
				entry.material.emission = tint
				entry.last_aperture_color = tint
			var energy := base_energy * (1.0 + shimmer)
			if not legacy_preview:
				energy *= lerpf(0.30, 2.65, smoothstep(0.0, 1.0, power)) if power > 0.0 else 0.0
			if not is_equal_approx(entry.material.emission_energy_multiplier, energy):
				entry.material.emission_energy_multiplier = energy
		# Compact idle uses the authored emissive apertures. Moving ships get the same plume mesh.
		entry.jet.visible = not legacy_preview and power > (0.21 if compact else 0.065)
		if not entry.jet.visible:
			entry.last_color = Color.TRANSPARENT
			continue
		if color_changed: entry.plume.set_shader_parameter("exhaust_color", tint)
		entry.last_color = tint
		if not is_equal_approx(power, entry.last_power):
			entry.plume.set_shader_parameter("power", power)
			entry.last_power = power
		if not is_equal_approx(aperture_gain, entry.last_aperture):
			entry.plume.set_shader_parameter("aperture_gain", aperture_gain)
			entry.last_aperture = aperture_gain
		var style := Vector4(glow, pulse, settings.engine_pulse_speed, float(compact or reduced))
		if style != entry.last_style:
			entry.plume.set_shader_parameter("glow", style.x)
			entry.plume.set_shader_parameter("pulse", style.y)
			entry.plume.set_shader_parameter("flow", style.z)
			entry.plume.set_shader_parameter("compact", style.w > 0.0)
			entry.last_style = style
		var anchor_transform := entry.mount_transform if entry.anchor == null else (
			global_transform.affine_inverse() * entry.anchor.global_transform)
		var radius := entry.anchor.radius if entry.anchor != null else entry.radius
		var length := entry.anchor.exhaust_length if entry.anchor != null else entry.length
		var width := radius * width_scale * lerpf(0.68, 1.06, power)
		var tail := length * length_scale * lerpf(0.12, 1.85, power * power)
		if mode == Mode.FTL_CHARGE: tail *= 0.52
		if reduced: tail *= 0.65
		var direction := Vector3.FORWARD if entry.anchor != null else entry.direction
		var pose := Transform3D(Basis(Quaternion(Vector3.UP, direction)).scaled_local(Vector3(width, tail, width)),
			entry.preview_offset + (Vector3.ZERO if entry.anchor != null else entry.point))
		var jet_transform := anchor_transform * pose
		if not entry.jet.transform.is_equal_approx(jet_transform): entry.jet.transform = jet_transform
