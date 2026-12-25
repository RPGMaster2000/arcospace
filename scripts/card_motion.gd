extends Control

const Flavor = preload("res://scripts/ui/enemy_card_flavor.gd")
const Sound = preload("res://scripts/audio/sfx.gd")
const Lanes = preload("res://scripts/ui/combat_card_lanes.gd")
const HANDOFF_FADE := 0.12
const Motion = preload("res://scripts/ui/holographic/motion.gd")
const SignalAccent = preload("res://scripts/ui/battle_signal.gd")
const Holo = preload("res://scripts/ui/holographic/skin.gd")

# RESPONSIBILITY: Present a card, invoke resolution at its cue, then finish motion.
# DOES NOT: Pay costs, apply abilities, draw cards or switch turns.

signal step_finished
var cancelling: bool = false

@export var settings: Resource = preload("res://resources/card_motion.tres")
@export var card_scene: PackedScene = preload("res://scenes/card.tscn")
var active_tween: Tween
var source_view: Control
var original_modulate: Color = Color.WHITE
var lingering_cards: Array[Control] = []
var lingering_tweens: Dictionary = {}
var action_card: Control
var _slot_action: Control
var _slot_face: Control
# Optional consumer-specific read-only face and enemy profile; normal board keeps existing HUD fallback.
var shared_face_template: Control
var shared_enemy_profile: Resource


# Invoke the supplied resolution callback once at the visual cue; Board owns the callback and turn lock.
func animate_action(
	card: Resource, source: Control, side: String, discard: bool, resolve: Callable, present: Callable = Callable()
) -> void:
	if not settings.enabled:
		Sound.play(&"card_discard" if discard else &"card_play", self)
		await resolve.call()
		return
	if side == "player" and not discard and is_instance_valid(source):
		await _activate_in_slot(card, source, resolve)
		if present.is_valid(): present.call()
		return
	var bounds: Rect2 = get_parent()._battle_bounds()
	# A flight can start in either half of the hand. Clear outgoing cues before
	# a player flight, a discard, or a handoff through a single shared lane.
	if side == "player" or discard or not Lanes.fits_pair(bounds):
		clear_lingering_cards()
	else:
		for previous in lingering_cards.duplicate():
			if not previous.has_meta(&"enemy_linger"): continue
			lingering_tweens[previous].kill()
			previous.hide()
			_finish_lingering_card(weakref(previous))
	source_view = source
	var card_size := Lanes.CARD
	var start: Vector2 = $EnemyOrigin.position - card_size * 0.5
	if source != null:
		original_modulate = source.modulate
		card_size = source.size
		start = get_global_transform().affine_inverse() * source.global_position
		# Retain the hand slot; only its moving visual leaves the board.
		source.modulate.a = 0.0
	var clipper := Control.new()
	clipper.name = "PlayedCard"
	# Readable faces sit above transient modifier announcements. The discard
	# scanner retains its established order over the dissolving card.
	if not discard: clipper.z_index = 12
	clipper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clipper.position = start
	clipper.size = card_size
	add_child(clipper)
	action_card = clipper
	var visual = card_scene.instantiate()
	var template: Control = source if is_instance_valid(source) and source.has_method("set_hand_face") else shared_face_template
	if not is_instance_valid(template): template = get_parent().hud.cards[0]
	visual.adopt_face(template)
	if side == "enemy":
		var profile: Resource = shared_enemy_profile if shared_enemy_profile != null else get_parent().get("enemy_ship_data")
		visual.display_title = Flavor.title(card, profile)
		if card.get_meta("planetary_copy", false):
			visual.display_title = preload("res://scripts/prototypes/planetary_cards.gd").title(visual.display_title)
	visual.card_data = card
	clipper.add_child(visual)
	visual.size = card_size
	visual.get_node("DiscardButton").hide()
	visual.set_playable(true)
	_ignore_input(visual)
	if discard:
		Sound.play(&"card_discard", self)
		# A moving clip boundary gives a cheap scanner dissolve without textures.
		clipper.clip_contents = true
		if side == "enemy":
			visual.get_node("TitleLabel").text = "ENEMY\nDISCARD"
			for path in ["CostLabel", "DescriptionLabel", "ResourceIcon", "ArtPlaceholder"]:
				visual.get_node(path).hide()
		if is_instance_valid(source) and is_instance_valid(shared_face_template): clipper.scale = source.scale
		var scan_scale := clipper.scale
		$Scanner.size = Vector2(card_size.x * scan_scale.x + 10, 3)
		$Scanner.position = start - Vector2(5, 0)
		$Scanner.show()
		active_tween = _new_tween()
		active_tween.tween_method(
			func(progress: float):
				clipper.position.y = start.y + card_size.y * scan_scale.y * progress
				clipper.size.y = card_size.y * (1.0 - progress)
				visual.position.y = -card_size.y * progress
				$Scanner.position.y = start.y + card_size.y * scan_scale.y * progress,
			0.0,
			1.0,
			settings.discard_seconds
		)
		await step_finished
		if cancelling:
			return
		$Scanner.hide()
		await resolve.call()
		if cancelling: return
	else:
		if side == "enemy":
			start = Vector2(Lanes.center_x(bounds, side) - card_size.x * 0.72 * 0.5, maxf(155.0, size.y * 0.29))
			clipper.position = start
			clipper.scale = Vector2.ONE * 0.72
			clipper.modulate.a = 0.0
		elif source != null:
			clipper.scale = source.scale
		var extent := card_size * clipper.scale
		var lift := extent.y * 0.20 if side == "player" else card_size.y * 0.04
		var destination := start - Vector2(0, lift)
		if side == "player":
			destination.x = Lanes.center_x(bounds, side) - extent.x * 0.5
			clipper.set_meta(&"player_linger", true)
		else:
			clipper.set_meta(&"enemy_linger", true)

		var glow := Panel.new()
		glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		glow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var glow_style := StyleBoxFlat.new()
		glow_style.bg_color = Color(0.08, 0.54, 0.95, 0.10)
		glow_style.border_color = Color(0.26, 0.83, 1.0, 0.90)
		glow_style.set_border_width_all(3)
		glow_style.set_corner_radius_all(8)
		glow_style.shadow_color = Color(0.12, 0.65, 1.0, 0.65)
		glow_style.shadow_size = 0 if OS.has_feature("mobile") else 12
		glow.add_theme_stylebox_override("panel", glow_style)
		clipper.add_child(glow)
		clipper.move_child(glow, 0)
		active_tween = _new_tween().set_parallel(true)
		if side == "player":
			active_tween.tween_method(_center_player_card.bind(clipper, start, destination), 0.0, 1.0, settings.travel_seconds)
		else:
			active_tween.tween_property(clipper, "position", destination, settings.travel_seconds).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		active_tween.tween_property(clipper, "modulate:a", 1.0, settings.travel_seconds)
		await step_finished
		if cancelling: return
		Sound.play(&"card_play", self)
		# Purely visual hold: the gameplay resolution and turn flow never await it.
		await resolve.call()
		if cancelling: return
		action_card = null
		lingering_cards.append(clipper)
		var linger_seconds: float = 1.8 if side == "enemy" else 0.48
		var exit_tween := create_tween()
		lingering_tweens[clipper] = exit_tween
		# A parallel tween starts all tracks together; hold must be a prior step.
		exit_tween.tween_interval(linger_seconds)
		exit_tween.tween_property(clipper, "modulate:a", 0.0, 0.28)
		exit_tween.parallel().tween_property(clipper, "position", clipper.position - Vector2(0, extent.y * 0.65), 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		exit_tween.tween_callback(_finish_lingering_card.bind(weakref(clipper)))
		if present.is_valid(): present.call()
		# Preserve the existing refill tween completion boundary. Tests and
		# callers await this action signal; the visual hold remains independent.
		if is_instance_valid(source_view):
			active_tween = _new_tween()
			active_tween.tween_property(source_view, "modulate", original_modulate, settings.refill_seconds)
			await step_finished
			if cancelling: return
		source_view = null
		return
	clipper.hide()
	action_card = null
	clipper.queue_free()
	if present.is_valid(): present.call()
	if is_instance_valid(source_view):
		# The replacement is already dealt, but is revealed only after the old card leaves.
		active_tween = _new_tween()
		active_tween.tween_property(
			source_view, "modulate", original_modulate, settings.refill_seconds
		)
		await step_finished
		if cancelling:
			return
	source_view = null


# The read-only face survives the authoritative slot changing to empty. It
# shares the exact hand transform and projection, never flies over telemetry.
func _activate_in_slot(card: Resource, source: Control, resolve: Callable) -> void:
	clear_lingering_cards()
	source_view = source
	original_modulate = source.modulate
	var pose := get_global_transform().affine_inverse() * source.get_global_transform()
	var packet := Control.new()
	packet.name = "PressedCard"
	packet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	packet.position = pose.origin
	packet.rotation = pose.get_rotation()
	packet.scale = pose.get_scale()
	packet.size = source.size
	packet.z_index = 12
	add_child(packet)
	_slot_action = packet
	action_card = packet
	var face = card_scene.instantiate()
	face.adopt_face(source, true)
	face.card_data = card
	packet.add_child(face)
	face.size = source.size
	face.set_playable(true)
	face.set_discardable(false)
	_ignore_input(face)
	_slot_face = face
	face._fit_perspective()
	set_process(true)
	source.modulate.a = 0.0
	packet.modulate = Color(1.20, 1.20, 1.20)
	var seconds := Motion.duration(minf(settings.travel_seconds, 0.16), true)
	if seconds > 0.0:
		SignalAccent.sweep(face, Holo.family(card.family).lightened(0.35), seconds)
		active_tween = _new_tween()
		active_tween.tween_property(packet, "modulate", Color(1.50, 1.50, 1.50), seconds)
		await step_finished
		if cancelling: return
	Sound.play(&"card_play", self)
	await resolve.call()


# Board calls after the actual effect/overflow/camera sequence has completed,
# before the authoritative refill. Nothing here changes the hand or resources.
func finish_player_action() -> void:
	if not is_instance_valid(_slot_action): return
	var packet := _slot_action
	var seconds := Motion.duration(0.22, true)
	if seconds > 0.0 and packet.is_visible_in_tree():
		SignalAccent.sweep(_slot_face, Color("a6eeff"), seconds, &"derez")
		active_tween = _new_tween()
		active_tween.tween_property(packet, "modulate:a", 0.0, seconds)
		await step_finished
		if cancelling: return
	packet.hide()
	packet.queue_free()
	_slot_action = null
	_slot_face = null
	set_process(false)
	action_card = null
	if is_instance_valid(source_view): source_view.modulate = original_modulate
	source_view = null


func _center_player_card(progress: float, card: Control, start: Vector2, destination: Vector2) -> void:
	# Both axes move through one tween. The earlier horizontal easing clears
	# the defense tiles before the later part of the lift crosses their height.
	var slide := smoothstep(0.0, 1.0, 1.0 - pow(1.0 - progress, 4.0))
	var lift := smoothstep(0.0, 1.0, progress * progress)
	card.position = Vector2(lerpf(start.x, destination.x, slide), lerpf(start.y, destination.y, lift))


func fade_played_player() -> void:
	_fade_lingering(&"player_linger")


func prepare_trap_reveal(bounds: Rect2) -> Control:
	clear_lingering_cards(false)
	if is_instance_valid(action_card) and action_card != _slot_action and action_card.visible and not Lanes.fits_pair(bounds):
		action_card.hide()
		return action_card
	return null


func _fade_lingering(tag: StringName) -> void:
	for card in lingering_cards:
		if not card.has_meta(tag): continue
		card.remove_meta(tag)
		lingering_tweens[card].kill()
		var fade := create_tween()
		lingering_tweens[card] = fade
		fade.tween_property(card, "modulate:a", 0.0, minf(HANDOFF_FADE, settings.travel_seconds * 0.4))
		fade.tween_callback(_finish_lingering_card.bind(weakref(card)))


func _finish_lingering_card(card_ref: WeakRef) -> void:
	var card: Control = card_ref.get_ref()
	if card == null:
		return
	lingering_cards.erase(card)
	lingering_tweens.erase(card)
	card.queue_free()


func clear_lingering_cards(restore_source := true) -> void:
	# Called immediately before a replacement is drawn; never awaited.
	for card in lingering_cards:
		if lingering_tweens.has(card):
			var tween: Tween = lingering_tweens[card]
			if tween.is_valid(): tween.kill()
		if is_instance_valid(card):
			card.hide()
			card.queue_free()
	lingering_cards.clear()
	lingering_tweens.clear()
	if restore_source and is_instance_valid(source_view):
		source_view.modulate = original_modulate


func _ignore_input(node: Node) -> void:
	if node is Control:
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE
		node.focus_mode = Control.FOCUS_NONE
	for child in node.get_children():
		_ignore_input(child)


func _new_tween() -> Tween:
	var tween: Tween = create_tween()
	tween.finished.connect(func(): step_finished.emit(), CONNECT_ONE_SHOT)
	return tween


func _exit_tree() -> void:
	cancelling = true
	clear_lingering_cards()
	if active_tween != null and active_tween.is_valid():
		active_tween.kill()
	if is_instance_valid(source_view):
		source_view.modulate = original_modulate
	# Release any waiting action when the scene closes or restarts.
	step_finished.emit()


func _process(_delta: float) -> void:
	if not is_instance_valid(_slot_action) or not is_instance_valid(source_view): return
	var pose := get_global_transform().affine_inverse() * source_view.get_global_transform()
	_slot_action.position = pose.origin
	_slot_action.rotation = pose.get_rotation()
	_slot_action.scale = pose.get_scale()
	_slot_action.size = source_view.size
	_slot_face.size = source_view.size
	var hinge: float = source_view._projection_hinge_x()
	if not is_equal_approx(_slot_face._copied_hinge, hinge):
		_slot_face._copied_hinge = hinge
		_slot_face._fit_perspective()


func _ready() -> void:
	set_process(false)
	resized.connect(_fit_anchors)
	_fit_anchors()


func _fit_anchors() -> void:
	$StageAnchor.position = Vector2(size.x * 0.5, 282.0 + (size.y - 720.0) * 0.5)
	$EnemyOrigin.position = Vector2(size.x - 155.0, 190.0)
