extends RefCounted
## A lens move borrowed from BattleCinematicDirector for one ordered exchange.
## Sampled only by the existing weapon and consequence tweens. No private clock.
const Framing = preload("res://scripts/presentation/cameras/camera_framing.gd")

var active := false
var phase := "establishing"
var recipe := "Hold"
var subject := ""
var rest := Transform3D.IDENTITY
var _host: Node
var _backdrop: Transform3D
var _lens: float
var _aspect: float
var _speed_profile: int
var _previous := ""
var _alternate := false
var _angle := Vector2.ZERO
var _from := Vector2.ZERO
var _to := Vector2.ZERO
var _pivot := Vector3.ZERO
var _axis := Vector3.ZERO
var _corners := PackedVector3Array()
var _limits := PackedVector2Array()
var _remaining := 0
var _consequence := ""
var _recipient := ""
var _returning := false
var charge_progress := 0.0
var recovery_progress := 0.0
var _lane := 0.0
var _shift := 0.0
var _prepared := false


func acquire(host: Node, region: Rect2, bounds: Dictionary, profile: int, events: Array[Dictionary]) -> bool:
	if active or host.active or host.exiting or not host.allowed() or not region.has_area(): return false
	_remaining = 0
	for event in events:
		if event.kind == "attack": _remaining += 1
	if not _remaining or not region.has_point(Vector2(0.5, 0.5)): return false # Utility leaves the gameplay view and drift untouched.
	_host = host
	rest = host.camera.global_transform
	_backdrop = host.backdrop.transform
	_lens = host.camera.fov
	_aspect = host.view.size.aspect()
	_speed_profile = profile
	_corners.clear()
	_limits.clear()
	var centers := PackedVector3Array()
	for ship: Node3D in [host.player, host.enemy]:
		if not bounds.has(ship): return false
		var box: AABB = bounds[ship]
		centers.append(ship.to_global(box.get_center()))
		if not _cache(ship, box, region): return false
		if is_instance_valid(ship.shield) and ship.shield_strength > 0:
			if not _cache(ship.shield, ship.shield.get_aabb(), region): return false
	_pivot = centers[0].lerp(centers[1], 0.5)
	_axis = centers[0].direction_to(centers[1])
	# Leave axial pursuit presets alone. Turning past the pair would reverse the read.
	if absf(rest.basis.x.dot(_axis)) < 0.36: return false
	# Leave a clear path from the inboard edge of the enemy silhouette
	# when the existing played-card lane occupies its side of the frame.
	_lane = 0.0
	_shift = 0.0
	_prepared = false
	var card: Control = host.board.get_node("CardMotion").action_card
	if profile > 0 and is_instance_valid(card) and card.has_meta(&"enemy_linger"):
		var edge: float = (card.position.x - host.view.position.x) / host.view.size.x
		var point := rest.affine_inverse() * centers[1]
		var width := -2.0 * point.z * _aspect * tan(deg_to_rad(_lens * 0.5))
		if width > 0.0 and edge > 0.5:
			_lane = clampf(point.x - (edge - 0.515) * width, 0.0, width * 0.11)
	active = true
	_angle = Vector2.ZERO
	_returning = false
	recovery_progress = 0.0
	phase = "establishing"
	recipe = "Hold"
	subject = ""
	return true


func _cache(node: Node3D, box: AABB, region: Rect2) -> bool:
	var original := Framing.screen_bounds(rest, _lens, _aspect, node.global_transform, box, _host.camera.near)
	if not original.has_area(): return false
	# Preserve any intentional crop in the original preset, separately per envelope.
	var safe := region.merge(original).grow(0.002)
	var tangent := tan(deg_to_rad(_lens * 0.5))
	var extent := Vector2(_aspect, 1.0) * tangent
	_limits.append((safe.position * 2.0 - Vector2.ONE) * extent)
	_limits.append((safe.end * 2.0 - Vector2.ONE) * extent)
	for i in 8: _corners.append(node.to_global(box.get_endpoint(i)))
	return true


# Share the last consequence and recovery windows without extending either.
func append_hold(tween: Tween, cue: String, seconds: float) -> void:
	const SPLIT := 0.60
	match cue:
		"payment": tween.tween_method(anticipate, 0.0, 1.0, seconds)
		"last":
			tween.tween_interval(seconds * 0.30)
			tween.tween_method(settle, 0.0, SPLIT, seconds * 0.70)
		"recovery": tween.tween_method(settle, SPLIT if _returning else 0.0, 1.0, seconds)
		_: tween.tween_interval(seconds)


func anticipate(t: float) -> void:
	if not active or _lane == 0.0: return
	_prepared = true
	_shift = _lane * smoothstep(0.0, 1.0, t * 0.48)
	_apply(_angle)


func prepare(event: Dictionary, events: Array[Dictionary], source: String, delivery: String) -> void:
	if not active: return
	_remaining -= 1
	subject = source
	_recipient = event.side
	phase = "preparation"
	charge_progress = 0.0
	_from = _angle
	_consequence = "guard"
	var hull := 0
	for i in range(int(event.index) + 1, events.size()):
		var beat := events[i]
		if beat.kind == "attack": break
		if beat.side != _recipient: continue
		if beat.kind == "shield_absorption": _consequence = "collapse" if beat.after == 0 else "absorption"
		if beat.kind == "hull_damage" and beat.amount < 0:
			hull -= int(beat.amount)
			_consequence = "overflow" if _consequence == "collapse" else "penetration"
	var reaction: bool = event.get("cause") == "trap"
	var heavy: bool = -event.requested >= 12 or delivery == "beam"
	var major := reaction or heavy or hull >= 7 or _consequence in ["collapse", "overflow"]
	recipe = "Counter" if reaction else ("Guided arc" if delivery == "guided" else (
		"Beam line" if delivery == "beam" else ("Broadside" if major else "Exchange")))
	if _from.is_zero_approx():
		_alternate = not _alternate if _previous == recipe else false
		_previous = recipe
	var weight := 1.0 if major else (0.44 if hull > 0 else 0.24)
	if _consequence == "guard": weight = 0.18
	var gain: float = [0.12, 0.68, 0.94][_speed_profile]
	if _consequence == "absorption": gain *= 0.74
	elif _consequence == "overflow": gain *= 1.06
	var direction := signf(rest.basis.x.dot(_axis)) * (1.0 if source == "player" else -1.0)
	var pitch := 8.0 if delivery == "guided" else (2.5 if delivery == "beam" else 5.0)
	if _alternate: pitch *= 0.48
	_to = Vector2(direction * (7.5 if _alternate else 10.0), -pitch) * deg_to_rad(weight * gain)
	if _speed_profile == 0 and not major: _to = Vector2.ZERO


func sample(progress: float, flying: bool, origin: Vector3, endpoint: Vector3) -> void:
	if not active: return
	if not flying: charge_progress = progress
	phase = ("launch" if progress < 0.12 else "delivery") if flying else "preparation"
	# One continuous arc, leaning into the receiving side as travel completes.
	var t := 0.34 + progress * 0.66 if flying else progress * 0.34
	if flying and progress > 0.5: subject = _recipient
	if _lane > _shift:
		var start := 0.48 if _prepared else 0.0
		_shift = _lane * smoothstep(0.0, 1.0, lerpf(start, 1.0, minf(t * 2.2, 1.0)))
	_apply(_from.lerp(_to, smoothstep(0.0, 1.0, t)), origin, endpoint)


func contact() -> void:
	if not active: return
	subject = _recipient
	phase = "contact"


func consequence(kind: String) -> void:
	if not active or phase not in ["contact", "absorption", "collapse"]: return
	if kind in ["shield_absorption", "hull_damage", "mitigation", "armor_prevention"]:
		phase = "collapse" if kind == "shield_absorption" and _consequence == "overflow" else _consequence


func settle(t: float) -> void:
	if not active or _remaining > 0 or phase in ["establishing", "preparation"]: return
	if not _returning:
		_from = _angle
		_returning = true
	phase = "recovery"
	recovery_progress = t
	var weight := 1.0 - smoothstep(0.0, 1.0, t)
	_shift = _lane * weight
	_apply(_from * weight)


func _apply(angle: Vector2, origin := Vector3.INF, endpoint := Vector3.INF) -> void:
	_angle = angle
	var orbit := Basis(Vector3.UP, angle.x) * Basis(rest.basis.x, angle.y)
	var pose := Transform3D(orbit * rest.basis, _pivot + orbit * (rest.origin - _pivot))
	# Minimal dolly along the optical axis to fit the rotated silhouettes.
	# Each side plane is linear in depth. No iterative solve or mesh queries.
	pose.origin += pose.basis.x * _shift
	var inverse := pose.affine_inverse()
	var pull := 0.0
	for i in range(0, _limits.size(), 2):
		var low := _limits[i]
		var high := _limits[i + 1]
		for j in 8:
			var p := inverse * _corners[i * 4 + j]
			pull = maxf(pull, _clearance(p, low, high))
	if origin.is_finite() and endpoint.is_finite():
		pull = maxf(pull, _clearance(inverse * origin, _limits[0], _limits[1]))
		pull = maxf(pull, _clearance(inverse * endpoint, _limits[0], _limits[1]))
	pose.origin += pose.basis.z * pull
	_host._set_camera(pose, _lens)


func _clearance(p: Vector3, low: Vector2, high: Vector2) -> float:
	var x := p.x / (low.x if p.x < 0 else high.x)
	var y := -p.y / (low.y if p.y > 0 else high.y)
	return p.z + maxf(_host.camera.near, maxf(x, y))


func release() -> void:
	if not active: return
	active = false
	phase = "establishing"
	subject = ""
	if is_instance_valid(_host.camera) and _host.camera.is_inside_tree():
		_host.camera.global_transform = rest
		_host.camera.fov = _lens
		_host.backdrop.transform = _backdrop
