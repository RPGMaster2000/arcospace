extends RefCounted
# RESPONSIBILITY: Register selectable player ships and the standard enemy fallback pool.
# EXTEND: Register profiles here; selection duplicates the existing panel template and pages three at a time.
const PLAYERS = [
	preload("res://ships/player/endeavour.tres"),
	preload("res://ships/player/thunderbolt.tres"),
	preload("res://ships/player/titania.tres"),
	preload("res://ships/player/ganymede.tres"),
	preload("res://ships/player/callisto.tres"),
	preload("res://ships/player/orion.tres")
]
const ENEMIES = [
	preload("res://ships/enemy/marauder.tres"),
	preload("res://ships/enemy/sentinel.tres"),
	preload("res://ships/enemy/reclaimer.tres"),
	preload("res://ships/enemy/rustjack.tres"),
	preload("res://ships/enemy/axiom_7.tres"),
	preload("res://ships/enemy/hollow_choir.tres")
]

# Retained only to resume expeditions created before Siege Doctrine was promoted.
const TITANIA_INDEX := 2
const TITANIA_LEGACY = preload("res://ships/legacy/titania.tres")
# Retain the previous public Siege deck for existing saves.
const TITANIA_SIEGE = preload("res://ships/legacy/titania_siege.tres")
# Original 40-Hull, 3-Hull Reclamation experiment; unsaved comparator only.
const TITANIA_HULL = preload("res://ships/experimental/titania.tres")
