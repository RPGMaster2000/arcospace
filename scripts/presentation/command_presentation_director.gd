extends Node
## Owns the visual clock and reserve overlays for one confirmed exchange.
## The board alone commits the exchange and advances the turn.

const Camera = preload("res://scripts/presentation/cameras/command_camera.gd")
const Preferences = preload("res://scripts/ui/menu_preferences.gd")
const RESERVES = preload("res://scripts/combat/ship_combat_state.gd").RESOURCES
const PRODUCTION = preload("res://scripts/combat/ship_combat_state.gd").PRODUCTION
const WEAPONS = preload("res://resources/presentation/combat_weapons.tres")
const Coverage = preload("res://scripts/presentation/command_coverage.gd")
const Persistent = preload("res://scripts/combat/persistent_effects.gd")
const PROFILES := ["Rapid", "Standard", "Cinematic"]
const SPEED_LABELS := ["1×", "1.5×", "2×", "3×"]
const SPEEDS := [1.0, 1.5, 2.0, 3.0]
const PILOTS := {
	"12_laser_burst": "Pulse volley",
	"75_adaptive_command": "Shield reinforcement, logistics and suppressive fire",
	"82_power_siphon": "Exotic strike and energy recovery",
	"22_energy_siphon": "Energy transfer",
}
# Payment and anticipation, delivery, reserve consequences, recovery.
const TIMING := [
	Vector4(0.06, 0.26, 0.12, 0.05),
	Vector4(0.14, 0.68, 0.25, 0.12),
	Vector4(0.26, 0.98, 0.38, 0.21),
]
const RESPONSE_RATE := [1.7, 1.0, 0.9]
const WEAPON_SCALE := [0.92, 1.0, 1.18]
const REVEAL_SECONDS := [0.26, 0.62, 0.91]
const TRAP_STYLES := {
	"screen": &"laser_pulse", "plating": &"railgun", "salvo": &"counter_salvo",
	"pursuit": &"guided_missile", "emergency": &"laser_rapid", "reserve": &"laser_single",
	"salvage": &"kinetic_rapid", "reclaim": &"counter_salvo", "absorb": &"ion_orb",
	"reflect": &"phase", "agent": &"phase", "counter": &"branch_lightning",
}
const TRAP_ALERTS := {
	"emergency": ["EMERGENCY SYSTEMS", &"production", "ffbc64"],
	"agent": ["INTERCEPTION", &"command", "b997ff"],
	"counter": ["COUNTERMEASURES", &"command", "af9bff"],
}
signal beat_presented(event: Dictionary)

var settings_override := Vector2i(-1, -1)
var recipe := ""
var active := false
var pilots_enabled := true
var weapon_choreography_enabled := true
var camera_choreography_enabled := true
var premium_camera_enabled := true
var _camera: RefCounted
var trap_exchange := false
var ordered_card := false
var _rate := 1.0
var _timing := Vector4.ZERO
var _weapon_scale := 1.0
var _skipping := false
var _paused := false
var _running: Tween
var _overlays: Dictionary = {}
var _events: Array[Dictionary] = []
var _reveal_seconds := 0.62
var _expressive := false
var _physical_exchange := false
var _trap_contact := Vector3.INF
var _impact_contact := Vector3.INF
var _hit_style: Resource
var _visual_ships: Dictionary


static func pilot(card: Resource) -> bool:
	return PILOTS.has(card.identity_key().get_file().get_basename())


func accepts(exchange: Dictionary, side: String) -> bool:
	var result = exchange.resolution
	if result.presentation == null or result.hull_damage.has("trap") \
			or exchange.actor.hull <= 0 or exchange.target.hull <= 0:
		return false
	return Coverage.observed(exchange, side, result.presentation.snapshot())


func play_card_exchange(board: Node, card: Resource, before: Dictionary, events: Array[Dictionary],
		contact: Callable) -> void:
	_begin(board, events)
	ordered_card = true
	_visual_ships = before.duplicate(true)
	recipe = "Ordered card effects"
	# Authority commits at contact. Keep future effects at their pre-command
	# readouts until each actual beat reaches them.
	for side in before:
		for key in Coverage.STATS: _pin(side, key, before[side][key])
		var visible_effects: Dictionary = before[side].get(Persistent.ACTIVE, {}).duplicate()
		_visual_ships[side][Persistent.ACTIVE] = visible_effects
		_pin(side, Persistent.ACTIVE, visible_effects)
	await _play_events(board, card, contact)


func _options() -> Vector2i:
	return Preferences.command_presentation() if settings_override.x < 0 else settings_override


static func authored_sequence(card: Resource) -> String:
	return Camera.PREMIUM.get(card.identity_key().get_file().get_basename(), "") if card != null else ""


func premium_sequence(card: Resource, include_rapid := false) -> String:
	if not premium_camera_enabled or not camera_choreography_enabled or not weapon_choreography_enabled:
		return ""
	if card == null or (not include_rapid and _options().x == 0) or Preferences.ui_motion() == 0 or Preferences.skip_cinematics():
		return ""
	return authored_sequence(card)


func _begin(board: Node, events: Array[Dictionary]) -> void:
	var options := _options()
	_rate = SPEEDS[options.y]
	_timing = TIMING[options.x]
	_reveal_seconds = REVEAL_SECONDS[options.x]
	_expressive = options.x == 2 and Preferences.ui_motion() > 0
	_physical_exchange = weapon_choreography_enabled
	_weapon_scale = 1.0 if Preferences.ui_motion() == 0 else WEAPON_SCALE[options.x]
	board.battle_effects.command_speed = _rate * RESPONSE_RATE[options.x]
	board.battle_effects.feedback_speed = board.battle_effects.command_speed
	_events = events
	if camera_choreography_enabled and _physical_exchange and Preferences.ui_motion() > 0 and board.has_method("acquire_command_camera"):
		_camera = board.acquire_command_camera(options.x, events)
	active = true


func play_trap_exchange(board: Node, card: Resource, before: Dictionary, events: Array[Dictionary]) -> void:
	_begin(board, events)
	trap_exchange = true
	_visual_ships = before.duplicate(true)
	recipe = "Reactive systems"
	await _play_events(board, card)


func _play_events(board: Node, card: Resource, contact := Callable()) -> void:
	for event in _events:
		if not board._command_live(): return
		var beat_time := _timing.z
		match event.kind:
			"trap_reveal":
				await _reveal(board, event)
				beat_time *= 0.35
			"attack":
				await _attack(board, card, event)
				if not board._command_live(): return
				if _camera != null: _camera.contact()
				if contact.is_valid():
					contact.call()
					contact = Callable()
				beat_time = 0.0
			"effect_applied", "effect_spent":
				if event.kind == "effect_applied" and event.outcome != "declined":
					board.BattleSound.space(&"status", board.battle_effects)
				_status(board, event)
				beat_time *= 0.6
			"skill":
				board.battle_effects.command_subsystem(event.side, "", _skill_label(event), 0, false)
				beat_time *= 0.45
			"miss":
				board.battle_effects.command_subsystem(event.actor, "quarters", tr("TARGET LOST"), 0, true)
			"armor_prevention", "mitigation", "theft_prevention", "disruption_prevention":
				await _intercept(board, event)
				beat_time *= 0.75
			"condition":
				if not ordered_card or event.success or event.has_alternate: continue
				board.battle_effects.command_subsystem(event.side, "", tr("FOLLOW-UP UNAVAILABLE"), 0, true)
				beat_time *= 0.5
			"prevention":
				continue
			_:
				if not _is_stat_change(event): continue
				if ordered_card and event.kind == "hull_damage" and not board.damage_timeline.pending.is_empty():
					await board.damage_timeline.damage_applied
					if not board._command_live(): return
				await _change(board, event)
				if event.kind in ["payment", "discard_refund"]: beat_time = _timing.x
				if event.kind == "shield_absorption" and event.after == 0:
					beat_time = maxf(beat_time, board.battle_effects.visual_settings.shield_shatter.shatter_burst_start)
		if not board._command_live(): return
		if _camera != null:
			_camera.consequence(event.kind, _impact_contact
				if _camera.premium() and event.kind == "hull_damage" and event.amount <= -6 else Vector3.INF)
		beat_presented.emit(event)
		if beat_time > 0.0:
			var cue := "payment" if event.kind == "payment" else ("last" if event == _events.back() else "")
			await _wait(beat_time, cue)
	await _wait(_timing.w, "recovery")


func _is_stat_change(event: Dictionary) -> bool:
	return event.stat in RESERVES or event.stat in PRODUCTION or event.stat in ["hull", "shields"]


func _reveal(board: Node, event: Dictionary) -> void:
	recipe = "%s reaction" % str(event.trap).capitalize()
	if event.trap in ["agent", "counter"]:
		# Establish the initiating vessel's signal before the defender interrupts it.
		# The confirmed prevention beat owns any later packet motion or loss.
		board.battle_effects.present_feedback(&"command", event.actor, 1, false, _timing.x, false, false,
			{"color": Color("a98cdf"), "extent_gain": 0.62, "compact": board._compact_combat_effects()})
		await _wait(_timing.x * 0.70)
		if not board._command_live(): return
	board.battle_effects.present_feedback(&"trap", event.side, 1, true, 0.2, false, false,
		{"gain": 0.75, "extent_gain": 0.55, "compact": board._compact_combat_effects()})
	board.hud.accent_trap(event.side, event.trap)
	await board._present_confirmed_trap(event.side, event.slot, self, _reveal_seconds)
	if not board._command_live() or not TRAP_ALERTS.has(event.trap): return
	var cue: Array = TRAP_ALERTS[event.trap]
	board.battle_effects.command_interception(event.side, cue[0], 0, Color(cue[2]), cue[1],
		{"show_readout": not board._hide_combat_callouts()})


func _attack(board: Node, card: Resource, event: Dictionary) -> void:
	var is_trap: bool = event.get("cause") == "trap"
	var source: String = event.get("source_side", event.actor)
	var style: Resource = WEAPONS.for_card(card)
	if card == null: style = WEAPONS.styles[&"execution_beam"]
	if is_trap:
		style = WEAPONS.styles[TRAP_STYLES[event.trap]]
	elif event.get("cause") == "system_shock":
		style = WEAPONS.styles[&"short_circuit"]
	if style.delivery in ["local", "transfer"]: style = WEAPONS.styles[&"laser_single"]
	_hit_style = style
	if _camera != null:
		var sequence := premium_sequence(card) if ordered_card and not is_trap and not _skipping else ""
		_camera.prepare(event, _events, source, style.delivery, sequence)
	if _camera == null and is_trap and _expressive and event.trap not in ["reflect", "agent", "counter"] \
			and board.has_method("command_reaction_camera"):
		await board.command_reaction_camera(source, 0.30, self)
		if not board._command_live(): return
	var context := {"style": style, "family": style.family, "compact": board._compact_combat_effects(),
		"sound_card": str(event.get("card","")).get_file().get_basename(),
		"faction": board._weapon_faction(source),
		"magnitude": -event.requested, "intercept": event.intercept, "hull_hit": event.can_reach_hull,
		"weapon_choreography": _physical_exchange,
		"command_duration": _timing.y * (0.78 if is_trap else 1.0), "scale": _weapon_scale}
	if _camera != null and _camera.active:
		context.camera_sample = _camera.sample
		if _camera.premium(): context.camera_cut = _camera.weapon_cut
	if is_trap and event.trap == "reflect" and _trap_contact.is_finite(): context.origin = _trap_contact
	await board.battle_effects.fire_before_impact(source, 0.0, false, context, self)
	if not board._command_live(): return
	_impact_contact = board.battle_effects.command_contact(event.side, false)


func _intercept(board: Node, event: Dictionary) -> void:
	if event.get("prevented", 0) > 0: board.BattleSound.space(&"blocked", board.battle_effects)
	if event.kind in ["armor_prevention", "mitigation"]:
		var options := {"impact": "shock", "color": Color("c4d2ec"), "extent_gain": 0.72,
			"compact": board._compact_combat_effects()}
		if _impact_contact.is_finite(): options.anchor = _impact_contact
		board.battle_effects.command_interception(event.side, "HULL PREVENTED", event.prevented,
			Color("c4d2ec"), &"production", options)
		return
	var stat: String = event.stat
	var resource: String = RESERVES[PRODUCTION.find(stat)] if stat in PRODUCTION else stat
	var caption := ("THEFT BLOCKED" if event.kind == "theft_prevention" else "%s PROTECTED" % stat.to_upper())
	board.battle_effects.command_interception(event.side, caption, event.prevented, Color("c7a6ff"), &"disruption",
		{"impact": "arc", "color": Color("be93ff"), "extent_gain": 0.70, "compact": board._compact_combat_effects()})
	if event.kind == "theft_prevention":
		var stream: Tween = board.battle_effects.command_transfer(event.side, resource, event.prevented, _timing.z * 0.7,
			board._compact_combat_effects(), {"fraction": 0.24})
		if stream != null: await play(stream)


func _change(board: Node, event: Dictionary) -> void:
	var side: String = event.side
	var key: String = event.stat
	if event.amount == 0:
		if board.BattleSound.SpaceBank.suppressed(event):
			board.BattleSound.space(&"blocked", board.battle_effects)
		if event.kind == "shield_restore" and event.requested > 0:
			board.battle_effects.command_subsystem(side, "", tr("RESTORE SUPPRESSED"), 0, true)
		elif event.kind in ["transfer", "drain"] and event.requested < 0:
			board.battle_effects.command_subsystem(side, key, tr("RESERVE EMPTY"), 0, true)
		elif event.kind == "repair" and event.requested > 0:
			board.battle_effects.command_subsystem(side, "", tr("REPAIR BLOCKED"), 0, true)
		return
	if event.kind in ["transfer", "swap"]:
		var source := side if event.amount < 0 else str(event.actor)
		var stream: Tween = board.battle_effects.command_transfer(source, key, absi(event.amount), _timing.z * 1.4,
			board._compact_combat_effects())
		if stream != null: await play(stream)
	elif event.kind == "resource" and event.get("trap") == "absorb" and _trap_contact.is_finite() and event.amount > 0:
		var stream: Tween = board.battle_effects.command_transfer(side, key, event.amount, _timing.z,
			board._compact_combat_effects(), {"recipient": side, "origin": _trap_contact})
		if stream != null: await play(stream)
	elif event.kind == "resource" and event.get("trap") in ["salvage", "reclaim", "reserve"] and event.amount > 0:
		var path := {"recipient": side, "collection": event.trap}
		if event.trap == "reclaim" and _impact_contact.is_finite(): path.origin = _impact_contact
		var stream: Tween = board.battle_effects.command_transfer(side, key, event.amount, _timing.z * 0.68,
			board._compact_combat_effects(), path)
		if stream != null: await play(stream)
	elif ordered_card and event.kind == "resource" and event.amount > 0:
		if event.get("cause") == "skill":
			board.battle_effects.command_subsystem(side, key, _skill_label(event), 0, false)
		var delivery: Tween = board.battle_effects.command_resource_arrival(side, key, event.amount,
			_timing.z * 0.62, board._compact_combat_effects())
		if delivery != null: await play(delivery)
		else: await _wait(_timing.z * 0.45)
	if not board._command_live(): return
	if event.kind == "shield_absorption" and event.get("cause") != "trap":
		_trap_contact = board.battle_effects.command_contact(side, true)
	var previous := _visual_ships.duplicate()
	previous[side] = _visual_ships[side].duplicate()
	previous[side][key] = event.before
	_set_stat(side, key, event.after)
	var paired: bool = event.kind in ["transfer", "swap"]
	var recipient: String = event.get("source_side", event.actor)
	if paired:
		previous[recipient] = _visual_ships[recipient].duplicate()
		previous[recipient][key] = event.recipient_before
		_set_stat(recipient, key, event.recipient_after)
	board.refresh_display()
	if key in RESERVES:
		board.battle_effects.present_command_reserve(side, key, event.amount, event.kind, ordered_card)
		if paired:
			board.battle_effects.present_command_reserve(recipient, key, event.recipient_after - event.recipient_before,
				event.kind, ordered_card)
	else:
		var contact: bool = event.kind in ["shield_absorption", "hull_damage"]
		var physical: bool = _physical_exchange and contact and event.get("source_side", event.actor) != side \
			and board.battle_effects.command_contact(side, key == "shields").is_finite()
		board.battle_effects.play_changes(previous, _visual_ships, "", "", 0, contact, false,
			{"command_beat": true, "actor": ("enemy" if side == "player" else "player"), "direct": contact,
				"style": _hit_style if contact else (WEAPONS.styles[&"reinforce"] if event.kind == "shield_restore" else null),
				"self_hit": side if event.kind == "self_damage" else "",
				"shield_payment": side if event.kind == "shield_sacrifice" else "",
				"pierced": side if event.kind == "hull_damage" and event.get("piercing",0) > 0 else "",
				"weapon_choreography": physical,
				"strip": event.kind == "shield_strip", "plating": event.kind == "plating", "compact": board._compact_combat_effects()})


func _status(board: Node, event: Dictionary) -> void:
	if not ordered_card: return
	var effect: Dictionary = event.effect_after if not event.effect_after.is_empty() else event.effect_before
	var state: Dictionary = _visual_ships[event.side][Persistent.ACTIVE]
	if event.effect_after.is_empty(): state.erase(event.effect_id)
	else: state[event.effect_id] = event.effect_after
	board.refresh_display()
	var effect_name := tr(str(event.effect_kind).replace("_", " ").to_upper())
	if event.outcome == "declined":
		board.battle_effects.command_subsystem(event.side, effect.get("stat", ""), tr("EFFECT ALREADY ACTIVE"), 0, false)
		return
	var caption := tr("%s USED") % effect_name if event.kind == "effect_spent" else effect_name
	board.battle_effects.command_subsystem(event.side, effect.get("stat", ""), caption, 0,
		event.effect_kind in Persistent.HOSTILE)


func _skill_label(event: Dictionary) -> String:
	return tr(str(event.get("source", "skill")).replace("_", " ").to_upper())


func _set_stat(side: String, key: String, value: int) -> void:
	_pin(side, key, value)
	_overlays[side][key] = value
	_visual_ships[side][key] = value


func visible_stat(side: String, key: String, normal: int) -> int:
	return int(_overlays.get(side, {}).get(key, normal))


func trap_displayed_hull() -> Dictionary:
	var result := {}
	for side in _overlays:
		if _overlays[side].has("hull"): result[side] = _overlays[side].hull
	return result


func _pin(side: String, key: String, before: Variant) -> void:
	if not _overlays.has(side): _overlays[side] = {}
	if not _overlays[side].has(key): _overlays[side][key] = before


func apply_display(snapshot: Dictionary) -> void:
	for side in _overlays: snapshot[side].merge(_overlays[side], true)


func _wait(seconds: float, cue := "") -> void:
	if _skipping or not is_inside_tree(): return
	var tween := create_tween()
	if _camera != null and _camera.active and not cue.is_empty():
		_camera.append_hold(tween, cue, seconds)
	else:
		tween.tween_interval(seconds)
	await play(tween)


func play(tween: Tween) -> void:
	_running = tween
	tween.set_speed_scale(30.0 if _skipping else _rate)
	while is_inside_tree() and tween.is_valid() and (tween.is_running() or _paused):
		if not get_parent()._command_live():
			tween.kill()
			break
		await get_tree().process_frame
	_running = null


func skip() -> void:
	if not active: return
	_skipping = true
	var board := get_parent()
	board.set_meta(&"space_audio_skip", true)
	var sfx := get_node_or_null("/root/Sfx")
	if sfx != null: sfx.stop_space(board)
	if _camera != null and _camera.premium(): _camera.release()
	get_parent().battle_effects.pause_weapon_playback(false)
	if _running != null and _running.is_valid():
		_paused = false
		_running.play()
		_running.set_speed_scale(30.0)


func toggle_pause() -> bool:
	if _running == null or not _running.is_valid() or _skipping: return false
	_paused = not _paused
	if _paused: _running.pause()
	else: _running.play()
	get_parent().battle_effects.pause_weapon_playback(_paused)
	return _paused


func end(board: Node) -> void:
	board.remove_meta(&"space_audio_skip")
	if _camera != null:
		_camera.release()
		_camera = null
	active = false
	trap_exchange = false
	ordered_card = false
	_skipping = false
	_paused = false
	_events = []
	_overlays.clear()
	_visual_ships = {}
	_trap_contact = Vector3.INF
	_impact_contact = Vector3.INF
	_hit_style = null
	board.battle_effects.command_speed = 1.0
	board.battle_effects.feedback_speed = 1.0
	board.battle_effects.pause_weapon_playback(false)
