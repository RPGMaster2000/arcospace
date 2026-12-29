extends SceneTree

const State = preload("res://scripts/expedition_state.gd")
const Dev = State.EnemyDevelopment
const Doctrines = Dev.Doctrines
const Save = preload("res://scripts/persistence/expedition_save.gd")
const Rules = preload("res://encounters/expedition_rules.tres")
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		failures += 1


func _run() -> void:
	var known := Doctrines.select(321)
	check(Doctrines.valid_selection(known) and known == Doctrines.select(321), "Doctrine selection is deterministic and valid")
	for faction in Doctrines.FACTIONS:
		var count := {}
		for seed_value in range(1, 50):
			count[Doctrines.select(seed_value)[faction]] = true
		check(count.size() == 3, "All three doctrines can occur for " + faction)
	var catalog := Doctrines.card_catalog()
	for id in Doctrines.DEFINITIONS:
		var doctrine: Dictionary = Doctrines.DEFINITIONS[id]
		for stage in doctrine.stages.values():
			for card in stage:
				check(catalog.has("res://cards/" + card + ".tres"), "%s refers to an existing base card %s" % [id, card])
	var base: Resource = preload("res://ships/enemy/axiom_scout.tres")
	var original := Dev._stats(base, Vector4i.ZERO)
	var original_cards: Array = base.starting_cards.duplicate()
	var targets := [[0, 0, 0, 0], [3, 3, 2, 1], [6, 5, 4, 2], [9, 7, 6, 3],
		[12, 9, 7, 4], [15, 11, 8, 5], [18, 13, 9, 6], [21, 15, 10, 7]]
	for system in 8:
		for rank in 3:
			var record := Dev.develop(base, system + 1, rank, "axiom_collective", known.axiom_collective, 123, true)
			check(Dev.valid_record(record, catalog), "Committed development validates")
			check(record == Dev.develop(base, system + 1, rank, "axiom_collective", known.axiom_collective, 123, true), "Encounter development is deterministic")
			var stats: Dictionary = record.stats
			check(stats.hull_capacity - original.hull_capacity == targets[system][0]
				and stats.shields - original.shields == targets[system][1]
				and stats.energy - original.energy == targets[system][2], "Cumulative stat table")
			var production := 0
			for key in Dev.Ship.PRODUCTION: production += int(stats[key]) - int(original[key])
			check(production == targets[system][3], "Exactly the authored production budget is allocated")
			if system == 1: check(stats.reactor == base.reactor + 1, "Scout profile retains its Reactor override")
			var spent: int = record.cards.values().reduce(func(sum, level): return sum + level, 0)
			var capacity := 0
			for id in record.cards:
				capacity += mini(catalog[id].max_upgrades, catalog[id].upgrade_effects.size())
			check(spent == mini(capacity, Dev.Tuning.upgrade_budget(system + 1, rank)), "Rank budget respects upgrade capacity")
			check(record.cards.size() >= original_cards.size() and record.cards.size() <= original_cards.size() + 4, "Development retains deck size")
			if rank == 0:
				check(Vector2i(record.tier_two, record.tier_three) == Dev.Tuning.draw_rates[system], "Standard rarity row")
			if system == 0 and rank == 0:
				check(record.cards.keys() == State.Deck.Cards.enemy_trap_pool(original_cards, base).map(func(card): return card.identity_key()), "Standard System 1 maintains authored cards")
	check(base.starting_cards == original_cards and Dev._stats(base, Vector4i.ZERO) == original, "No shared ship or card mutation")
	var alternate := Dev.develop(base, 6, 0, "axiom_collective", "predictive_intelligence", 123, true)
	var sabotage := Dev.develop(base, 6, 0, "axiom_collective", "systems_sabotage", 123, true)
	check(alternate.cards != sabotage.cards and alternate.passives != sabotage.passives, "Doctrines develop distinct combinations and passives")
	_save_round_trip()
	_travel_checkpoint()
	print("Enemy development: %d failures" % failures)
	quit(1 if failures > 0 else 0)


func _save_round_trip() -> void:
	for mode in ["exploration", "defense", "warzone"]:
		var rules := Rules.duplicate()
		rules.game_mode = "defense" if mode == "warzone" else mode
		var state := State.new()
		state.start(0, rules, 9321, {}, State.SkillProgress.GRID)
		if mode == "warzone":
			state.defense.complete = true
			check(state.generate_system() and state.is_warzone(), "Defense advances into Warzone")
		var snapshot := Save.encode(state)
		var restored: Resource = Save.new().decode(JSON.parse_string(JSON.stringify(snapshot)), rules)
		check(restored != null, "Current %s saves can be loaded" % mode)
		if restored == null: continue
		check(restored.faction_doctrines == state.faction_doctrines, "Expedition doctrine IDs persist")
		var index := state.encounters.find_custom(func(entry): return entry.kind == "battle")
		if index < 0: continue
		var old: Dictionary = state.encounters[index]
		var loaded: Dictionary = restored.encounters[index]
		check(old.enemy_development == loaded.enemy_development, "Encounter record remains committed after load")
		check(Dev.battle_cards(old.enemy_development).map(func(card): return card.identity_key())
			== Dev.battle_cards(loaded.enemy_development).map(func(card): return card.identity_key()), "Reload preserves the deterministic draw order")
		if mode == "defense" and old.has("defense_deployment"):
			var deployment: Dictionary = old.defense_deployment
			check(old.enemy_development.stats.hull_capacity == deployment.stats.hull_capacity, "Defense System 1 has one development pass")
		if mode == "warzone":
			var fleet: Dictionary = restored.warzone_fleet(index)
			restored.navigation.checkpoint_position(State.Defense.wire(fleet.position))
			restored.warzone.player_preparation = {"reactor": 1, "disrupt": "energy"}
			restored.warzone.fleet_preparations[str(fleet.id)] = {"energy": 5, "quarters": 1}
			var setup = restored.prepare_battle(index)
			check(setup != null and setup.enemy_state.energy == int(loaded.enemy_development.stats.energy) + 1
				and setup.enemy_state.quarters == int(loaded.enemy_development.stats.quarters) + 1
				and restored.warzone.player_preparation.is_empty(), "Warzone preparation stacks once after developed stats")
		snapshot.erase("enemy_development_from")
		snapshot.erase("faction_doctrines")
		for encounter in snapshot.encounters: encounter.erase("enemy_development")
		var migrated: Resource = Save.new().decode(snapshot, rules)
		check(migrated != null and not migrated.develops_enemies() and not migrated.encounters[index].has("enemy_development"),
			"Earlier grid saves keep current encounters")


func _travel_checkpoint() -> void:
	var state := State.new()
	state.start(0, Rules, 1300285865354961780, {}, State.SkillProgress.GRID)
	var snapshot := Save.encode(state)
	var store := Save.new()
	store.path = "user://test_enemy_validation.json"
	var candidate := store._decode_checkpoint(snapshot)
	check(not state.defense.decorative_bodies.is_empty() and candidate != null
		and candidate.defense.decorative_bodies.is_empty(), "Validation skips derived chart placement")
	check(store.save_data(snapshot), "The original travel checkpoint writes")
	var enemies: Array = snapshot.encounters.filter(func(entry): return entry.has("enemy_development"))
	check(enemies.size() > 1, "Exercise multiple enemy records in one checkpoint")
	if enemies.size() > 1:
		enemies.back().enemy_development.cards["unknown_card"] = 0
		check(not store.save_data(snapshot), "An unknown card in a later record still fails replacement")
	var recovered := store.load_run()
	check(not recovered.is_empty() and recovered.state.defense.decorative_bodies == state.defense.decorative_bodies,
		"Rejected replacement preserves the playable chart and its collision bodies")
	store.clear_run()
