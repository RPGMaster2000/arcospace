extends RefCounted
## Bind a shot to the launch hardpoint and a point on the moving recipient.
## Trace authored Hull geometry once. Read the fitted shield analytically as
## it moves, and keep the Hull contact available for later overflow.
const VFX = preload("res://scripts/effects/imported_combat_vfx.gd")

var source: Node3D
var target: Node3D
var muzzle: Marker3D
var hull: Node3D
var shield_intercept: bool
var fixed_origin: Vector3
var reflecting_surface: Node3D
var hull_local := Vector3.INF


func _init(actor: Node3D, recipient: Node3D, intercept: bool, reaches_hull: bool, origin_override := Vector3.INF) -> void:
	source = actor
	target = recipient
	fixed_origin = origin_override
	shield_intercept = intercept
	if fixed_origin.is_finite():
		reflecting_surface = source.get_node_or_null("Shield") as Node3D
		if reflecting_surface != null: fixed_origin = reflecting_surface.to_local(fixed_origin)
	else:
		muzzle = VFX.muzzle_marker(source, target)
	hull = target.get_node_or_null("Body/Hull") as Node3D
	if hull != null and (not shield_intercept or reaches_hull):
		hull_local = hull.to_local(VFX.weapon_endpoint(origin(), target, false, true))


func origin() -> Vector3:
	if fixed_origin.is_finite():
		return reflecting_surface.to_global(fixed_origin) if is_instance_valid(reflecting_surface) else fixed_origin
	if is_instance_valid(muzzle): return muzzle.global_position
	return VFX.hull_muzzle(source, target)


func hull_point() -> Vector3:
	return hull.to_global(hull_local) if is_instance_valid(hull) and hull_local.is_finite() else Vector3.INF


func endpoint(from: Vector3) -> Vector3:
	if shield_intercept: return VFX.weapon_endpoint(from, target)
	var point := hull_point()
	return point if point.is_finite() else VFX.beam_origin(target)
