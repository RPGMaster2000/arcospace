extends Node3D
## Short, presentation-only effects sourced from already-resolved combat events.
## No collisions, gameplay RNG, damage, lighting or independent particle clocks.
const Optics = preload("res://scripts/effects/weapon_optics.gd")
const Imported = preload("res://scripts/effects/imported_combat_vfx.gd")
const Weapon = preload("res://scripts/effects/weapon_presentation.gd")
const Impact = preload("res://scripts/effects/weapon_impact.gd")
const Catalogue = preload("res://resources/presentation/combat_weapons.tres")
const Rocks = preload("res://scripts/presentation/star_system/asteroid_fields.gd")
const Turret = preload("res://scripts/presentation/star_system/turret_presentation.gd")

const STYLES := {
	"ion": ["arc", Color("6dc9ff")],
	"metal": ["shatter", Color("ffc483")],
	"psionic": ["exotic", Color("ce8bff")],
	"solar": ["shock", Color("ffc477")],
	"solar_restore": ["shock", Color("6fddff")],
	"rift": ["exotic", Color("ac9bff")],
	"supply": ["shock", Color("8bddb1")],
	"shield": ["shock", Color("69e2ff")],
	"production": ["arc", Color("6ce8bd")],
	"jam": ["arc", Color("ed7798")],
}

var kind := ""
var flight_start := Vector3.ZERO
var flight_end := Vector3.ZERO
var hit := true
var reduced := false
var pulse: Node3D
var rock: MeshInstance3D
var orb: MeshInstance3D
var turret: Node3D
var projectile: Node3D
var camera_basis := Basis.IDENTITY
var radius := 1.0
var ink := Color.WHITE
var seconds := 0.42
var _center := Vector3.ZERO
var _pulse_at := Vector3.ZERO


func setup(event: String, target: Node3D, source: Node3D, details: Dictionary,
		compact: bool, minimal: bool) -> void:
	kind = event
	hit = details.get("hit", true)
	reduced = minimal
	var camera := target.get_viewport().get_camera_3d()
	if camera != null: camera_basis = camera.global_basis.orthonormalized()
	_center = Imported.beam_origin(target)
	var hull := target.get_node_or_null("Body/Hull") as MeshInstance3D
	if hull != null and hull.mesh != null:
		radius = clampf(hull.get_aabb().size.length() * hull.global_basis.get_scale().length() * 0.22, 0.48, 1.6)
	var span := clampf(_center.distance_to(Imported.beam_origin(source)), 5.0, 14.0)
	var up := camera_basis.y.normalized()
	var right := camera_basis.x.normalized()
	var front := camera_basis.z.normalized()
	var side_sign := -1.0 if details.get("side") == "player" else 1.0
	flight_start = _center + up * span * 0.53 - right * side_sign * span * 0.52 + front * 0.6
	flight_end = Imported.weapon_endpoint(flight_start, target, details.get("intercept", false), true)
	_pulse_at = flight_end
	match kind:
		"asteroid":
			seconds = 0.48
			ink = Color("ffc287")
			if not hit:
				# Keep both ends on the same lateral side: the entire miss path
				# clears the ship rather than crossing it and emerging behind.
				flight_start = _center + right * side_sign * radius * 2.4 + up * span * 0.53 + front * radius * 0.6
				flight_end = _center + right * side_sign * radius * 2.9 - up * span * 0.30 + front * radius * 0.6
			if not reduced:
				rock = MeshInstance3D.new()
				rock.mesh = Rocks.rock_mesh()
				rock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				rock.scale = Vector3(1.05, 0.68, 0.90) * radius * 0.46
				add_child(rock)
				orb = _orb(Color("b59a8a"), 0.22, 0.5)
				orb.scale = Vector3.ONE * radius * 1.05
			if hit: _make_pulse("blast", ink, radius * 0.86, compact)
		"friendly_turret", "allied_fleet", "scheduled_fire", "nebula_miss":
			seconds = 0.43
			ink = Color("78dcea") if kind == "allied_fleet" else Color("ffc987")
			var style = Catalogue.styles[&"laser_pulse"] if kind == "allied_fleet" else Catalogue.styles[&"railgun"]
			if kind == "scheduled_fire":
				style = Catalogue.for_identity(str(details.get("source", "")))
				if style.delivery == "local": style = Catalogue.styles[&"railgun"]
				flight_start = Imported.beam_origin(source) + up * radius * 1.45 + front * radius * 0.40
				flight_end = Imported.weapon_endpoint(flight_start, target, details.get("intercept", false), true)
				_pulse_at = flight_end
				if not reduced and str(details.get("source", "")).ends_with("142_automated_turret.tres"):
					turret = Turret._model()
					turret.name = "AutomatedTurret"
					add_child(turret)
					turret.global_position = flight_start - up * 0.30
					turret.scale = Vector3.ONE * 0.62
					if not turret.global_position.is_equal_approx(flight_end):
						turret.look_at(flight_end, Vector3.UP, true)
			elif kind == "nebula_miss":
				ink = Color("b99aff")
				flight_start = Imported.muzzle_origin(source, target)
				flight_end = _center + up * radius * 2.6 + right * side_sign * radius * 1.5
				hit = false
				style = Catalogue.styles[&"laser_pulse"]
			if not reduced:
				var shot := Weapon.new()
				projectile = shot
				add_child(shot)
				shot.configure({"style": style, "family": style.family, "color": ink,
					"magnitude": details.get("magnitude", 5), "scale": 1.55}, compact)
			if hit: _make_pulse("shock", ink, radius * 0.77, compact)
			elif reduced:
				_pulse_at = flight_end
				_make_pulse("arc", ink, radius * 0.55, true)
		_:
			var style: Array = STYLES.get(kind, STYLES.supply)
			ink = details.get("color", style[1])
			_pulse_at = _center + front * radius * 0.71
			seconds = 0.52 if kind in ["ion", "metal", "psionic", "solar", "rift"] else 0.39
			_make_pulse(style[0], ink, radius * (1.7 if kind in ["ion", "metal", "psionic", "solar", "rift"] else 1.1), compact)
			if kind == "solar" and not reduced:
				orb = _orb(ink, 0.48, 0.18)
				orb.scale = Vector3(radius * 4.0, radius * 2.0, radius * 4.0)
	set_meta("event_kind", kind)
	set_meta("hit", hit)
	set_meta("flight_end", flight_end)
	advance(0.0)


func _orb(tint: Color, core: float, gain: float) -> MeshInstance3D:
	var material := Optics.layer(Optics.ORB, tint, tint.lightened(0.48))
	material.set_shader_parameter("core", core)
	material.set_shader_parameter("gain", gain)
	material.set_shader_parameter("rays", 0.1)
	var node := Optics.quad(material)
	add_child(node)
	return node


func _make_pulse(treatment: String, tint: Color, extent: float, compact: bool) -> void:
	var effect := Impact.new()
	pulse = effect
	add_child(effect)
	effect.global_transform = Transform3D(camera_basis, _pulse_at)
	effect.configure(treatment, tint, tint.lightened(0.52), extent * (0.72 if reduced else 1.0), compact or reduced)


func advance(progress: float) -> void:
	var flying := kind in ["asteroid", "friendly_turret", "allied_fleet", "scheduled_fire", "nebula_miss"]
	var contact := 0.65 if flying and not reduced else 0.0
	var flight := clampf(progress / maxf(contact, 0.01), 0.0, 1.0)
	if is_instance_valid(rock):
		rock.global_position = flight_start.lerp(flight_end, flight)
		rock.rotation = Vector3(flight * 3.2, flight * 1.8, flight * 2.1)
		rock.visible = flight < 1.0
	if is_instance_valid(orb):
		if kind == "asteroid":
			orb.global_position = flight_start.lerp(flight_end, flight) + (flight_start - flight_end).normalized() * radius * 0.6
			orb.visible = flight < 1.0
		else:
			orb.global_position = _center + camera_basis.z * radius * 0.85 + camera_basis.y * lerpf(radius * 2.2, -radius * 1.2, progress)
		orb.material_override.set_shader_parameter("fade", sin(PI * (progress if kind == "solar" else flight)) * 0.85)
	if is_instance_valid(projectile):
		projectile.visible = flight < 1.0
		if projectile.visible: projectile.update_discharge(flight_start, flight_end, flight)
	if is_instance_valid(turret): turret.visible = progress < 0.90
	if is_instance_valid(pulse):
		pulse.visible = progress >= contact
		if pulse.visible: pulse.advance(clampf((progress - contact) / (1.0 - contact), 0.0, 1.0))
