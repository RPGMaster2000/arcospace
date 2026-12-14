extends RefCounted
## Optional observer of authoritative writes. Records are immutable and contain
## scalar values and detached, read-only effect records.

var _exchange: int
var _actor: String
var _source: String
var _upgrade: int
var _events: Array[Dictionary] = []


func _init(exchange: int, actor: String, source: String, upgrade: int) -> void:
	_exchange = exchange
	_actor = actor
	_source = source
	_upgrade = upgrade


func record(kind: String, role: String, stat := "", before := 0, after := 0,
		requested := 0, details: Dictionary = {}) -> void:
	var side := _actor if role == "actor" else ("enemy" if _actor == "player" else "player")
	var entry := {"exchange": _exchange, "index": _events.size(), "actor": _actor,
		"side": side, "kind": kind, "card": _source, "upgrade": _upgrade, "stat": stat,
		"before": before, "after": after, "amount": after - before, "requested": requested}
	entry.merge(details, true)
	entry.make_read_only()
	_events.append(entry)


func reveal_trap(trap: Dictionary) -> void:
	trap_effect(trap, "trap_reveal", "target", "", 0, 0, 0,
		{"slot": trap.get("slot", -1), "compound": trap.has("strike")})


func persistent(kind: String, role: String, id: String, before: Dictionary, after: Dictionary,
		requested: int, outcome := "") -> void:
	var spec := after if not after.is_empty() else before
	# PersistentEffects stores flat value records. Never publish its mutable dictionary.
	var old := before.duplicate()
	var current := after.duplicate()
	old.make_read_only()
	current.make_read_only()
	record(kind, role, "", int(old.get("uses", 0)), int(current.get("uses", 0)), requested,
		{"effect_id": id, "effect_before": old, "effect_after": current, "outcome": outcome,
			"source": spec.get("source", _source), "effect_kind": spec.get("kind", id)})


func trap_effect(trap: Dictionary, kind: String, role: String, stat: String,
		before: int, after: int, requested: int, details: Dictionary = {}) -> void:
	var provenance := {"card": trap.get("card", ""), "upgrade": trap.get("level", 0),
		"trap": trap.kind, "cause": "trap", "source_side": ("enemy" if _actor == "player" else "player")}
	provenance.merge(details)
	record(kind, role, stat, before, after, requested, provenance)


func snapshot() -> Array[Dictionary]:
	var copy := _events.duplicate()
	copy.make_read_only()
	return copy
