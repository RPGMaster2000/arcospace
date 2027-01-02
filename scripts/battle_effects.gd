extends Node

const Holo = preload("res://scripts/ui/holographic/skin.gd")
const HoloMotion = preload("res://scripts/ui/holographic/motion.gd")

const Preferences = preload("res://scripts/ui/menu_preferences.gd")
const ImportedVFX = preload("res://scripts/effects/imported_combat_vfx.gd")
const TimedFX = preload("res://scripts/effects/timed_battle_fx.gd")
signal timed_feedback_started(kind: String, side: String, hit: bool)
const Weapon = preload("res://scripts/effects/weapon_presentation.gd")
const WeaponImpact = preload("res://scripts/effects/weapon_impact.gd")
const Delivery = preload("res://scripts/effects/weapon_choreography.gd")
const Attachments = preload("res://scripts/effects/weapon_attachments.gd")
const Reaction = preload("res://scripts/effects/ship_reaction.gd")
const BEAM_SECONDS: float = 0.45
const Accent = preload("res://scripts/ui/battle_signal.gd")
const Cue = preload("res://scripts/effects/combat_feedback_cue.gd")
const FeedbackProfile = preload("res://scripts/effects/combat_feedback_profile.gd")
@export var feedback_profile: FeedbackProfile = FeedbackProfile.new()
var cosmetic_cues: Array[Node3D] = []
var feedback_speed := 1.0
var preview_vfx := false
var weapon_generation := 0
var _shield_contacts := {}
var _hull_contacts := {}
var _weapon_jobs: Array[Tween] = []
var reduced_override := -1
signal feedback_started(kind: StringName, side: String, magnitude: int)
var imported_nodes: Array[Node] = []
var active_beam: Node3D
var overdrive_ring: MeshInstance3D
var overdrive_phase := 0.0
var overdrive_family := ""
# Buffer presentation while the card covers the ships. Gameplay callbacks run normally.
var card_covers_ships: bool = false
var card_presentation_elapsed: float = 0.0
var card_presentation_delay: float = 0.0
var card_presentations: Array[Dictionary] = []

func defer_card_presentation() -> void:
	card_covers_ships = true
	card_presentation_elapsed = 0.0
	card_presentation_delay = 0.0

func _process(delta: float) -> void:
	if card_covers_ships: card_presentation_elapsed += delta
	if is_instance_valid(overdrive_ring) and Preferences.ui_motion() > 0:
		overdrive_phase += delta
		var pulse := 1.0 + 0.13 * sin(overdrive_phase * 7.0)
		overdrive_ring.scale = Vector3.ONE * pulse

func reveal_card_presentation() -> void:
	if not card_covers_ships: return
	card_covers_ships = false
	card_presentation_delay = card_presentation_elapsed
	for event in card_presentations:
		_schedule_presentation(event.action, event.offset)
	card_presentations.clear()

func end_card_presentation() -> void:
	card_covers_ships = false
	card_presentation_delay = 0.0
	card_presentations.clear()

func _schedule_presentation(action: Callable, delay: float) -> void:
	if delay <= 0.0:
		action.call()
	else:
		var timeline := _job()
		timeline.tween_interval(delay)
		timeline.tween_callback(action)

func _defer_presentation(action: Callable) -> bool:
	if card_covers_ships:
		card_presentations.append({"action": action, "offset": card_presentation_elapsed})
		return true
	if card_presentation_delay > 0.0:
		# Overflow arriving after a very short card exit gets the same visual shift.
		_schedule_presentation(action, card_presentation_delay)
		return true
	return false

const Sound = preload("res://scripts/audio/sfx.gd")

# RESPONSIBILITY: Animate actual stat changes without modifying game state.
# DOES NOT: Apply card rules, draw cards or advance turns.
# EXTEND: Dispatch committed deltas in play_changes; register all independent tweens with _job.
signal weapon_presented(side: String, kind: String)
signal finished
@export var visual_settings: Resource = preload("res://resources/visual/alpha_visual_settings.tres")
const REPAIR_SHADER = preload("res://shaders/hull_repair.gdshader")
const RIPPLE_SHADER = preload("res://shaders/shield_ripple.gdshader")
const RESOURCES = preload("res://scripts/combat/ship_combat_state.gd").RESOURCES
const PRODUCTION = preload("res://scripts/combat/ship_combat_state.gd").PRODUCTION
const COLORS = [Color(1, 0.35, 0.2), Color(0.25, 0.8, 1), Color(0.5, 1, 0.3)]
## TUNE: Set false to skip stat-change animations.
@export var enabled: bool = true
## Experimental imported hull-hit flash; disable for a direct performance comparison.
@export var imported_hits_enabled: bool = true
# Optional presentation targets; defaults preserve the original 2D board.
@export var player_ship_path: NodePath = NodePath("PlayerShip")
@export var enemy_ship_path: NodePath = NodePath("EnemyShip")
## TUNE: Seconds between each integer when resources count up; smaller = faster.
var count_step_seconds: float:
	get:
		return visual_settings.count_step_seconds
## TUNE: Seconds for ship hit/recoil feedback.
var hit_seconds: float:
	get:
		return visual_settings.hit_seconds
## TUNE: Seconds for the production icon pulse.
var production_seconds: float:
	get:
		return visual_settings.production_seconds
## TUNE: Seconds for the hull repair sweep.
var repair_seconds: float:
	get:
		return visual_settings.repair_seconds
## TUNE: Seconds for shield activation/upgrade; 3D hit ripples are capped at 0.28 seconds.
var shield_seconds: float:
	get:
		return visual_settings.shield_seconds
## TUNE: 2D ship shake distance in pixels; this does not change 3D recoil.
var shake_pixels: float:
	get:
		return visual_settings.shake_pixels
## TUNE: Icon pulse size; 1.07 = 7% larger.
var icon_peak_scale: float:
	get:
		return visual_settings.icon_peak_scale
var shatter_updates: Array[Callable] = []
var busy: bool = false
var cancelling: bool = false
var jobs: int = 0
var counters: Dictionary = {}
var tweens: Array[Tween] = []
var restorations: Array[Callable] = []
var temporary_nodes: Array[Node] = []

func _ready() -> void:
	Preferences.events.battle_vfx_changed.connect(_battle_vfx_changed)


func _battle_vfx_changed(value: bool) -> void:
	_sync_overdrive_ring()
	if value: return
	_clear_ship_impulses()
	clear_cosmetic_cues()
	for node in imported_nodes.duplicate():
		if is_instance_valid(node):
			node.hide()
			_remove(node)
	# Keep registered jobs alive: toggling presentation must not change turn timing.


static func overdrive_ink(family: String) -> Color:
	return {"materials": Color("ffc479"), "energy": Color("6dcaff"), "crew": Color("84f4ab")}.get(family, Color.WHITE)


func set_overdrive_charge(family: String) -> void:
	if family == overdrive_family: return
	overdrive_family = family
	_sync_overdrive_ring()


func _sync_overdrive_ring() -> void:
	if is_instance_valid(overdrive_ring):
		overdrive_ring.hide()
		overdrive_ring.queue_free()
		overdrive_ring = null
	if overdrive_family.is_empty() or not enabled or not Preferences.battle_vfx() or not is_inside_tree():
		return
	var ship := get_parent().get_node_or_null(player_ship_path)
	if not ship is Node3D: return
	var ring := TorusMesh.new()
	ring.inner_radius = 1.48
	ring.outer_radius = 1.55
	ring.rings = 32
	ring.ring_segments = 8
	var ink := overdrive_ink(overdrive_family)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = ink * 1.3
	overdrive_ring = MeshInstance3D.new()
	overdrive_ring.name = "OverdriveChargeRing"
	overdrive_ring.mesh = ring
	overdrive_ring.material_override = material
	overdrive_ring.rotation_degrees = Vector3(12, 0, -18)
	ship.add_child(overdrive_ring)
	overdrive_phase = 0.0


func cancel_preview() -> void:
	var board := get_parent()
	var service := get_node_or_null("/root/Sfx")
	if service != null and board != null: service.stop_space(board)
	if is_instance_valid(board) and board.get("ship_events") != null: board.ship_events.clear()
	if is_instance_valid(board) and is_instance_valid(board.get("cinematic_director")):
		board.cinematic_director.command_camera.release()
	weapon_generation += 1
	_clear_ships_shields()
	_clear_ship_impulses()
	# These timelines belong to the standalone stage; production never calls this.
	for tween in tweens: tween.kill()
	tweens.clear()
	_weapon_jobs.clear()
	jobs = 0
	busy = false
	clear_cosmetic_cues()
	for restore in restorations:
		if restore.is_valid(): restore.call()
	restorations.clear()
	for node in temporary_nodes.duplicate():
		if is_instance_valid(node) and not node.is_queued_for_deletion():
			if node is Node3D: node.hide()
			_remove(node)
	var audio := get_node_or_null("/root/Sfx")
	if audio != null: audio.stop_scope(get_instance_id())


func _clear_ships_shields() -> void:
	_shield_contacts.clear()
	_hull_contacts.clear()
	for path in [player_ship_path, enemy_ship_path]:
		var ship := get_parent().get_node_or_null(path)
		if is_instance_valid(ship) and ship.has_method("clear_shield_effects"): ship.clear_shield_effects()


func _clear_ship_impulses() -> void:
	for path in [player_ship_path, enemy_ship_path]:
		var ship := get_parent().get_node_or_null(path)
		if is_instance_valid(ship) and ship.has_method("clear_combat_impulse"): ship.clear_combat_impulse()


func _minimal_motion() -> bool:
	return Preferences.ui_motion() == 0 if reduced_override < 0 else reduced_override == 1


func _weapon_job() -> Tween:
	var tween := _job()
	_weapon_jobs.append(tween)
	return tween


func pause_weapon_playback(paused: bool) -> void:
	for job in _weapon_jobs:
		if paused: job.pause()
		else: job.play()


func _show_feedback() -> bool:
	return preview_vfx or Preferences.battle_vfx()


func clear_cosmetic_cues() -> void:
	for cue in cosmetic_cues:
		if is_instance_valid(cue):
			cue.hide()
			cue.queue_free()
	cosmetic_cues.clear()


## Common entry point for resolved combat feedback and the developer lab.
func present_feedback(kind: StringName, side: String, magnitude := 1, audible := true, span := 0.0,
		projectile_intercept := false, physical_shield := false, weapon_options: Dictionary = {}) -> void:
	if not enabled or cancelling or not FeedbackProfile.CUES.has(kind): return
	var preset: Array = FeedbackProfile.CUES[kind]
	feedback_started.emit(kind, side, magnitude)
	if audible: Sound.play(feedback_profile.audio_events.get(kind, preset[3]), self, float(weapon_options.get("gain", 1.0)))
	if not _show_feedback(): return
	var ship := get_parent().get_node_or_null(player_ship_path if side == "player" else enemy_ship_path) as Node3D
	var other := get_parent().get_node_or_null(enemy_ship_path if side == "player" else player_ship_path) as Node3D
	if ship == null or other == null or not ship.is_inside_tree() or not other.is_inside_tree(): return
	var style := weapon_options.get("style") as Weapon.Style
	# The physical shield keeps its own animation. Only an explicitly authored
	# reinforcement profile adds a small secondary accent.
	if physical_shield and ship.has_method("flash_shield") and not (
		kind == &"shield_restore" and style != null and style.cue == kind): return
	for index in range(cosmetic_cues.size() - 1, -1, -1):
		if not is_instance_valid(cosmetic_cues[index]): cosmetic_cues.remove_at(index)
	if cosmetic_cues.size() >= feedback_profile.maximum_cues:
		var oldest: Node3D = cosmetic_cues.pop_front()
		oldest.hide()
		oldest.queue_free()
	var launch := kind in [&"charge", &"discharge", &"plasma"]
	var anchor := ship.get_node_or_null(feedback_profile.muzzle_anchor if launch else feedback_profile.impact_anchor) as Node3D
	var point := ImportedVFX.beam_origin(ship)
	var forward := point.direction_to(ImportedVFX.beam_origin(other))
	if forward.is_zero_approx(): forward = Vector3.RIGHT
	var camera := ship.get_viewport().get_camera_3d()
	var normal := forward if launch else (point.direction_to(camera.global_position) if camera != null else forward)
	if normal.is_zero_approx(): normal = forward
	if anchor != null:
		point = anchor.global_position
	elif launch and not weapon_options.is_empty():
		point = ImportedVFX.muzzle_origin(ship, other)
	else:
		point += forward * (0.72 if launch else 0.35)
		if camera != null: point += point.direction_to(camera.global_position) * 0.29
	point = weapon_options.get("anchor", point)
	var reduced := Preferences.ui_motion() == 0 if reduced_override < 0 else reduced_override == 1
	var shield_feed := kind == &"charge" and bool(weapon_options.get("shield_feed", false)) and not reduced and ship.has_method("shield_contact_from")
	var aperture := point
	if shield_feed:
		aperture = ImportedVFX.muzzle_origin(ship, other)
		point = ship.shield_contact_from(ImportedVFX.beam_origin(other), ImportedVFX.beam_origin(ship))
	var cue := Cue.new()
	ship.get_parent().add_child(cue)
	cue.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, normal)), point)
	cosmetic_cues.append(cue)
	var flight := aperture - point if shield_feed else Vector3.ZERO
	if kind == &"plasma":
		var endpoint := ImportedVFX.weapon_endpoint(point, other, projectile_intercept)
		flight = endpoint - point
		if projectile_intercept:
			_record_shield_contact("enemy" if side == "player" else "player", other, endpoint, flight)
	if kind == &"transfer" and not reduced:
		flight = ImportedVFX.beam_origin(other) - point if style != null and style.delivery == "transfer" else forward * 0.48
	var length: float = feedback_profile.durations.get(kind, preset[1])
	var lifetime := (span if span > 0 else maxf(0.04, length)) / maxf(feedback_speed, 0.1)
	var extent := feedback_profile.envelope(kind, magnitude, reduced) * float(weapon_options.get("extent_gain", 1.0))
	var impact: String = weapon_options.get("impact", "")
	if (not impact.is_empty() or (style != null and style.cue == kind)) and feedback_profile.artwork.get(kind) == null:
		var accent := WeaponImpact.new()
		cue.add_child(accent)
		var color: Color = weapon_options.get("color", preset[0]) if style == null else style.tint
		accent.configure(style.impact if impact.is_empty() else impact, color,
			color.lightened(0.55) if style == null else style.secondary, extent * 0.92,
			reduced or bool(weapon_options.get("compact", OS.has_feature("android"))))
		var motion := cue.create_tween()
		motion.tween_method(accent.advance, 0.0, 1.0, lifetime)
		if not flight.is_zero_approx(): motion.parallel().tween_property(cue, "position", cue.position + flight, lifetime)
		motion.tween_callback(cue.queue_free)
	else:
		cue.animate(kind, weapon_options.get("color", feedback_profile.colors.get(kind, preset[0])), extent,
			lifetime, reduced, flight, feedback_profile.artwork.get(kind))


## Resolved round events share the existing job and cleanup owner.
func play_timed_event(kind: String, side: String, details: Dictionary = {}) -> void:
	if not enabled or cancelling: return
	var timed_sound := Sound.SpaceBank.timed(kind, details)
	if timed_sound != &"": Sound.space(timed_sound, self)
	if not _show_feedback(): return
	var target := get_parent().get_node_or_null(player_ship_path if side == "player" else enemy_ship_path) as Node3D
	var source := get_parent().get_node_or_null(enemy_ship_path if side == "player" else player_ship_path) as Node3D
	if target == null or source == null: return
	# Existing feedback already covers the final damage; one bounded cue per
	# actual event, no ambient particles or extra renderer pass.
	var count := 0
	for node in imported_nodes:
		if is_instance_valid(node) and node is TimedFX: count += 1
	if count >= 6: return
	var effect := TimedFX.new()
	effect.name = "TimedBattleFX_" + kind
	target.get_parent().add_child(effect)
	var options := details.duplicate()
	options.side = side
	var reduced := _minimal_motion() or Preferences.skip_cinematics()
	effect.setup(kind, target, source, options, get_parent()._compact_combat_effects(), reduced)
	temporary_nodes.append(effect)
	imported_nodes.append(effect)
	timed_feedback_started.emit(kind, side, effect.hit)
	var reference: WeakRef = weakref(effect)
	var timeline := _job()
	timeline.tween_method(func(p: float):
		var current = reference.get_ref()
		if is_instance_valid(current) and not current.is_queued_for_deletion():
			current.advance(p),
		0.0, 1.0, 0.18 if reduced else effect.seconds)
	timeline.tween_callback(func():
		var current = reference.get_ref()
		if is_instance_valid(current) and not current.is_queued_for_deletion():
			current.hide()
			_remove(current))


func play_direct_damage(side: String, plasma := false, shield_override := -1, context: Dictionary = {}) -> void:
	if _defer_presentation(_play_direct_damage.bind(side, BEAM_SECONDS, plasma, true, shield_override, context)): return
	_play_direct_damage(side, BEAM_SECONDS, plasma, true, shield_override, context)

var command_speed := 1.0


func fire_before_impact(side: String, minimum_travel: float = 0.0, plasma := false,
		context: Dictionary = {}, clock: Node = null) -> void:
	# Await the single weapon cue; the caller commits combat state at contact.
	var duration := maxf(float(context.get("command_duration", BEAM_SECONDS)), minimum_travel)
	var shot: Tween = _play_direct_damage(side, duration, plasma, true, -1, context)
	if shot != null:
		if clock != null: await clock.play(shot)
		else: await shot.finished


func preview_weapon(side: String, duration: float, plasma: bool, audible: bool, context: Dictionary = {}) -> void:
	if not preview_vfx: return
	var timeline := _play_direct_damage(side, duration, plasma, audible, -1, context)
	if timeline == null: return
	timeline.set_speed_scale(feedback_speed)
	if not context.get("preview_contact", false): return
	var defending := "enemy" if side == "player" else "player"
	var target := get_parent().get_node(enemy_ship_path if defending == "enemy" else player_ship_path)
	var style := context.get("style") as Weapon.Style if context.get("variant") != "stage10" else null
	var generation := weapon_generation
	timeline.finished.connect(func():
		if generation != weapon_generation or cancelling or not _show_feedback() or not is_instance_valid(target): return
		var strength := int(context.get("magnitude", 5))
		if context.get("intercept", false):
			_localized_shield_hit(target, defending, strength, _shield_contacts.get(defending, {}), style)
			if audible: Sound.play(&"shield_hit", self, context.get("gain", 1.0))
		else:
			_hit(target, true, false, defending, false, _hull_contacts.get(defending, {}), strength,
				style, context.get("compact", OS.has_feature("android")))
			if audible: Sound.play(&"hull_hit", self, context.get("gain", 1.0)))


func _play_direct_damage(side: String, duration: float = BEAM_SECONDS, plasma := false, audio := true,
		shield_override := -1, context: Dictionary = {}) -> Tween:
	if not enabled or cancelling: return null
	var actor = get_parent().get_node(player_ship_path if side == "player" else enemy_ship_path)
	var target = get_parent().get_node(enemy_ship_path if side == "player" else player_ship_path)
	if not actor is Node3D or not target is Node3D: return null
	var defending := "enemy" if side == "player" else "player"
	_shield_contacts.erase(defending)
	_hull_contacts.erase(defending)
	var intercept: bool = target.has_method("shield_contact_from") and (
		shield_override == 1 if shield_override >= 0 else not plasma and target.shield_strength > 0)
	intercept = target.has_method("shield_contact_from") and bool(context.get("intercept", intercept))
	# Same timeline with VFX on/off; normally shorter than existing hit feedback.
	var timeline := _job()
	if not _show_feedback():
		timeline.tween_interval(duration)
		return timeline
	if is_instance_valid(active_beam):
		active_beam.hide()
		_remove(active_beam)
	weapon_generation += 1
	var generation := weapon_generation
	var style := context.get("style") as Weapon.Style
	var charge := style.charge_seconds if style != null and context.get("variant") != "stage10" else feedback_profile.weapon_charge_seconds
	var anticipation := minf(charge, duration * 0.27 if style != null else duration * 0.25)
	if style != null and context.get("weapon_choreography", false):
		anticipation = minf(duration * 0.52, maxf(0.034, charge * 0.52
			+ duration * Delivery.profile(style, int(context.get("magnitude", 5))).x * 0.62))
	if not context.is_empty() and context.get("variant") != "legacy":
		_discharge(timeline, actor, target, side, defending, intercept, duration, anticipation, audio, generation, context)
		return timeline
	present_feedback(&"charge", side, 1, audio)
	if anticipation > 0.0: timeline.tween_interval(anticipation)
	if plasma:
		timeline.tween_callback(func():
			if generation == weapon_generation and _show_feedback():
				present_feedback(&"plasma", side, 5, audio, duration - anticipation, intercept))
		timeline.tween_interval(duration - anticipation)
	else:
		var beam: Node3D = ImportedVFX.beam(actor, target, int(intercept))
		beam.hide()
		active_beam = beam
		temporary_nodes.append(beam)
		imported_nodes.append(beam)
		var reference: WeakRef = weakref(beam)
		timeline.tween_callback(func():
			var current = reference.get_ref()
			if generation != weapon_generation or not _show_feedback(): return
			if current != null and not current.is_queued_for_deletion(): current.show()
			present_feedback(&"discharge", side, 1, audio))
		timeline.tween_method(func(progress: float):
			var current = reference.get_ref()
			if generation != weapon_generation or current == null or current.is_queued_for_deletion(): return
			var endpoint := ImportedVFX.update_beam(current, actor, target, progress, int(intercept))
			if intercept:
				_record_shield_contact(defending, target, endpoint, endpoint - current.global_position),
			0.0, 1.0, duration - anticipation)
		timeline.tween_callback(func():
			var current = reference.get_ref()
			if current != null and not current.is_queued_for_deletion(): _remove(current))
	weapon_presented.emit(side, "beam")
	return timeline


func _discharge(timeline: Tween, actor: Node3D, target: Node3D, side: String, defending: String,
		intercept: bool, duration: float, anticipation: float, audio: bool, generation: int, context: Dictionary) -> void:
	var effect := Weapon.new()
	effect.name = "WeaponDischarge"
	var family := StringName(context.get("family", Weapon.BEAM))
	var minimal := _minimal_motion()
	var compact := bool(context.get("compact", OS.has_feature("android"))) or minimal
	var magnitude := int(context.get("magnitude", 5))
	var options := context.duplicate()
	options.minimal_motion = minimal
	effect.configure(options, compact)
	var profile := effect.style
	var delivery := Delivery.profile(profile, magnitude) if effect.physical else Vector3.ZERO
	var reaches_hull: bool = context.get("hull_hit", not intercept)
	var attachments := Attachments.new(actor, target, intercept, reaches_hull, context.get("origin", Vector3.INF)) if effect.physical else null
	var sound: StringName = context.get("audio_event", profile.sound if profile != null else Weapon.projectile_sound(family))
	var launch_sound := Sound.SpaceBank.launch(context.get("sound_card",""), profile, sound)
	actor.get_parent().add_child(effect)
	effect.hide()
	active_beam = effect
	temporary_nodes.append(effect)
	imported_nodes.append(effect)
	var reference: WeakRef = weakref(effect)
	var camera_sample: Callable = context.get("camera_sample", Callable())
	var camera_cut: Callable = context.get("camera_cut", Callable())
	var place := func(progress: float):
		var current := reference.get_ref() as Node3D
		if generation != weapon_generation or current == null or current.is_queued_for_deletion(): return
		if not _show_feedback() or not is_instance_valid(actor) or not is_instance_valid(target):
			current.hide()
			return
		var origin: Vector3 = attachments.origin() if attachments != null else context.get("origin", ImportedVFX.muzzle_origin(actor, target))
		var endpoint := attachments.endpoint(origin) if attachments != null else ImportedVFX.weapon_endpoint(origin, target, intercept, true)
		current.update_discharge(origin, endpoint, progress)
		if camera_sample.is_valid(): camera_sample.call(progress, true, origin, endpoint)
		if attachments != null and progress < 1.0: return
		var hull := target.get_node_or_null("Body/Hull") as Node3D
		if hull != null and reaches_hull:
			var hull_contact := attachments.hull_point() if attachments != null else (
				ImportedVFX.weapon_endpoint(origin, target, false, true) if intercept else endpoint)
			_hull_contacts[defending] = {"point": hull.to_local(hull_contact),
				"direction": hull.global_basis.inverse() * (hull_contact - origin)}
		if intercept:
			_record_shield_contact(defending, target, endpoint, endpoint - origin)
	place.call(0.0)
	if camera_cut.is_valid() and attachments != null:
		var muzzle := attachments.origin()
		camera_cut.call("preparation", muzzle, attachments.endpoint(muzzle))
	if context.has("origin"):
		present_feedback(&"shield_hit", side, magnitude, false, anticipation, false, false,
			{"anchor": context.origin, "impact": "arc", "color": effect.tint, "extent_gain": 0.60, "compact": compact})
	elif attachments != null and family != Weapon.BOARDING and not profile.shield_fed:
		feedback_started.emit(&"charge", side, magnitude)
		if audio: Sound.play(feedback_profile.audio_events.get(&"charge", FeedbackProfile.CUES[&"charge"][3]),
			self, float(context.get("gain", 1.0)))
	elif family != Weapon.BOARDING:
		present_feedback(&"charge", side, magnitude, audio, anticipation if profile != null else 0.0, false, false,
			{"color": effect.tint, "gain": context.get("gain", 1.0),
				"shield_feed": profile != null and profile.shield_fed,
				"extent_gain": clampf(effect.size * 3.4, 0.24, 0.50) if profile != null else 1.0})
	if attachments != null and effect.flash != null and anticipation > 0.0 and not context.has("origin"):
		effect.show()
		timeline.tween_method(func(p: float):
			var current := reference.get_ref() as Weapon
			if generation != weapon_generation or not is_instance_valid(current) or current.is_queued_for_deletion(): return
			var origin := attachments.origin()
			var endpoint := attachments.endpoint(origin)
			current.update_charge(origin, endpoint, p)
			if camera_sample.is_valid(): camera_sample.call(p, false, origin, endpoint),
			0.0, 1.0, anticipation)
	elif anticipation > 0.0: timeline.tween_interval(anticipation)
	timeline.tween_callback(func():
		var current = reference.get_ref()
		if generation != weapon_generation or current == null or current.is_queued_for_deletion() or not _show_feedback(): return
		current.show()
		if camera_cut.is_valid() and attachments != null:
			var muzzle := attachments.origin()
			camera_cut.call("launch", muzzle, attachments.endpoint(muzzle))
		if attachments != null and not minimal and not context.has("origin") and actor.has_method("animate_combat_impulse"):
			var muzzle := attachments.origin()
			var incoming := attachments.endpoint(muzzle).direction_to(muzzle)
			var mass: float = actor.combat_motion_mass()
			var kick := delivery.y / mass
			actor.animate_combat_impulse(_weapon_job(), incoming, muzzle,
				Vector3(kick, kick * 0.23, lerpf(0.22, 0.44, minf(delivery.y * 8.0, 1.0))), current.tint, not compact, true)
		if profile != null: weapon_presented.emit(side, str(family))
		if family != Weapon.BOARDING:
			feedback_started.emit(&"discharge", side, magnitude)
			if audio: Sound.space(launch_sound, self, sound, float(context.get("gain", 1.0))))
	timeline.tween_method(place, 0.0, 1.0, maxf(0.01, duration - anticipation))
	timeline.tween_callback(func():
		var current = reference.get_ref()
		if current == null or current.is_queued_for_deletion(): return
		if generation == weapon_generation and family == Weapon.BOARDING and audio and _show_feedback():
			Sound.space(launch_sound, self, sound, float(context.get("gain", 1.0)))
		if delivery.z > 0.0 and generation == weapon_generation:
			_release_discharge(current, attachments, delivery.z, generation)
		else:
			current.hide()
			_remove(current))
	if profile == null: weapon_presented.emit(side, str(family))


func _release_discharge(effect: Weapon, attachments: Attachments, seconds: float, generation: int) -> void:
	var reference: WeakRef = weakref(effect)
	var tail := _weapon_job()
	tail.tween_method(func(p: float):
		var current := reference.get_ref() as Weapon
		if not is_instance_valid(current) or current.is_queued_for_deletion() or generation != weapon_generation: return
		current.release = p
		var origin := attachments.origin()
		current.update_discharge(origin, attachments.endpoint(origin), 1.0),
		0.0, 1.0, seconds)
	tail.tween_callback(func():
		var current := reference.get_ref() as Weapon
		if is_instance_valid(current) and not current.is_queued_for_deletion(): _remove(current))


func _record_shield_contact(side: String, ship: Node3D, point: Vector3, incoming: Vector3) -> void:
	var surface: MeshInstance3D = ship.shield
	_shield_contacts[side] = {
		"point": surface.to_local(point),
		"direction": surface.global_basis.inverse() * incoming,
	}


#region Delta dispatch


func anticipate_payment(side: String, family: String) -> void:
	var index: int = RESOURCES.find(family)
	if not enabled or index < 0: return
	var reserve := get_parent().get_node_or_null(side.capitalize() + "Resource%d" % (index + 1)) as Control
	if reserve != null: Accent.sweep(reserve, Holo.family(family), 0.18)


func set_number(label: Label, value: int) -> void:
	if counters.has(label):
		counters[label].latest = value
	else:
		paint_number(value, label)


func paint_number(value: float, label: Label) -> void:
	label.text = str(roundi(value))


func command_transfer(side: String, key: String, magnitude: int, duration: float, compact: bool,
		path: Dictionary = {}) -> Tween:
	var reduced := Preferences.ui_motion() == 0 if reduced_override < 0 else reduced_override == 1
	if not _show_feedback() or reduced: return null
	var source := get_parent().get_node_or_null(player_ship_path if side == "player" else enemy_ship_path) as Node3D
	var other := "enemy" if side == "player" else "player"
	var target_side: String = path.get("recipient", other)
	var recipient := get_parent().get_node_or_null(player_ship_path if target_side == "player" else enemy_ship_path) as Node3D
	if source == null or recipient == null: return null
	var effect := Weapon.new()
	effect.name = "CommandTransfer"
	var style = preload("res://resources/presentation/combat_weapons.tres").styles[&"siphon"]
	effect.configure({"family": style.family, "style": style, "color": Holo.family(key),
		"magnitude": magnitude, "scale": 1.3, "resource_motion": key}, compact)
	source.get_parent().add_child(effect)
	temporary_nodes.append(effect)
	imported_nodes.append(effect)
	var destination: Vector3 = path.get("destination", ImportedVFX.beam_origin(recipient))
	var start: Vector3 = path.get("origin", ImportedVFX.beam_origin(source))
	if path.has("collection") and not path.has("origin"):
		var aperture := Vector3(-0.75, 0.26, 0.28) if path.collection == "reserve" else Vector3(-0.85, -0.46, 0.54)
		start = source.to_global(source.to_local(start) + aperture)
	destination = start.lerp(destination, float(path.get("fraction", 1.0)))
	effect.update_discharge(start, destination, 0.0)
	var reference: WeakRef = weakref(effect)
	var timeline := _job()
	timeline.tween_method(func(progress: float):
		var current = reference.get_ref()
		if is_instance_valid(current) and not current.is_queued_for_deletion():
			current.update_discharge(start, destination, progress),
		0.0, 1.0, duration)
	timeline.tween_callback(func():
		var current = reference.get_ref()
		if is_instance_valid(current) and not current.is_queued_for_deletion(): _remove(current))
	feedback_started.emit(&"transfer", side, magnitude)
	return timeline


func command_contact(side: String, shield: bool) -> Vector3:
	var contacts := _shield_contacts if shield else _hull_contacts
	var ship := get_parent().get_node_or_null(player_ship_path if side == "player" else enemy_ship_path) as Node3D
	if ship == null or not contacts.has(side): return Vector3.INF
	var surface := ship.get_node_or_null("Shield" if shield else "Body/Hull") as Node3D
	return surface.to_global(contacts[side].point) if surface != null else Vector3.INF


func command_interception(side: String, caption: String, amount: int, tone: Color, cue: StringName,
		options: Dictionary = {}) -> void:
	var ship := get_parent().get_node_or_null(player_ship_path if side == "player" else enemy_ship_path)
	var point: Vector3 = options.get("anchor", Vector3.INF)
	var host := get_parent()
	if _show_feedback() and ship is Node3D and host.has_method("present_ship_event") and options.get("show_readout", true):
		host.present_ship_event(ship, amount, caption, tone, point)
	present_feedback(cue, side, maxi(1, amount), false, float(options.get("seconds", 0.23)), false, false, options)


func command_resource_arrival(side: String, key: String, amount: int, duration: float, compact: bool) -> Tween:
	var ship := get_parent().get_node_or_null(player_ship_path if side == "player" else enemy_ship_path) as Node3D
	if ship == null or not ship.has_method("measure_hull"): return null
	var index: int = RESOURCES.find(key)
	if index < 0: return null
	var mount := _command_subsystem_anchor(ship, PRODUCTION[index])
	var position := ship.to_local(mount)
	var bounds: AABB = ship.measure_hull()
	# Cargo enters from a service berth, energy converges on the reactor, and
	# personnel coordination expands out from the communications mount.
	var reach := maxf(bounds.size.z * 0.48, bounds.size.x * 0.13)
	var adjacent := ship.to_global(position + Vector3(-reach * 0.6, reach * 0.4, reach))
	var path := {"recipient": side, "origin": mount if key == "crew" else adjacent,
		"destination": adjacent if key == "crew" else mount}
	return command_transfer(side, key, amount, duration, compact, path)


func _command_subsystem_anchor(ship: Node3D, system: String) -> Vector3:
	var mount := ship.get_node_or_null("Body/Subsystems/" + system.capitalize()) as Node3D
	if mount != null: return mount.global_position
	if not ship.has_method("measure_hull"): return ImportedVFX.beam_origin(ship)
	var hull: AABB = ship.measure_hull()
	var focus := hull.get_center()
	var fractions: Vector3 = {"synthesizer": Vector3(-0.15, 0.40, 0.28),
		"reactor": Vector3(-0.33, 0.38, 0.05), "quarters": Vector3(0.24, 0.47, 0.02)}.get(system, Vector3(0, 0.43, 0))
	return ship.to_global(focus + hull.size * fractions)


func command_subsystem(side: String, key: String, caption: String, amount: int, hostile: bool) -> void:
	var ship := get_parent().get_node_or_null(player_ship_path if side == "player" else enemy_ship_path) as Node3D
	var system: String = PRODUCTION[RESOURCES.find(key)] if key in RESOURCES else key
	var rank: int = PRODUCTION.find(system)
	var ink: Color = Color("bf96ff") if hostile else (COLORS[rank] if rank >= 0 else Color("85dfff"))
	var cue: StringName = &"disruption" if hostile else (&"energy" if system == "reactor" else &"command")
	var options := {"color": ink, "extent_gain": 0.53}
	if ship != null: options.anchor = _command_subsystem_anchor(ship, system)
	command_interception(side, caption, amount, ink, cue, options)


func present_command_reserve(side: String, key: String, amount: int, kind: String, delivered := false) -> void:
	var index: int = RESOURCES.find(key)
	var prefix := "Player" if side == "player" else "Enemy"
	var icon: Control = get_parent().get_node(prefix + "Resource%d" % (index + 1))
	if kind == "payment":
		anticipate_payment(side, key)
		_stat_delta_popup(icon, amount, false, tr("SPENT"), Holo.family(key))
		return
	_stat_delta_popup(icon, amount, false)
	if amount != 0 and kind in ["transfer", "swap"]: Sound.space(&"transfer", self)
	if amount > 0:
		if not delivered: present_feedback(StringName(key), side, amount, false)
		Sound.play([&"materials_gain", &"energy_gain", &"crew_gain"][index], self)
		_resource_burst(icon, COLORS[index], false)
	else:
		if amount < 0: Sound.play(&"resource_drain", self)
		if kind == "drain": present_feedback(&"disruption", side, -amount, false)
		_pulse_icon(icon, COLORS[index], false)


# Compare committed snapshots to schedule visuals; these deltas must never be applied to gameplay again.
func play_changes(
	before: Dictionary,
	after: Dictionary,
	paid_side: String = "",
	paid_family: String = "",
	paid_cost: int = 0,
	impact: bool = false,
	external_timeline: bool = false,
	presentation: Dictionary = {}
) -> void:
	# Capture committed snapshots and contact coordinates before the card leaves.
	var contacts := {}
	for side in before:
		if after[side].shields < before[side].shields and _shield_contacts.has(side):
			if impact: contacts[side] = _shield_contacts[side]
			_shield_contacts.erase(side)
		if after[side].hull < before[side].hull and _hull_contacts.has(side):
			contacts[side + "_hull"] = _hull_contacts[side]
			_hull_contacts.erase(side)
	if _defer_presentation(_play_changes.bind(before.duplicate(true), after.duplicate(true), paid_side, paid_family, paid_cost, impact, false, contacts, presentation)):
		# The existing damage timeline continues committing overflow on its original cue.
		# Buffered shatter visuals use their own existing BattleEffects tween afterwards.
		shatter_updates = []
		return
	_play_changes(before, after, paid_side, paid_family, paid_cost, impact, external_timeline, contacts, presentation)

func _play_changes(
	before: Dictionary, after: Dictionary, paid_side: String, paid_family: String,
	paid_cost: int, impact: bool, external_timeline: bool, contacts: Dictionary, presentation: Dictionary
) -> void:
	shatter_updates = []
	if not enabled:
		return
	for side in ["player", "enemy"]:
		var old: Dictionary = before[side]
		var current: Dictionary = after[side]
		var prefix: String = "Player" if side == "player" else "Enemy"
		var ship: Node = get_parent().get_node(
			player_ship_path if side == "player" else enemy_ship_path
		)
		var hull_delta: int = current.hull - old.hull
		var plating: bool = presentation.get("plating", false)
		var shield_delta: int = current.shields - old.shields
		var destroyed: bool = current.hull <= 0 and not presentation.get("command_beat", false)
		var style := presentation.get("style") as Weapon.Style
		var hit_style: Weapon.Style
		if side != presentation.get("actor") and presentation.get("direct", false): hit_style = style
		elif side == presentation.get("actor"): hit_style = presentation.get("trap_style")
		# Do not colour a self-paid shield sacrifice as an incoming shot. A trap
		# retaliation keeps the defending card identity rather than the attacker’s.
		var shield_style: Weapon.Style = hit_style
		if shield_style == null and side != presentation.get("actor") and style != null and style.cue == &"shield_hit":
			shield_style = style
		var cue_options := {"style": style, "compact": presentation.get("compact", OS.has_feature("android"))}
		var compact: bool = cue_options.compact
		var physical: bool = presentation.get("weapon_choreography", false)
		if style != null and style.cue in [&"command", &"production", &"disruption"] and (
			current.get("active_effects", {}) != old.get("active_effects", {})):
			present_feedback(style.cue, side, 1, false, 0.22, false, false, cue_options)
		if hull_delta != 0 and not _ship_event(ship, hull_delta, tr("PLATING") if plating else tr("HULL"),
				Holo.DEFAULT.hull if hull_delta < 0 else Holo.DEFAULT.crew, contacts.get(side + "_hull", {}), "Body/Hull"):
			_defense_delta(get_parent().get_node(prefix + "HullLabel"), hull_delta, Holo.DEFAULT.hull, "HULL")
		if shield_delta != 0 and not _ship_event(ship, shield_delta, "SHD",
				Holo.DEFAULT.shield, contacts.get(side, {}), "Shield"):
			_defense_delta(get_parent().get_node(prefix + "ShieldsLabel"), shield_delta, Holo.DEFAULT.shield, "SHD")
		if hull_delta < 0:
			if hit_style == null or destroyed:
				present_feedback(&"destroyed" if destroyed else &"hull_hit", side, -hull_delta, false)
			else:
				feedback_started.emit(&"hull_hit", side, -hull_delta)
			var impact_sound := &"hull_hit"
			if hit_style != null and hit_style.impact in ["blast", "torpedo", "shock", "embers", "breach"]:
				impact_sound = &"ordnance_impact"
			var normal := &"ship_destroyed" if destroyed and old.hull > 0 else impact_sound
			var cue := Sound.SpaceBank.hull(normal, -hull_delta, presentation.get("self_hit") == side,
				presentation.get("pierced") == side)
			# The 3D ship owns the final explosion at breakup. Its lethal contact
			# needs only the bulkhead strike, even at slow cinematic speeds.
			if normal == &"ship_destroyed" and ship.has_method("animate_destruction"):
				cue = &"breach"
			Sound.space(cue, self, normal)
		elif hull_delta > 0 and plating:
			present_feedback(&"production", side, hull_delta, true, 0.26, false, false,
				{"impact": "shock", "color": Color("c4d2ec"), "extent_gain": 0.64, "compact": compact})
		elif hull_delta > 0:
			present_feedback(&"repair", side, hull_delta, false, 0.0, false, false, cue_options)
			Sound.play(&"hull_repair", self)
		if shield_delta < 0:
			if impact:
				present_feedback(&"shield_break" if current.shields == 0 else &"shield_hit", side,
					-shield_delta, false, 0.0, false, true)
			var normal := &"shield_break" if old.shields > 0 and current.shields == 0 else &"shield_hit"
			var paid: bool = presentation.get("shield_payment") == side
			# A shield payment has no hostile collapse, even in a stock-only build.
			Sound.space(&"shield_spend" if paid else normal, self, &"shield_hit" if paid else normal)
		if (
			hull_delta < 0
			and (current.shields == 0 or get_parent().modifier.shields_disabled())
			and ship.has_method("animate_explosions")
		):
			var hull_flash := _job()
			if hit_style != null and imported_hits_enabled and _show_feedback():
				hull_flash.tween_interval(maxf(hit_seconds, 0.5))
			else:
				ship.animate_explosions(hull_flash, maxf(hit_seconds, 0.5))
		var collapse: bool = (
			old.shields > 0
			and current.shields == 0
			and visual_settings.shield_shatter.shatter_enabled
			and not get_parent().modifier.shields_disabled()
		)
		var localized: bool = shield_delta < 0 and ship.has_method("flash_shield") \
			and not get_parent().modifier.shields_disabled() and not presentation.get("strip", false)
		if localized:
			_localized_shield_hit(ship, side, -shield_delta, contacts.get(side, {}), shield_style, physical)
			if physical: _impulse(ship, &"collapse" if current.shields == 0 else &"shield",
				-shield_delta, contacts.get(side, {}), ship.shield, ship.shield_rest_tint, compact)
		if physical and hull_delta < 0:
			_impulse(ship, &"hull", -hull_delta, contacts.get(side + "_hull", {}),
				ship.get_node_or_null("Body/Hull"), hit_style.tint if hit_style != null else Holo.DEFAULT.hull, compact)
		if collapse:
			if ship.has_method("begin_shield_shatter"):
				shatter_updates.append(ship.begin_shield_shatter(visual_settings.shield_shatter, physical))
			var feedback = get_parent().get_node_or_null("ModifierDisplay")
			if feedback != null:
				feedback.shake_screen(
					visual_settings.shield_shatter.shatter_shake_strength * 25.0,
					visual_settings.shield_shatter.shatter_shake_duration
				)
			if hull_delta < 0:
				_hit(ship, true, false, side, false, contacts.get(side + "_hull", {}), -hull_delta, hit_style, compact, physical)
		elif hull_delta < 0 or (shield_delta < 0 and impact):
			_hit(ship, hull_delta < 0, shield_delta < 0, side, localized, contacts.get(side + "_hull", {}), -hull_delta, hit_style, compact, physical)
		elif shield_delta < 0 and not localized:
			_pulse_shield(ship, false)
		if hull_delta > 0 and not plating:
			_repair(ship)
		if shield_delta > 0:
			present_feedback(&"shield_restore", side, shield_delta, true, 0.0, false, true, cue_options)
			_pulse_shield(ship, true)
		for index in range(3):
			var key: String = RESOURCES[index]
			var icon: Control = get_parent().get_node(prefix + "Resource%d" % (index + 1))
			var delta: int = 0 if presentation.get("semantic_reserves", false) else current[key] - old[key]
			# Ordinary payment is not a hostile resource-drain effect.
			var effect_delta: int = (
				delta + (paid_cost if not presentation.get("semantic_reserves", false)
					and side == paid_side and key == paid_family else 0)
			)
			if delta > 0 or (delta < 0 and effect_delta < 0):
				_count(icon.get_node(key), old[key], current[key])
			elif delta < 0 and side == paid_side and key == paid_family and paid_cost > 0:
				_defense_delta(icon.get_node(key), -paid_cost, Holo.family(key), "SPENT")
			if delta > 0:
				present_feedback(StringName(key), side, delta, false, 0.0, false, false, cue_options)
				_stat_delta_popup(icon, delta, false)
				Sound.play([&"materials_gain", &"energy_gain", &"crew_gain"][index], self)
				_resource_burst(icon, COLORS[index], false)
			if effect_delta < 0:
				present_feedback(&"transfer", side, -effect_delta, false, 0.0, false, false, cue_options)
				_stat_delta_popup(icon, effect_delta, false)
				Sound.play(&"resource_drain", self)
				_pulse_icon(icon, COLORS[index], false)
			var production_delta: int = current[PRODUCTION[index]] - old[PRODUCTION[index]]
			if production_delta != 0:
				var subsystem := str(PRODUCTION[index])
				if presentation.get("command_beat", false):
					command_subsystem(side, subsystem, subsystem.to_upper() + (" OFFLINE" if current[subsystem] == 0 else ""),
						production_delta, production_delta < 0)
				else:
					present_feedback(&"production" if production_delta > 0 else &"disruption", side, absi(production_delta),
						false, 0.0, false, false, cue_options)
				_resource_burst(icon, COLORS[index] if production_delta > 0 else Color(1.0, 0.25, 0.35), true)
				if not presentation.get("command_beat", false) and not _ship_event(ship, production_delta, PRODUCTION[index].to_upper(),
						Holo.family(key) if production_delta > 0 else Holo.DEFAULT.hostile):
					_stat_delta_popup(icon, production_delta, true, PRODUCTION[index].capitalize())
			if production_delta != 0:
				Sound.play(&"production_gain" if production_delta > 0 else &"production_loss", self)
				_pulse_icon(icon, COLORS[index], production_delta > 0)

	if not shatter_updates.is_empty():
		var updates: Array[Callable] = shatter_updates.duplicate()
		var duration: float = maxf(
			visual_settings.shield_shatter.shatter_burst_start + 0.01,
			visual_settings.shield_shatter.shatter_total_duration
		)
		var timeline = _job()
		if external_timeline:
			timeline.tween_interval(duration)
		else:
			timeline.tween_method(
				func(time: float):
					for update in updates:
						if update.is_valid():
							update.call(time),
				0.0,
				duration,
				duration
			)


#endregion

#region Resource feedback

func _ship_event(ship: Node, amount: int, caption: String, tint: Color, contact := {}, mount := "") -> bool:
	var host := get_parent()
	if not _show_feedback() or not ship is Node3D or not host.has_method("present_ship_event"): return false
	var anchor := Vector3.INF
	if contact.has("point"):
		var part := ship.get_node_or_null(mount) as Node3D
		if part != null: anchor = part.to_global(contact.point)
	return host.present_ship_event(ship, amount, caption, tint, anchor)


# Draw behind the icon/badge; the effect owns no input or game state.
func _defense_delta(label: Label, amount: int, tint: Color, suffix: String) -> void:
	var seconds := HoloMotion.duration(Holo.DEFAULT.meter_seconds * 1.4)
	if seconds == 0.0: return
	var old: Node = label.get_node_or_null("TelemetryDelta")
	if old != null:
		label.remove_child(old)
		old.queue_free()
	var popup := Label.new()
	popup.name = "TelemetryDelta"
	popup.mouse_filter = Control.MOUSE_FILTER_IGNORE
	popup.text = "%+d %s" % [amount, suffix]
	popup.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	popup.add_theme_font_size_override("font_size", Holo.DEFAULT.label_size + 3)
	popup.add_theme_color_override("font_color", tint.lightened(0.27) if amount < 0 else Holo.DEFAULT.crew)
	popup.add_theme_color_override("font_outline_color", Holo.DEFAULT.surface_depth)
	popup.add_theme_constant_override("outline_size", 5)
	popup.position = Vector2(0, -21)
	popup.size.x = label.size.x
	label.add_child(popup)
	var fade := HoloMotion.start(popup, &"delta").set_parallel()
	fade.tween_property(popup, "modulate:a", 0.0, seconds).set_delay(seconds * 0.45)
	fade.tween_property(popup, "position:y", -31.0, seconds)
	fade.finished.connect(popup.queue_free)


func _stat_delta_popup(icon: Control, delta: int, production: bool, caption: String = "",
		payment_ink := Color.TRANSPARENT) -> void:
	# Lightweight readable gain/loss feedback alongside the existing shader burst.
	var popup := Label.new()
	popup.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var payment := payment_ink.a > 0.0
	popup.text = "%s %+d" % [caption, delta] if production else ("%+d %s" % [delta, caption] if payment else "%+d" % delta)
	popup.add_theme_font_size_override("font_size", 19 if payment else (27 if production else 23))
	var delta_ink := Color(0.55, 1.0, 0.6) if delta > 0 else Color(1.0, 0.34, 0.37)
	popup.add_theme_color_override("font_color", payment_ink.lightened(0.24) if payment else delta_ink)
	popup.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	popup.add_theme_constant_override("shadow_offset_x", 2)
	popup.add_theme_constant_override("shadow_offset_y", 2)
	popup.position = Vector2(24, 8) if production else Vector2(30, 43)
	var anchor := _console_resource_rect(icon, production)
	if anchor.has_area():
		popup.position = anchor.get_center() - Vector2(popup.get_combined_minimum_size().x * 0.5, -anchor.size.y * 0.5 - 4.0)
	if payment:
		var board := get_parent() as Control
		var safe: Rect2 = board._battle_bounds()
		var local := icon.get_global_transform().affine_inverse() * board.get_global_transform()
		var left := (local * safe.position).x
		var right := (local * safe.end).x - popup.get_combined_minimum_size().x
		popup.position.x = clampf(popup.position.x, left, maxf(left, right))
	popup.z_index = 10
	icon.add_child(popup)
	var tween := _job()
	tween.set_parallel(true)
	if Preferences.ui_motion() > 0:
		tween.tween_property(popup, "position:y", popup.position.y + (9 if payment else -39), 0.58) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(popup, "modulate:a", 0.0, 0.58)
	tween.chain().tween_callback(func():
		if is_instance_valid(popup): popup.queue_free())


## Console telemetry uses live local bounds rather than the old tall tile offsets.
func _console_resource_rect(icon: Control, production: bool) -> Rect2:
	var glyph := icon.get_node_or_null("ResourceGlyph") as Control
	if glyph == null or not glyph.visible: return Rect2()
	for index in RESOURCES.size():
		var amount := icon.get_node_or_null(RESOURCES[index]) as Control
		if amount == null: continue
		var income := icon.get_node_or_null(PRODUCTION[index]) as Control
		if production and income != null: return income.get_rect()
		return glyph.get_rect().merge(amount.get_rect())
	return Rect2()


func _resource_burst(icon: Control, tint: Color, production: bool) -> void:
	var burst := ColorRect.new()
	burst.mouse_filter = Control.MOUSE_FILTER_IGNORE
	burst.show_behind_parent = true
	var badge: Control = icon.get_node("ProductionBadge")
	burst.size = Vector2(155, 24) if production else Vector2(110, 80)
	burst.position = (
		badge.position + badge.size * 0.5 - burst.size * 0.5 if production else Vector2(-22, 32)
	)
	var anchor := _console_resource_rect(icon, production)
	if anchor.has_area():
		burst.size = anchor.size + Vector2(18.0, 12.0)
		burst.position = anchor.get_center() - burst.size * 0.5
	icon.add_child(burst)
	icon.move_child(burst, 0)
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/resource_burst.gdshader")
	material.set_shader_parameter("tint", tint)
	material.set_shader_parameter("beam", production)
	burst.material = material
	_run_material(burst, material, 0.32 if production else 0.4)


func _count(label: Label, start: int, target: int) -> void:
	var visual_start := label.text.to_int() if counters.has(label) else start
	var tween := _job()
	counters[label] = {"tween": tween, "latest": target}
	label.text = str(visual_start)
	# Preserve the legacy action window while allowing cosmetic counters to overlap.
	var pacing := absf(target - start) * count_step_seconds
	var seconds := minf(pacing, HoloMotion.duration(Holo.DEFAULT.meter_seconds))
	if seconds == 0.0:
		label.text = str(target)
	else:
		tween.tween_method(func(value: float):
			if counters.get(label, {}).get("tween") == tween: paint_number(value, label),
			float(visual_start), float(target), seconds)
	if pacing > seconds: tween.tween_interval(pacing - seconds)
	tween.tween_callback(func():
		if counters.get(label, {}).get("tween") != tween: return
		paint_number(counters[label].latest, label)
		counters.erase(label))


func _pulse_icon(icon: Control, tint: Color, increase: bool) -> void:
	var original_scale: Vector2 = icon.scale
	var original_color: Color = icon.modulate
	var pivot: Vector2 = icon.pivot_offset
	icon.pivot_offset = icon.size * 0.5
	var restore := func():
		if is_instance_valid(icon):
			icon.scale = original_scale
			icon.modulate = original_color
			icon.pivot_offset = pivot
	restorations.append(restore)
	var tween := _job()
	var peak: float = icon_peak_scale if increase else 2.0 - icon_peak_scale
	tween.tween_property(icon, "scale", original_scale * peak, production_seconds * 0.45)
	tween.parallel().tween_property(
		icon,
		"modulate",
		tint.lightened(0.35) if increase else tint.darkened(0.3),
		production_seconds * 0.45
	)
	tween.tween_property(icon, "scale", original_scale, production_seconds * 0.55)
	tween.parallel().tween_property(icon, "modulate", original_color, production_seconds * 0.55)
	tween.tween_callback(restore)


#endregion

#region Ship feedback


func _impulse(ship: Node, kind: StringName, amount: int, contact: Dictionary,
		surface: Node3D, ink: Color, compact: bool) -> void:
	if not _show_feedback() or _minimal_motion() or surface == null or contact.is_empty() \
			or not ship.has_method("animate_combat_impulse"): return
	ship.animate_combat_impulse(_weapon_job(), surface.global_basis * contact.direction,
		surface.to_global(contact.point), Reaction.response(kind, amount, ship.combat_motion_mass()),
		ink, not compact and kind == Reaction.HULL, false)


func _localized_shield_hit(ship: Node3D, side: String, magnitude: int, contact: Dictionary,
		style: Weapon.Style = null, physical := false) -> void:
	var other := get_parent().get_node_or_null(enemy_ship_path if side == "player" else player_ship_path) as Node3D
	var surface: MeshInstance3D = ship.shield
	var source := ImportedVFX.beam_origin(other) if other != null else surface.to_global(Vector3.RIGHT * 4.0)
	var point: Vector3 = ship.shield_contact_from(source, ImportedVFX.beam_origin(ship)) if contact.is_empty() else surface.to_global(contact.point)
	var direction: Vector3 = point - source if contact.is_empty() else surface.global_basis * contact.direction
	var reduced := Preferences.ui_motion() == 0 if reduced_override < 0 else reduced_override == 1
	var ink: Color = Color.TRANSPARENT if style == null else ship.shield_rest_tint.lerp(style.tint, 0.23)
	ship.flash_shield(_job(), point, direction, magnitude, minf(shield_seconds, visual_settings.shield_flash_duration),
		ink, 0.78 if physical else 1.0, reduced)
	if style != null and style.impact == "arc" and not reduced and _show_feedback():
		var accent := WeaponImpact.new()
		ship.add_child(accent)
		accent.global_position = point
		accent.configure("arc", ink, style.secondary, clampf(0.20 + magnitude * 0.023, 0.24, 0.62), true)
		imported_nodes.append(accent)
		temporary_nodes.append(accent)
		var motion := accent.create_tween()
		motion.tween_method(accent.advance, 0.0, 1.0, 0.17)
		motion.tween_callback(_remove.bind(accent))


func _hit(ship: Node, hull_hit: bool, shield_hit: bool, side: String, localized := false,
		contact: Dictionary = {}, magnitude := 4, style: Weapon.Style = null, compact_quality := false,
		physical := false) -> void:
	if shield_hit and not physical and Preferences.ui_motion() > 0:
		var feedback = get_parent().get_node_or_null("ModifierDisplay")
		if feedback != null:
			feedback.shake_screen(
				visual_settings.shield_screen_shake_pixels,
				visual_settings.shield_screen_shake_duration
			)
	if ship.has_method("animate_hit"):
		if hull_hit and imported_hits_enabled and _show_feedback() and ship is Node3D:
			var hull := ship.get_node_or_null("Body/Hull") as Node3D
			var point := Vector3.INF
			var direction := Vector3.ZERO
			if hull != null and not contact.is_empty():
				point = hull.to_global(contact.point)
				direction = hull.global_basis * contact.direction
			var compact := compact_quality or OS.has_feature("android") or Preferences.ui_motion() == 0
			var effect := ImportedVFX.hull_hit(ship, hit_seconds, point, direction, magnitude, compact, style, physical)
			temporary_nodes.append(effect)
			imported_nodes.append(effect)
			var reference: WeakRef = weakref(effect)
			var job := _job()
			if effect is WeaponImpact:
				job.tween_method(func(t: float):
					var current := reference.get_ref() as WeaponImpact
					if current != null and not current.is_queued_for_deletion(): current.advance(t),
					0.0, 1.0, hit_seconds)
			else:
				job.tween_interval(hit_seconds)
			job.tween_callback(func():
				var current = reference.get_ref()
				if current != null: _remove(current))
		var origin_3d: Vector3 = ship.body.position
		if preview_vfx:
			restorations.append(func():
				if is_instance_valid(ship):
					ship.body.position = origin_3d
					ship.set_hull_color(ship.base_color))
		if not physical: ship.animate_hit(_job(), hull_hit, hit_seconds)
		elif hull_hit: ship.hull_impact_started.emit()
		if shield_hit and not localized:
			_pulse_shield(ship, false)
		return
	var origin: Vector2 = ship.position
	var hull: Polygon2D = ship.get_node("HullPlaceholder")
	var hull_color: Color = hull.color
	var restore := func():
		if is_instance_valid(ship):
			ship.position = origin
			hull.color = hull_color
	restorations.append(restore)
	var tween := _job()
	tween.tween_method(
		func(p: float):
			ship.position = (
				origin
				+ (
					Vector2(sin(p * TAU * 3), sin(p * TAU * 4) * 0.4)
					* (shake_pixels if hull_hit else 0.0)
					* (1.0 - p)
				)
			)
			if hull_hit:
				hull.color = hull_color.lerp(
					visual_settings.hull_flash_color,
					(
						sin(minf(1.0, p * hit_seconds / visual_settings.hull_flash_duration) * PI)
						* visual_settings.hull_flash_opacity
					)
				),
		0.0,
		1.0,
		hit_seconds
	)
	tween.tween_callback(restore)
	if shield_hit:
		_pulse_shield(ship, false)
		var shield: Line2D = ship.get_node("ShieldPlaceholder")
		var bounds: Rect2 = _bounds(shield.points)
		var arc := Line2D.new()
		arc.width = 7
		arc.default_color = Color(
			visual_settings.shield_impact_color, visual_settings.shield_flash_opacity
		)
		arc.antialiased = true
		var angle: float = 0.0 if side == "player" else PI
		for i in range(17):
			var a: float = angle - 0.5 + i / 16.0
			arc.add_point(bounds.get_center() + Vector2(cos(a), sin(a)) * bounds.size * 0.5)
		ship.add_child(arc)
		temporary_nodes.append(arc)
		var flash := _job()
		flash.tween_property(
			arc, "modulate:a", 0.0, minf(hit_seconds, visual_settings.shield_flash_duration)
		)
		flash.parallel().tween_property(
			arc, "width", 1.0, minf(hit_seconds, visual_settings.shield_flash_duration)
		)
		flash.tween_callback(func(): _remove(arc))


func _pulse_shield(ship: Node, increase: bool) -> void:
	if ship.has_method("animate_shield"):
		ship.animate_shield(_job(), shield_seconds, increase)
		return
	var shield: Line2D = ship.get_node("ShieldPlaceholder")
	var size_before: Vector2 = shield.scale
	var tint_before: Color = shield.modulate
	var restore := func():
		if is_instance_valid(shield):
			shield.scale = size_before
			shield.modulate = tint_before
	restorations.append(restore)
	var tween := _job()
	tween.tween_method(
		func(p: float):
			var pulse: float = sin(p * PI * 6) * (1.0 - p)
			shield.scale = size_before * (1.0 + pulse * 0.035)
			shield.modulate = tint_before.lerp(Color(1.6, 1.8, 2.0), absf(pulse)),
		0.0,
		1.0,
		shield_seconds
	)
	tween.tween_callback(restore)
	if increase:
		var bounds: Rect2 = _bounds(shield.points)
		var ripple := ColorRect.new()
		ripple.position = bounds.position
		ripple.size = bounds.size
		ripple.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ship.add_child(ripple)
		_material_effect(ripple, RIPPLE_SHADER, shield_seconds)


func _repair(ship: Node) -> void:
	if ship.has_method("animate_repair"):
		ship.animate_repair(_job(), repair_seconds)
		return
	var hull: Polygon2D = ship.get_node("HullPlaceholder")
	var wash := Polygon2D.new()
	wash.polygon = hull.polygon
	wash.transform = hull.transform
	ship.add_child(wash)
	var material := ShaderMaterial.new()
	material.shader = REPAIR_SHADER
	var bounds: Rect2 = _bounds(hull.polygon)
	material.set_shader_parameter("lower_y", bounds.end.y)
	material.set_shader_parameter("upper_y", bounds.position.y)
	wash.material = material
	_run_material(wash, material, repair_seconds)


#endregion

#region Tween lifecycle


# Register a presentation tween so Board can await finished only after every visual job completes.
func _job() -> Tween:
	busy = true
	jobs += 1
	var tween: Tween = create_tween()
	tween.set_speed_scale(command_speed)
	tweens.append(tween)
	tween.finished.connect(
		func():
			jobs -= 1
			tweens.erase(tween)
			_weapon_jobs.erase(tween)
			if jobs == 0:
				busy = false
				restorations.clear()
				finished.emit(),
		CONNECT_ONE_SHOT
	)
	return tween


func _material_effect(node: CanvasItem, shader: Shader, duration: float) -> void:
	var material := ShaderMaterial.new()
	material.shader = shader
	node.material = material
	_run_material(node, material, duration)


func _run_material(node: CanvasItem, material: ShaderMaterial, duration: float) -> void:
	temporary_nodes.append(node)
	var tween := _job()
	tween.tween_method(
		func(p: float): material.set_shader_parameter("progress", p), 0.0, 1.0, duration
	)
	tween.tween_callback(func(): _remove(node))


func _bounds(points: PackedVector2Array) -> Rect2:
	var result := Rect2(points[0], Vector2.ZERO)
	for point in points:
		result = result.expand(point)
	return result


func _remove(node: Node) -> void:
	temporary_nodes.erase(node)
	imported_nodes.erase(node)
	node.queue_free()


func _exit_tree() -> void:
	cancelling = true
	_clear_ships_shields()
	_clear_ship_impulses()
	clear_cosmetic_cues()
	end_card_presentation()
	for tween in tweens:
		tween.kill()
	_weapon_jobs.clear()
	for restore in restorations:
		restore.call()
	for node in temporary_nodes:
		if is_instance_valid(node):
			node.queue_free()
	counters.clear()
	busy = false
	finished.emit()

#endregion
