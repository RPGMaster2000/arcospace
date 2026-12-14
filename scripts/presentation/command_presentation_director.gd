extends Node
## Owns the visual clock and reserve overlays for one confirmed exchange.
## The board alone commits the exchange and advances the turn.

const Preferences = preload("res://scripts/ui/menu_preferences.gd")
const RESERVES = preload("res://scripts/combat/ship_combat_state.gd").RESOURCES
const PRODUCTION = preload("res://scripts/combat/ship_combat_state.gd").PRODUCTION
const WEAPONS = preload("res://resources/presentation/combat_weapons.tres")
const PROFILES := ["Rapid", "Standard", "Cinematic"]
const SPEED_LABELS := ["1×", "1.5×", "2×", "3×"]
const SPEEDS := [1.0, 1.5, 2.0, 3.0]
const PILOTS := {
	"12_laser_burst": "Pulse volley",
	"75_adaptive_command": "Shield reinforcement and logistics",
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
var trap_exchange := false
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
	var other := "enemy" if side == "player" else "player"
	# A pilot with an uninstrumented passive still uses the established playback.
	# Validate the complete reserve chain against the confirmed exchange.
	var reserves := {}
	for combatant in [side, other]:
		reserves[combatant] = {}
		for key in RESERVES: reserves[combatant][key] = exchange.before[combatant][key]
	for event in result.presentation.snapshot():
		if not _is_reserve(event): continue
		if reserves[event.side][event.stat] != event.before: return false
		reserves[event.side][event.stat] = event.after
		if event.kind != "transfer": continue
		if reserves[event.actor][event.stat] != event.recipient_before: return false
		reserves[event.actor][event.stat] = event.recipient_after
	for key in RESERVES:
		if reserves[side][key] != exchange.actor[key] or reserves[other][key] != exchange.target[key]:
			return false
	return true


func begin(board: Node, card: Resource, events: Array[Dictionary]) -> void:
	_begin(board, events)
	recipe = PILOTS[card.identity_key().get_file().get_basename()]
	for event in events:
		if not _is_reserve(event): continue
		_pin(event.side, event.stat, event.before)
		if event.kind == "transfer": _pin(event.actor, event.stat, event.recipient_before)


func _begin(board: Node, events: Array[Dictionary]) -> void:
	var options := Preferences.command_presentation() if settings_override.x < 0 else settings_override
	_rate = SPEEDS[options.y]
	_timing = TIMING[options.x]
	_reveal_seconds = REVEAL_SECONDS[options.x]
	_expressive = options.x == 2 and Preferences.ui_motion() > 0
	_weapon_scale = 1.0 if Preferences.ui_motion() == 0 else WEAPON_SCALE[options.x]
	board.battle_effects.command_speed = _rate * RESPONSE_RATE[options.x]
	board.battle_effects.feedback_speed = board.battle_effects.command_speed
	_events = events
	active = true


func play_trap_exchange(board: Node, card: Resource, before: Dictionary, events: Array[Dictionary]) -> void:
	_begin(board, events)
	trap_exchange = true
	_visual_ships = before.duplicate(true)
	recipe = "Reactive systems"
	for event in events:
		if not board._command_live(): return
		var beat_time := _timing.z
		match event.kind:
			"trap_reveal":
				await _reveal(board, event)
				beat_time *= 0.35
			"attack":
				await _attack(board, card, event)
				beat_time = 0.0
			"armor_prevention", "mitigation", "theft_prevention", "disruption_prevention":
				await _intercept(board, event)
				beat_time *= 0.75
			"condition", "prevention":
				continue
			_:
				if not _is_stat_change(event): continue
				await _change(board, event)
				if event.kind in ["payment", "discard_refund"]: beat_time *= 0.55
				if event.kind == "shield_absorption" and event.after == 0:
					beat_time = maxf(beat_time, board.battle_effects.visual_settings.shield_shatter.shatter_burst_start)
		if not board._command_live(): return
		beat_presented.emit(event)
		if beat_time > 0.0: await _wait(beat_time)
	await _wait(_timing.w)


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
	board.battle_effects.command_interception(event.side, cue[0], 0, Color(cue[2]), cue[1])


func _attack(board: Node, card: Resource, event: Dictionary) -> void:
	var is_trap: bool = event.get("cause") == "trap"
	var source: String = event.get("source_side", event.actor)
	var style: Resource = WEAPONS.for_card(card)
	if card == null: style = WEAPONS.styles[&"execution_beam"]
	if is_trap:
		style = WEAPONS.styles[TRAP_STYLES[event.trap]]
	elif event.get("cause") == "system_shock":
		style = WEAPONS.styles[&"short_circuit"]
	if style.delivery == "local": style = WEAPONS.styles[&"laser_single"]
	_hit_style = style
	if is_trap and _expressive and event.trap not in ["reflect", "agent", "counter"] \
			and board.has_method("command_reaction_camera"):
		await board.command_reaction_camera(source, 0.30, self)
		if not board._command_live(): return
	var context := {"style": style, "family": style.family, "compact": board._compact_combat_effects(),
		"magnitude": -event.requested, "intercept": event.intercept, "hull_hit": event.can_reach_hull,
		"command_duration": _timing.y * (0.78 if is_trap else 1.0), "scale": _weapon_scale}
	if is_trap and event.trap == "reflect" and _trap_contact.is_finite(): context.origin = _trap_contact
	await board.battle_effects.fire_before_impact(source, 0.0, false, context, self)
	if not board._command_live(): return
	_impact_contact = board.battle_effects.command_contact(event.side, false)


func _intercept(board: Node, event: Dictionary) -> void:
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
	if event.kind in ["transfer", "swap"]:
		var source := side if event.amount < 0 else str(event.actor)
		var stream: Tween = board.battle_effects.command_transfer(source, key, absi(event.amount), _timing.z,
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
	if not board._command_live(): return
	if event.kind == "shield_absorption" and event.get("cause") != "trap":
		_trap_contact = board.battle_effects.command_contact(side, true)
	if event.amount == 0:
		if event.kind == "shield_restore" and event.get("cause") == "trap" and event.requested > 0:
			board.battle_effects.command_interception(side, "RESTORE SUPPRESSED", 0, Color("8ba3c5"), &"disruption")
		return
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
		board.battle_effects.present_command_reserve(side, key, event.amount, event.kind)
		if paired:
			board.battle_effects.present_command_reserve(recipient, key, event.recipient_after - event.recipient_before, event.kind)
	else:
		var contact: bool = event.kind in ["shield_absorption", "hull_damage"]
		board.battle_effects.play_changes(previous, _visual_ships, "", "", 0, contact, false,
			{"command_beat": true, "actor": ("enemy" if side == "player" else "player"), "direct": contact,
				"style": _hit_style if contact else (WEAPONS.styles[&"reinforce"] if event.kind == "shield_restore" else null),
				"strip": event.kind == "shield_strip", "compact": board._compact_combat_effects()})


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


func _pin(side: String, key: String, before: int) -> void:
	if not _overlays.has(side): _overlays[side] = {}
	if not _overlays[side].has(key): _overlays[side][key] = before


func apply_display(snapshot: Dictionary) -> void:
	for side in _overlays: snapshot[side].merge(_overlays[side], true)


func anticipate(board: Node) -> void:
	for event in _events:
		if event.kind != "payment" or event.amount == 0: continue
		_play_reserve(board, event)
	await _wait(_timing.x)


func deliver(board: Node, side: String, card: Resource, exchange: Dictionary, minimum_travel: float) -> void:
	var context: Dictionary = board._weapon_context(card, exchange.resolution, side)
	context.command_duration = _timing.y
	context.scale = _weapon_scale
	await board.battle_effects.fire_before_impact(side, minimum_travel, false, context, self)


func consequences(board: Node) -> void:
	for event in _events:
		if not _is_reserve(event) or event.kind == "payment" or event.amount == 0: continue
		if event.kind == "transfer":
			var duration := _timing.z * 1.65
			var link: Tween = board.battle_effects.command_transfer(event.side, event.stat, -event.amount, duration,
				board._compact_combat_effects())
			if link != null: await play(link)
			else: await _wait(duration)
		_play_reserve(board, event)
		await _wait(_timing.z * (0.65 if event.kind == "transfer" else 1.0))
	await _wait(_timing.w)


func _play_reserve(board: Node, event: Dictionary) -> void:
	_overlays[event.side][event.stat] = event.after
	if event.kind == "transfer": _overlays[event.actor][event.stat] = event.recipient_after
	board.refresh_display()
	board.battle_effects.present_command_reserve(event.side, event.stat, event.amount, event.kind)
	if event.kind == "transfer":
		board.battle_effects.present_command_reserve(event.actor, event.stat, -event.amount, "transfer")


func _is_reserve(event: Dictionary) -> bool:
	return event.stat in RESERVES and event.kind in ["payment", "resource", "transfer", "drain"]


func _wait(seconds: float) -> void:
	if _skipping or not is_inside_tree(): return
	var tween := create_tween()
	tween.tween_interval(seconds)
	await play(tween)


func play(tween: Tween) -> void:
	_running = tween
	tween.set_speed_scale(30.0 if _skipping else _rate)
	while is_inside_tree() and tween.is_valid() and (tween.is_running() or _paused):
		await get_tree().process_frame
	_running = null


func skip() -> void:
	if not active: return
	_skipping = true
	if _running != null and _running.is_valid():
		_paused = false
		_running.play()
		_running.set_speed_scale(30.0)


func toggle_pause() -> bool:
	if _running == null or not _running.is_valid() or _skipping: return false
	_paused = not _paused
	if _paused: _running.pause()
	else: _running.play()
	return _paused


func end(board: Node) -> void:
	active = false
	trap_exchange = false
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
