extends RefCounted
# Presentation-only adapter. BattleEffects owns duration and cancellation.
const HIT = preload("res://third_party/combat_vfx/binbun/StylizedHitFX/effects/hit/vfx_hit_01.tscn")
const Impact := preload("res://scripts/effects/weapon_impact.gd")
const Style := preload("res://scripts/effects/weapon_style.gd")

static func hull_hit(ship: Node3D, seconds: float, point := Vector3.INF,
		incoming := Vector3.ZERO, magnitude := 4, compact := false, style: Style = null,
		directed := false) -> Node3D:
	var camera: Camera3D = ship.get_viewport().get_camera_3d()
	# Put a small flash on the camera-facing surface, rather than inside the hull.
	var hull := ship.get_node_or_null("Body/Hull") as MeshInstance3D
	var center: Vector3 = hull.global_position if hull != null else ship.global_position
	var radius: float = 0.3
	if hull != null:
		radius = hull.get_aabb().size.length() * hull.global_basis.get_scale().length() / sqrt(3.0) * 0.25
	var direction: Vector3 = (camera.global_position - center).normalized() if camera != null else Vector3.FORWARD
	var response := clampf(0.61 + sqrt(float(maxi(magnitude, 0))) * 0.17, 0.62, 1.65)
	var extent := clampf(radius * 0.58, 0.17, 0.62) * response
	var outward := -incoming.normalized() if not incoming.is_zero_approx() else direction
	var up := Vector3.RIGHT if absf(outward.dot(Vector3.UP)) > 0.99 else Vector3.UP
	var contact := center + direction * radius if not point.is_finite() else point
	if style != null:
		var accent := Impact.new()
		accent.name = "ProfileHullImpact"
		var anchor := ship.get_node_or_null("Body") if directed else ship
		anchor.add_child(accent)
		accent.global_position = contact + outward * 0.025
		accent.look_at(accent.global_position + outward, up)
		var scale_gain := 3.2 if style.impact == "torpedo" else 2.45
		accent.configure(style.impact, style.tint, style.secondary, extent * scale_gain, compact, directed)
		return accent
	var effect: Node3D = HIT.instantiate()
	effect.name = "ImportedHullHit"
	effect.set("autoplay", false)
	effect.set("one_shot", true)
	ship.add_child(effect)
	effect.global_position = contact
	effect.scale = Vector3.ONE * extent
	effect.look_at(effect.global_position + outward, up)
	for node in effect.find_children("*", "Node", true, false):
		if node is Light3D: node.visible = false
		if node is AudioStreamPlayer3D: node.stream = null
		if node is GeometryInstance3D: node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if node is GPUParticles3D:
			node.amount = mini(node.amount, 3 if compact else mini(10, 4 + magnitude / 3))
			node.one_shot = true
	effect.set("proximity_fade", false)
	effect.set("light_energy", 0.0)
	effect.set("emission", 0.8)
	# The 1.6-second source animation includes an idle tail; particles last 0.7s.
	effect.set("speed_scale", 0.7 / maxf(seconds, 0.05))
	# Use the animation directly: the vendor play() coroutine outlives cancelled hits.
	effect.get_node("AnimationPlayer").play("main")
	return effect


const BEAM = preload("res://third_party/combat_vfx/binbun/BeamFX/effects/base/base_beam_vfx.tscn")

static func beam(actor: Node3D, target: Node3D, intercept := -1, authored_muzzle := false) -> Node3D:
	var effect: Node3D = BEAM.instantiate()
	effect.name = "ImportedBeam"
	actor.get_parent().add_child(effect)
	# Vendor geometry/shaders are reused; particles, flares, impact ball and audio
	# are unnecessary here because BattleEffects already owns impact feedback.
	effect.set_physics_process(false)
	# Keep Binbun core and animated outer shader: disable only costly extras.
	effect.set("primary_color", Color(0.78, 0.96, 1.0))
	effect.set("secondary_color", Color(0.17, 0.64, 1.0))
	effect.set("tertiary_color", Color(0.08, 0.32, 0.92))
	effect.set("emission", 1.7)
	effect.set("beam_radius", 0.075)
	effect.set("pulse_strength", 0.025)
	var core: CylinderMesh = effect.get_node("BeamPivot/BeamScalor/BeamCore").mesh
	core.radial_segments = 12
	core.rings = 1
	for node in effect.find_children("*", "Node", true, false):
		if node is Light3D: node.visible = false
		if node is AudioStreamPlayer3D:
			node.stop()
			node.stream = null
		if node is GPUParticles3D:
			node.emitting = false
			node.visible = false
			node.process_mode = Node.PROCESS_MODE_DISABLED
		if node is GeometryInstance3D:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Small muzzle flash and animated outer shell add visual identity while
	# vendor flares, particles, audio and impact remain disabled on mobile.
	for path in ["BeamPivot/BeamFlare1", "BeamPivot/BeamFlare2", "BeamEndPivot"]:
		effect.get_node(path).hide()
	effect.get_node("BeamStart").scale = Vector3.ONE * 0.42
	update_beam(effect, actor, target, 0.0, intercept, authored_muzzle)
	return effect


static func beam_origin(ship: Node3D) -> Vector3:
	var hull := ship.get_node_or_null("Body/Hull") as Node3D
	return hull.global_position if hull != null else ship.global_position


## Markers can be placed under the moving Body. Choose the most target-facing marker.
static func muzzle_origin(ship: Node3D, target: Node3D) -> Vector3:
	var mount := muzzle_marker(ship, target)
	return mount.global_position if is_instance_valid(mount) else hull_muzzle(ship, target)


static func muzzle_marker(ship: Node3D, target: Node3D) -> Marker3D:
	var center := beam_origin(ship)
	var facing := center.direction_to(beam_origin(target))
	var weapons := ship.get_node_or_null("Body/WeaponMuzzles")
	var mark: Marker3D
	if weapons != null:
		var best := -INF
		for node in weapons.get_children():
			if node is Marker3D:
				var score: float = (node.global_position - center).dot(facing)
				if score > best:
					mark = node
					best = score
	return mark


static func hull_muzzle(ship: Node3D, target: Node3D) -> Vector3:
	var center := beam_origin(ship)
	var aim := beam_origin(target)
	var hull := ship.get_node_or_null("Body/Hull") as MeshInstance3D
	if hull == null or hull.mesh == null: return center
	var bounds := hull.get_aabb()
	var outside := hull.to_local(aim)
	var contact: Variant = bounds.intersects_segment(outside, bounds.get_center())
	if contact is Vector3:
		var point := hull.to_global(contact)
		return point + point.direction_to(aim) * 0.023
	return center


static func weapon_endpoint(origin: Vector3, target: Node3D, intercept := true, hull_surface := false) -> Vector3:
	var aim := beam_origin(target)
	if intercept and target.has_method("shield_contact_from"):
		return target.shield_contact_from(origin, aim)
	if hull_surface:
		if target.has_method("authored_hull_contact"):
			var authored: Vector3 = target.authored_hull_contact(origin, aim)
			if authored.is_finite(): return authored
		var hull := target.get_node_or_null("Body/Hull") as MeshInstance3D
		if hull != null and hull.mesh != null:
			var bounds := hull.get_aabb()
			var contact: Variant = bounds.intersects_segment(hull.to_local(origin), bounds.get_center())
			if contact is Vector3: return hull.to_global(contact)
	return aim


static func update_beam(effect: Node3D, actor: Node3D, target: Node3D, progress: float,
		intercept := -1, authored_muzzle := false) -> Vector3:
	if not is_instance_valid(actor) or not is_instance_valid(target): return Vector3.ZERO
	effect.global_position = muzzle_origin(actor, target) if authored_muzzle else beam_origin(actor)
	var shield_active: bool = intercept == 1 if intercept >= 0 else (
		target.has_method("shield_contact_from") and target.get("shield_strength") > 0)
	var endpoint := weapon_endpoint(effect.global_position, target, shield_active, authored_muzzle)
	if effect.global_position.distance_squared_to(endpoint) < 0.0001:
		effect.hide()
		return endpoint
	effect.get_node("BeamPivot").look_at(endpoint)
	effect.get_node("BeamPivot/BeamScalor").scale.z = effect.global_position.distance_to(endpoint)
	effect.call("_set_shader_param", "combat_opacity", 1.0 - smoothstep(0.65, 1.0, progress))
	return endpoint
