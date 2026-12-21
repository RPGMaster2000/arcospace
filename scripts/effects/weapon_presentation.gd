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
const Style := preload("res://scripts/effects/weapon_style.gd")
const Optics := preload("res://scripts/effects/weapon_optics.gd")
const Choreography := preload("res://scripts/effects/weapon_choreography.gd")
static var rod := CylinderMesh.new()
static var quad := QuadMesh.new()
static var sphere := SphereMesh.new()
static var dart := CylinderMesh.new()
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
var style: Style
var packets: Array[MeshInstance3D] = []
var wakes: Array[MeshInstance3D] = []
var muzzle_material: ShaderMaterial
static var cargo_packet := BoxMesh.new()
static var signal_packet := TorusMesh.new()
var resource_motion := ""
var physical := false
var minimal := false
var release := -1.0
var flight_progress := 0.0
var charging := false


func configure(options: Dictionary, compact: bool) -> void:
	resource_motion = options.get("resource_motion", "")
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
		dart.top_radius = 0.045
		dart.bottom_radius = 0.43
		dart.height = 1.0
		dart.radial_segments = 8
		dart.rings = 1
		signal_packet.inner_radius = 0.34
		signal_packet.outer_radius = 0.48
		signal_packet.rings = 12
		signal_packet.ring_segments = 4
		meshes_configured = true
	style = options.get("style") as Style if options.get("variant") != "stage10" else null
	if style != null:
		physical = options.get("weapon_choreography", false)
		minimal = options.get("minimal_motion", false)
		size *= style.width / float(profile[2])
		var faction: String = options.get("faction", "")
		tint = options.get("color", style.faction_tints.get(faction, style.tint))
		_configure_style(compact)
		return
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


func _configure_style(compact: bool) -> void:
	var line := style.delivery in ["beam", "phase", "arc", "rail"]
	var head_mesh: Mesh = rod if line else sphere
	if resource_motion == "materials": head_mesh = cargo_packet
	elif resource_motion == "crew": head_mesh = signal_packet
	var head_material: Material
	if style.core == "plasma" or style.core == "ion":
		if not compact or style.core == "ion":
			head_mesh = Optics.QUAD
			head_material = Optics.layer(Optics.ORB, tint, style.secondary)
	elif style.core == "exotic":
		head_material = Optics.layer(Optics.VOID, tint, style.secondary)
	if style.core == "metal" and style.delivery in ["guided", "pod", "breach"]:
		head_mesh = dart
		var alloy := StandardMaterial3D.new()
		alloy.albedo_color = style.secondary.lerp(Color("445364"), 0.58)
		alloy.metallic = 0.4
		alloy.roughness = 0.36
		alloy.emission_enabled = true
		alloy.emission = tint.darkened(0.55)
		alloy.emission_energy_multiplier = 0.3
		head_material = alloy
	var count: int = mini(style.compact_count, 3) if compact else mini(style.count, 5)
	var shell: Material
	if style.delivery == "beam" and not compact:
		var envelope := ShaderMaterial.new()
		envelope.shader = ENVELOPE
		envelope.set_shader_parameter("ink", tint)
		shell = envelope
	elif style.delivery in ["guided", "orb", "pod"] and not compact:
		shell = Optics.layer(Optics.TRAIL, tint, style.secondary)
		shell.set_shader_parameter("gain", 1.25)
		shell.set_shader_parameter("opacity", 0.63)
	var has_wake := style.delivery not in ["arc", "breach"] and resource_motion != "crew"
	for index in count:
		var part := _part(head_mesh, style.secondary.lerp(tint, 0.30) * 1.2)
		if index == 0:
			if head_material != null: part.material_override = head_material
		else:
			part.material_override = packets[0].material_override
		packets.append(part)
		if has_wake:
			var wake := _part(rod, tint * 1.28, 0.60)
			if shell != null: wake.material_override = shell
			elif index > 0: wake.material_override = wakes[0].material_override
			wakes.append(wake)
	core = packets[0]
	if style.delivery == "arc":
		var segments := clampi(style.branches, 2, maxi(2, budget))
		for i in segments * (2 if style.branches == 6 and not compact else 1):
			var branch := _part(rod, tint * 1.45, 0.76)
			if i > 0: branch.material_override = arcs[0].material_override
			arcs.append(branch)
	if style.muzzle != "none":
		if compact and style.muzzle != "ring":
			flash = Optics.quad(Optics.compact_flash(tint, style.muzzle == "cone"))
		else:
			muzzle_material = Optics.layer(Optics.WAVE if style.muzzle == "ring" else Optics.STAR, tint, style.secondary)
			if style.muzzle != "ring":
				muzzle_material.set_shader_parameter("rays", 6 if style.muzzle == "pin" else 10)
				muzzle_material.set_shader_parameter("halo", 0.25)
			flash = Optics.quad(muzzle_material)
		add_child(flash)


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


func update_charge(origin: Vector3, endpoint: Vector3, progress: float) -> void:
	charging = true
	_place(origin, endpoint)
	for part in packets: part.hide()
	for part in wakes: part.hide()
	for part in arcs: part.hide()
	if flash == null: return
	flash.show()
	flash.position.z = -size * 0.7
	var growth := smoothstep(0.0, 0.84, progress)
	flash.scale = Vector3.ONE * size * lerpf(1.0, 4.5, growth)
	if muzzle_material != null:
		muzzle_material.set_shader_parameter("age", lerpf(0.83, 0.10, growth))


func _place(origin: Vector3, endpoint: Vector3) -> void:
	contact = endpoint
	global_position = origin
	reach = origin.distance_to(endpoint)
	if origin.distance_squared_to(endpoint) < 0.00001:
		return
	var forward := origin.direction_to(endpoint)
	var up := Vector3.RIGHT if absf(forward.dot(Vector3.UP)) > 0.98 else Vector3.UP
	look_at(endpoint, up)


func update_discharge(origin: Vector3, endpoint: Vector3, progress: float) -> void:
	charging = false
	flight_progress = progress
	# Keep contact on the authored clock. Reserve the first half of projectile
	# travel for muzzle preparation, then cover the same distance at twice the speed.
	if resource_motion.is_empty() and (style != null and style.delivery in ["pulse", "rail", "guided", "orb", "pod", "breach"]
			or style == null and family in [PLASMA, MISSILE, KINETIC]):
		if progress <= 0.5:
			update_charge(origin, endpoint, 1.0)
			charging = false
			core.hide()
			if trail != null: trail.hide()
			return
		progress = (progress - 0.5) * 2.0
	_place(origin, endpoint)
	if reach <= 0.0: return
	if style != null:
		_update_style(progress)
		return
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
			core.show()
			var flight := lerpf(progress, progress * progress, 0.55 if family == MISSILE else 0.1)
			var travel := reach * flight
			var lift := sin(flight * PI) * minf(reach * 0.085, 0.40) if family == MISSILE else 0.0
			core.position = Vector3(0, lift, -travel)
			core.scale = Vector3.ONE * size * (4.4 if family == PLASMA else 1.65)
			if family != PLASMA: core.scale.z *= 4.5 if family == KINETIC else 2.8
			_line(trail, core.position + Vector3.BACK * minf(travel, 0.17 if family == PLASMA else 0.47),
				core.position, size * (1.0 if family == PLASMA else 0.64))


func _update_style(p: float) -> void:
	var fade := 1.0 - smoothstep(0.78, 1.0, p)
	var front := reach
	if physical:
		fade = 1.0 if release < 0.0 else 1.0 - smoothstep(0.0, 1.0, release)
		if release < 0.0 and not minimal: front *= Choreography.contact_front(p)
	if flash != null:
		var age := clampf(p / 0.39, 0.0, 1.0)
		flash.visible = age < 1.0
		flash.position.z = -size * 0.7
		flash.scale = Vector3.ONE * maxf(0.14, size * (9.5 if style.muzzle == "ring" else 7.0))
		if muzzle_material != null:
			muzzle_material.set_shader_parameter("age", age)
		else:
			flash.scale *= 1.0 - age * 0.84
	match style.delivery:
		"beam":
			var width := size * (0.72 + sin(p * PI) * 0.38) * maxf(0.02 if physical else 0.12, fade)
			if physical: width *= lerpf(0.32, 1.0, smoothstep(0.0, 0.34, p))
			_line(core, Vector3.ZERO, Vector3.FORWARD * front, width * (0.50 if physical else 1.0))
			var envelope := 1.70 if physical else 2.50
			_line(wakes[0], Vector3.ZERO, Vector3.FORWARD * front, width * (envelope + 0.21 * sin(p * 29.0)))
		"phase":
			var length := front / float(packets.size())
			for i in packets.size():
				var segment_tip := length * (i + 1)
				var gap := length * (0.08 + 0.55 * pow(sin(p * 11.0 - i * 0.72), 2.0))
				var start := Vector3.FORWARD * maxf(0.0, length * i + gap)
				_line(packets[i], start, Vector3.FORWARD * segment_tip, size * fade)
				_line(wakes[i], start, Vector3.FORWARD * segment_tip, size * fade * 2.22)
		"arc":
			_follow_arc(p, maxf(0.02 if physical else 0.1, fade), front)
		_:
			_fly_packets(p)


func _follow_arc(p: float, fade: float, front: float) -> void:
	var layers := 2 if style.branches == 6 and arcs.size() > 6 else 1
	var segments := arcs.size() / layers
	var end := Vector3.FORWARD * front
	core.hide()
	for layer in layers:
		var start := Vector3.ZERO
		for i in segments:
			var f := float(i + 1) / float(segments)
			var wiggle := sin(PI * f) * size * (6.0 + 5.0 * layer) * (0.48 if minimal else 1.0)
			var landing := end * f + Vector3(sin(i * 3.8 + p * 29.0 + layer) * wiggle,
				cos(i * 4.1 + p * 23.0 + layer) * wiggle, 0)
			_line(arcs[layer * segments + i], start, landing, size * fade * (1.0 if layer == 0 else 0.57))
			start = landing


func _fly_packets(p: float) -> void:
	for i in packets.size():
		var delay := style.stagger * i
		var visible_progress := clampf((p - delay) / (1.0 - delay), 0.0, 1.0)
		var progress := pow(visible_progress, style.thrust_curve)
		if physical and style.delivery == "rail":
			progress = pow(visible_progress, 0.82 if style.impact == "shock" else 0.94)
		var distance := reach * progress
		var lane := i - float(packets.size() - 1) * 0.5
		var spread := sin(progress * PI)
		var arc := style.arc_height * (0.45 if minimal else 1.0)
		var lateral := Vector3(lane * arc * 0.92, arc * (0.7 + lane * 0.18), 0.0)
		var point := lateral * spread + Vector3.FORWARD * distance
		var tangent := (Vector3.FORWARD * reach + lateral * (PI * cos(progress * PI))).normalized()
		var packet := packets[i]
		if style.delivery in ["pulse", "rail"]:
			var length := style.trail_length * (1.0 if style.delivery == "pulse" else 0.58)
			var rear := Vector3(point.x, point.y, -maxf(0.0, distance - length))
			_line(packet, rear, point, size)
		else:
			packet.position = point
			var width := size * (3.4 if style.delivery == "orb" else 2.1)
			packet.scale = Vector3(width, width, width * (1.0 if style.delivery == "orb" else 2.25))
			if resource_motion == "materials":
				packet.rotation = Vector3(0.35 + progress, lane, lane + progress * 2.0)
				packet.scale = Vector3(width, width * 0.70, width * 1.15)
			elif resource_motion == "crew":
				packet.rotation.x = PI * 0.5
				packet.scale = Vector3.ONE * width * (1.6 + 0.65 * spread)
			if packet.mesh == dart:
				if physical: packet.quaternion = Quaternion(Vector3.UP, tangent)
				else: packet.rotation.x = -PI * 0.5
				packet.scale = Vector3(width, width * (3.4 if style.delivery == "guided" else 2.45), width)
		packet.visible = p > delay and p < 1.0
		if i >= wakes.size(): continue
		var wake_length := style.trail_length
		if physical and style.delivery == "guided":
			wake_length *= lerpf(0.32, 1.18, smoothstep(0.0, 0.66, progress))
		elif physical and style.delivery == "orb":
			wake_length *= 0.74 + 0.13 * sin(progress * TAU)
		var rear := point - (tangent if physical else Vector3.FORWARD) * minf(distance, wake_length)
		_line(wakes[i], rear, point, size * (2.25 if style.delivery in ["pulse", "rail"] else 0.92))
		wakes[i].visible = packet.visible


func _line(part: MeshInstance3D, start: Vector3, end: Vector3, width: float) -> void:
	var segment := end - start
	part.visible = segment.length_squared() > 0.00001
	if not part.visible: return
	part.position = (start + end) * 0.5
	part.quaternion = Quaternion(Vector3.UP, segment.normalized())
	part.scale = Vector3(width, segment.length(), width)


static func projectile_sound(id: StringName) -> StringName:
	return PROFILES.get(id, PROFILES[BEAM])[1]
