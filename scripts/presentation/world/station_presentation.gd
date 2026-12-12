extends Node3D
## Mount on a model, or use as a stand-alone landmark. The caller owns
## placement, camera distance and game state.

const Profile = preload("res://scripts/presentation/world/structure_profile.gd")
const Assembly = preload("res://scripts/presentation/world/industrial_assembly.gd")
const POD := "res://third_party/kenney_station_details/container-wide.glb"
const PIPE := "res://third_party/kenney_station_details/pipe-bend.glb"
const PANEL := "res://third_party/kenney_station_details/structure-panel.glb"
const FORMS := {
	"trading_outpost": Profile.Form.TRADE, "fuel_depot": Profile.Form.TRADE,
	"research_station": Profile.Form.RESEARCH, "sensor_relay": Profile.Form.RESEARCH,
	"mining_operation": Profile.Form.EXTRACTION,
	"distress_signal": Profile.Form.DEFENSE,
}
const COLOURS := [
	[Color("405b60"), Color("eab471")],
	[Color("3c566d"), Color("91e4ff")],
	[Color("665240"), Color("ffac51")],
	[Color("424953"), Color("f79272")],
	[Color("44535d"), Color("f9bb79")],
]
static var _palette: Dictionary = {}
static var _profiles: Dictionary = {}
@export var profile: Profile
@export var compact := false
@export var fittings_only := false
var _ring: Node3D


func _ready() -> void:
	if profile == null: profile = preset(Profile.Form.RESEARCH)
	var palette := materials(profile)
	var main := Assembly.new()
	var fittings := Assembly.new()
	var radius := profile.ring_radius
	if not fittings_only:
		main.box(Vector3.ZERO, Vector3(0.57, 0.56, profile.spine_length * 2.55), palette.armour)
		main.box(Vector3(0, 0.33, 0), Vector3(0.43, 0.24, profile.spine_length * 1.62), palette.alloy)
		main.box(Vector3(0, -0.29, -0.24), Vector3(0.48, 0.16, profile.spine_length * 1.40), palette.inset)
		for end in [-1, 1]:
			var fore := Vector3(0, 0.02, end * profile.spine_length * 1.10)
			main.box(fore, Vector3(0.71, 0.34, 0.37), palette.inset)
			main.box(fore + Vector3(0, 0.18, 0), Vector3(0.47, 0.04, 0.17), palette.light)
		_build_frame(main, fittings, palette)
		_ring = _build_ring(palette, radius)
		# Markers represent the berth plane and two safe staging points.
		_anchor("DockingPort", Vector3(0, 0, profile.spine_length * 1.48))
		_anchor("DockingApproach", Vector3(0, 0, profile.spine_length * 2.65))
		_anchor("DepartureAnchor", Vector3(0, 0.18, profile.spine_length * 2.8))
	else:
		for side in [-1, 1]:
			main.box(Vector3(side * 0.82, 0.20, 0.28), Vector3(0.14, 0.06, 0.38), palette.light)
			if not compact:
				_add_kit(fittings, POD, Vector3(side * 0.95, 0.10, 0.26), Vector3.ONE * 0.36, palette.alloy)
		_anchor("DockingPort", Vector3(0, 0.12, 1.58))
		_anchor("DockingApproach", Vector3(0, 0.12, 3.05))
		_anchor("DepartureAnchor", Vector3(0, 0.30, 3.22))
	main.mount(self, "StationFrame")
	if not compact: fittings.mount(self, "ServiceFittings")


func _build_frame(main: Assembly, fittings: Assembly, palette: Dictionary) -> void:
	var radius := profile.ring_radius
	var count := 4 if profile.form in [Profile.Form.EXTRACTION, Profile.Form.DEFENSE, Profile.Form.ORBITAL_RING] else 3
	for i in count:
		var a := TAU * float(i) / float(count)
		var radial := Vector3(cos(a), 0, sin(a))
		main.between(radial * 0.19, radial * (radius - 0.15), 0.19, 0.26, palette.armour)
		main.box(radial * (radius - 0.19), Vector3(0.29, 0.31, 0.43), palette.alloy, Vector3(0, -a, 0))
		main.box(radial * (radius - 0.20) + Vector3.UP * 0.17, Vector3(0.095, 0.035, 0.21), palette.light, Vector3(0, -a, 0))
		if compact: continue
		_add_kit(fittings, POD, radial * 0.68 + Vector3.UP * 0.13, Vector3(0.64, 0.44, 0.57), palette.inset, -a)
		_add_kit(fittings, PIPE, radial * 0.92 + Vector3.UP * 0.14, Vector3.ONE * 0.38, palette.alloy, -a)
	match profile.form:
		Profile.Form.RESEARCH:
			main.box(Vector3(0, 0.65, -0.36), Vector3(0.085, 0.68, 0.085), palette.alloy)
			main.box(Vector3(0, 0.91, -0.35), Vector3(1.02, 0.06, 0.31), palette.inset)
			main.box(Vector3(-0.49, 0.95, -0.35), Vector3(0.075, 0.028, 0.19), palette.light)
		Profile.Form.EXTRACTION:
			for side in [-1, 1]:
				main.box(Vector3(side * 0.52, -0.23, -0.56), Vector3(0.37, 0.43, 1.05), palette.armour)
				main.box(Vector3(side * 0.53, 0.0, -0.54), Vector3(0.18, 0.036, 0.79), palette.light)
		Profile.Form.DEFENSE:
			for side in [-1, 1]:
				main.box(Vector3(side * 0.62, 0.22, -0.31), Vector3(0.46, 0.31, 1.21), palette.armour)
				main.box(Vector3(side * 0.63, 0.40, -0.38), Vector3(0.12, 0.048, 0.58), palette.alloy)
		Profile.Form.ORBITAL_RING:
			main.box(Vector3(0, 0.04, 0), Vector3(radius * 2.50, 0.35, 0.40), palette.armour)
			main.box(Vector3(0, 0.24, 0.06), Vector3(radius * 1.68, 0.055, 0.075), palette.light)


func _build_ring(palette: Dictionary, radius: float) -> Node3D:
	var span := 32 if profile.form == Profile.Form.ORBITAL_RING and not compact else (12 if compact else 20)
	var builder := Assembly.new()
	for i in span:
		var a := TAU * float(i) / float(span)
		var b := TAU * float(i + 1) / float(span)
		var p := Vector3(cos(a), 0, sin(a)) * radius
		var q := Vector3(cos(b), 0, sin(b)) * radius
		builder.between(p, q, 0.105, 0.135, palette.armour)
		if not compact:
			builder.between(p * 0.90 + Vector3.UP * 0.075, q * 0.90 + Vector3.UP * 0.075, 0.052, 0.082, palette.alloy)
			builder.between(p, p * 0.90 + Vector3.UP * 0.075, 0.055, 0.061, palette.inset)
		if i % (3 if compact else 2) == 0:
			builder.between(p.lerp(q, 0.24) + Vector3.UP * 0.062, p.lerp(q, 0.75) + Vector3.UP * 0.062,
				0.04, 0.059, palette.light)
	return builder.mount(self, "OrbitalRail")


func _anchor(title: String, at: Vector3) -> void:
	var anchor := Marker3D.new()
	anchor.name = title
	anchor.position = at
	add_child(anchor)


func pose_activity(seconds: float) -> void:
	if is_instance_valid(_ring) and profile.form != Profile.Form.ORBITAL_RING:
		_ring.rotation.y = seconds * 0.065


func set_world_quality(use_compact: bool) -> void:
	compact = use_compact


static func _add_kit(group: Assembly, asset: String, at: Vector3, extent: Vector3, material: Material, yaw := 0.0) -> void:
	var scene := load(asset) as PackedScene
	if scene != null: group.kit(scene, Transform3D(Basis(Vector3.UP, yaw).scaled_local(extent), at), material)


static func preset(form: Profile.Form) -> Profile:
	if not _profiles.has(form):
		var look := Profile.new()
		look.form = form
		look.armour = COLOURS[form][0]
		look.navigation = COLOURS[form][1]
		look.ring_radius = 1.64 if form == Profile.Form.ORBITAL_RING else (1.21 if form == Profile.Form.EXTRACTION else 1.36)
		look.spine_length = 1.02 if form == Profile.Form.DEFENSE else 1.15
		_profiles[form] = look
	return _profiles[form]


static func materials(look: Profile) -> Dictionary:
	var key := [look.armour, look.inset, look.alloy, look.navigation]
	if not _palette.has(key):
		var light := metal(look.navigation, 0.6)
		light.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		light.albedo_color = look.navigation * 0.88
		_palette[key] = {"armour": metal(look.armour, 0.47), "inset": metal(look.inset, 0.77),
			"alloy": metal(look.alloy, 0.38), "light": light}
	return _palette[key]


static func metal(tint: Color, grain: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	material.roughness = grain
	material.metallic = 0.48
	material.set_meta("shared_structure_material", true)
	return material
