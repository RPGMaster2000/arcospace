extends Node
## Owns the visual clock and reserve overlays for one confirmed exchange.
## The board alone commits the exchange and advances the turn.

const Preferences = preload("res://scripts/ui/menu_preferences.gd")
const RESERVES = preload("res://scripts/combat/ship_combat_state.gd").RESOURCES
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

var settings_override := Vector2i(-1, -1)
var recipe := ""
var active := false
var pilots_enabled := true
var _rate := 1.0
var _timing := Vector4.ZERO
var _weapon_scale := 1.0
var _skipping := false
var _paused := false
var _running: Tween
var _overlays: Dictionary = {}
var _events: Array[Dictionary] = []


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
	var options := Preferences.command_presentation() if settings_override.x < 0 else settings_override
	_rate = SPEEDS[options.y]
	_timing = TIMING[options.x]
	_weapon_scale = 1.0 if Preferences.ui_motion() == 0 else WEAPON_SCALE[options.x]
	board.battle_effects.command_speed = _rate * RESPONSE_RATE[options.x]
	board.battle_effects.feedback_speed = board.battle_effects.command_speed
	_events = events
	recipe = PILOTS[card.identity_key().get_file().get_basename()]
	active = true
	for event in events:
		if not _is_reserve(event): continue
		_pin(event.side, event.stat, event.before)
		if event.kind == "transfer": _pin(event.actor, event.stat, event.recipient_before)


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
	_skipping = false
	_paused = false
	_events = []
	_overlays.clear()
	board.battle_effects.command_speed = 1.0
	board.battle_effects.feedback_speed = 1.0
