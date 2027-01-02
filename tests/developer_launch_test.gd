extends SceneTree

const State = preload("res://scripts/expedition_state.gd")
const Launch = preload("res://scripts/expedition/developer_launch.gd")
const Save = preload("res://scripts/persistence/expedition_save.gd")
const Rules = preload("res://encounters/expedition_rules.tres")
const MENU = preload("res://scenes/battle_setup.tscn")

var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)


func launch(mode: String, stage: int, rank: int) -> State:
	var state := State.new()
	state.start(0, Rules, 17891, Launch.configuration(mode, stage, rank))
	check(state.game_mode == mode and state.system_number == stage, "Launches %s at System %d" % [mode, stage])
	check(not state.can_jump() and state.hull == state.ship().hull_capacity, "Normal objectives and starting hull")
	return state


func ranks(state: State) -> Array:
	return state.encounters.filter(func(entry): return entry.kind == "battle").map(
		func(entry): return state.enemy_profile(entry).enemy_rank)


func verify_generation() -> void:
	check(Launch.configuration("warzone", 11, 2).is_empty(), "Stage range is bounded")
	check(Launch.configuration("warzone", 1, 3).is_empty(), "Tier range is bounded")
	var warzone := launch("warzone", 1, 0)
	check(warzone.warzone.is_lattice() and warzone.warzone.fleets.size() > 3, "Warzone uses the live lattice and fleets")
	check(warzone.homeworld_outcome.is_empty() and warzone.warzone_support_package().tier == "standard",
		"Skipped Homeworld uses standard support without invented history")
	check(warzone.service.kind == "service" and not warzone.warzone.objectives.is_empty(), "Warzone retains its shop and objectives")
	check(ranks(warzone).all(func(rank): return rank == 0), "Warzone System 1 supports Tier 1")
	check(ranks(launch("warzone", 1, -1)).all(func(rank): return rank == 0), "System 1 Automatic uses standard enemies")
	check(ranks(launch("warzone", 2, 1)).all(func(rank): return rank == 1), "Warzone System 2 supports Tier 2")
	check(ranks(launch("warzone", 2, 2)).all(func(rank): return rank == 2), "Warzone System 2 supports Tier 3")
	var normal := State.new()
	normal.start(0, Rules, 17891)
	check(normal.game_mode == "defense" and normal.next_campaign_operation() == "warzone", "Normal expedition starts with Homeworld")
	normal.defense.complete = true
	check(normal.generate_system(), "Normal campaign still enters Warzone")
	check(ranks(launch("warzone", 2, -1)) == ranks(normal), "System 2 Automatic follows normal Warzone tier policy")

	var defense := launch("defense", 2, 2)
	check(ranks(defense).all(func(rank): return rank == 2), "All Defense encounters, including reserves, use Tier 3")
	check(defense.defense.units.any(func(unit): return unit.status == "reserve") and defense.encounters.any(func(entry): return entry.kind == "poi"),
		"Defense retains reserves and points of interest")
	var original := launch("defense", 2, -1)
	check(defense.rng.state == original.rng.state and defense.faction_id == original.faction_id,
		"Override does not disturb the generation stream or faction selection")
	defense.defense.complete = true
	check(defense.generate_system() and defense.system_number == 3 and defense.developer_enemy_rank() == -1,
		"Jumping restores automatic difficulty while keeping the test session")

	var exploration := launch("exploration", 6, 0)
	check(ranks(exploration).all(func(rank): return rank == 0), "Exploration encounters use the selected tier")
	check(exploration.encounters.any(func(entry): return entry.get("mandatory_boss", false)),
		"Exploration retains the stage's mandatory encounter")
	check(exploration.salvage > 0 and not exploration.production_upgrades.is_empty(),
		"Skipped stages start with a modest progression budget")
	var late := launch("exploration", 10, 2)
	late.navigation_origin = State.FREE_DESTINATION
	late.begin_free_travel([10.0, 0.0, 10.0], 0.0)
	check(late.chasedown_unresolved(), "Exploration still generates chasedowns during travel")
	if late.chasedown_unresolved():
		var pursuit: Dictionary = late.encounters[late.chasedown_index]
		var enemy := late.enemy_profile(pursuit)
		check(enemy.enemy_rank == 2 and enemy.hull_capacity > pursuit.enemy_data.hull_capacity,
			"Dynamic enemies use the overridden tier and the selected stage scaling")
	var progressed := State.new()
	var options := Launch.configuration("warzone", 7, 1, "", "",
		{"seed": "17891", "progression": {"preset": 3, "discipline": "orion", "skill_points": 2,
			"upgrades": 3, "salvage": 20}})
	progressed.start(0, Rules, 0, options, State.SkillProgress.GRID)
	check(progressed.system_number == 7 and progressed.arsenal.inventory.size() == 7, "Late grid launches generate seeded stock")
	check(progressed.skills.purchased.size() == 12 and progressed.skills.unspent == 2 and progressed.skills.upgrades == 15,
		"The progression preset uses legal purchases and preserves bonus grants")
	check("orion" in progressed.skills.disciplines and progressed.salvage == 44 + progressed.warzone_support_package().salvage,
		"Selective discipline and additional Salvage apply alongside faction support")

func verify_titania_siege() -> void:
	var ships := preload("res://scripts/ships/ship_library.gd")
	var build := preload("res://scripts/build_profile.gd")
	var contract := preload("res://scripts/cards/card_effect_contract.gd")
	var card_library := preload("res://scripts/cards/card_library.gd")
	var stock: Resource = ships.TITANIA_LEGACY
	var alternate: Resource = ships.TITANIA_SIEGE
	var options := Launch.configuration("defense", 1, -1)
	var original := State.new()
	original.start(2, Rules, 1501, {}, State.SkillProgress.GRID)
	original.legacy_titania = true
	var fresh := State.new()
	fresh.start(2, Rules, 1501, {}, State.SkillProgress.GRID)
	var siege_payload := Save.encode(fresh)
	siege_payload.erase("titania_hull_revision")
	siege_payload.titania_siege_revision = true
	siege_payload.hull = 40
	var candidate: State = Save.new().decode(siege_payload, Rules)
	check(original.ship() == stock and candidate.ship() == alternate, "Legacy retains stock; earlier Siege payload restores Siege Doctrine")
	check(original.starting_discipline() == "titania" and candidate.starting_discipline() == "titania", "Both retain the Titania skill discipline")
	check(alternate.hull_capacity == 40 and alternate.shields == 6 and alternate.materials == 13 and alternate.energy == 14 and alternate.crew == 13 and alternate.synthesizer == 3 and alternate.reactor == 2 and alternate.quarters == 2, "Revised Siege Doctrine keeps Hull and restores Materials production")
	check(candidate.player_pool().size() == original.player_pool().size() and candidate.player_pool().has(alternate.signature_card) and not candidate.player_pool().has(stock.signature_card), "New signature, same deck size")
	for card in candidate.player_pool():
		check(contract.card(card).is_empty(), "Valid Siege card: " + card.card_name)
		check(card in card_library.CARDS, "Every new card is save-registered")
	for card in card_library.SHIP_EXCLUSIVE_CARDS:
		check(not card_library.REWARD_CARDS.has(card), "Exclusive Siege cards do not enter global rewards")
	var setup := candidate.preview_battle_setup(-1, ships.ENEMIES[0])
	check(setup.player_profile == alternate and setup.player_state.materials == alternate.materials and setup.player_cards.has(alternate.signature_card), "Authoritative space setup uses alternate deck and stats")
	var ground := preload("res://scripts/prototypes/planetary_lanes.gd").new()
	root.add_child(ground)
	ground.configure(alternate, ships.ENEMIES[0], candidate.player_pool(), 1501)
	check(ground.hands.player.signature_card == null and ground.hands.player.cards.all(ground.GroundCards.eligible) and ground.shared.player.synthesizer == alternate.synthesizer, "Ground opening excludes legacy trap signature but retains alternate production")
	ground.free()
	var effects := preload("res://scripts/cards/card_effects.gd")
	var last_stand := preload("res://cards/experimental/last_stand.tres")
	for health in [20, 19]:
		var actor := setup.player_state.snapshot()
		var target := setup.enemy_state.snapshot()
		actor.hull = health
		target.shields = 0
		var before: int = target.hull
		check(effects.play(last_stand, actor, target, null, true) and before - target.hull == (12 if health < 20 else 5), "Last Stand activates strictly below half Hull")
	var defender := setup.player_state.snapshot()
	var attacker := setup.enemy_state.snapshot()
	defender.shields = 0
	attacker.shields = 0
	attacker.crew = 20
	var barrage := preload("res://cards/27_missile_barrage.tres")
	var execution := preload("res://scripts/combat/combat_execution.gd")
	var armed := execution.resolve(alternate.signature_card, false, defender, attacker, null, null, "", false, 0)
	check(armed != null and armed.armed and defender.has("armed_trap"), "Reactive Bastion can be armed through the normal card action")
	var checkpoint := preload("res://scripts/combat/progression_checkpoint.gd")
	if defender.has("armed_trap"):
		var hand := {"cards": [alternate.signature_card.identity_key(), "", "", "", "", ""], "pending": []}
		check(checkpoint._valid_trap(defender.armed_trap, hand, 1), "Public Siege armed trap is accepted in a settled battle checkpoint")
		var invalid: Dictionary = defender.armed_trap.duplicate()
		invalid.strike += 1
		check(not checkpoint._valid_trap(invalid, hand, 1), "A tampered Siege reaction is rejected")
	var previous_hull: int = defender.hull
	var previous_attacker: int = attacker.hull
	check(effects.play(barrage, attacker, defender, null, true) and previous_hull - defender.hull == 9 and previous_attacker - attacker.hull == 6, "Reactive Bastion blocks seven of sixteen Hull damage and returns six")
	var other := State.new()
	other.start(0, Rules, 1501, options, State.SkillProgress.GRID)
	check(other.ship() == ships.PLAYERS[0], "Other ships never change")
	var normal: State = Save.new().decode(siege_payload, Rules)
	check(normal.ship() == alternate and normal.player_pool() == candidate.player_pool(), "Retained Siege payload restores the original revised deck")
	for id in normal.arsenal.inventory:
		check(not normal.owns_card(id), "Black Market stock excludes owned Siege starter identities")
	for base in [preload("res://cards/05_structural_reinforcement.tres"), preload("res://cards/16_missile_team.tres"), preload("res://cards/45_emergency_bulkheads.tres"), preload("res://cards/62_emergency_medical_team.tres")]:
		check(base.identity_key() in State.Arsenal.eligible([]) and base.identity_key() not in State.Arsenal.eligible(normal.owned_cards()), "Shared merchant identity remains available only when unowned")
	normal.grant_skill_points(2)
	check(normal.purchase_skill("titania/hull_capacity") and normal.purchase_skill("titania/reactive_foundry"), "A normal earned card enables a legal deck swap")
	normal.skills.upgrades = 3
	var signature_id: String = alternate.signature_card.identity_key()
	var stand_id: String = last_stand.identity_key()
	check(normal.spend_card_upgrade(signature_id) and normal.spend_card_upgrade(stand_id) and normal.set_card_equipped(stand_id, false), "New exclusive upgrades and equipped states use public progression")
	var promoted_save := Save.encode(normal)
	check(promoted_save.get("titania_siege_revision", false) and promoted_save.ship_id == "res://ships/player/titania.tres", "Retained Siege saves preserve canonical ship ID and version marker")
	var restored := Save.new().decode(promoted_save, Rules)
	check(restored != null and restored.ship() == alternate and restored.upgraded_cards[signature_id].upgrade_level == 1 and restored.upgraded_cards[stand_id].upgrade_level == 1 and restored._deck.unequipped.has(stand_id), "Current Siege cards and upgrades resume")
	original.skills.upgrades = 1
	var old_id: String = stock.signature_card.identity_key()
	check(original.spend_card_upgrade(old_id), "Original signature upgrade in pre-revision deck")
	var old_save := Save.encode(original)
	check(not old_save.has("titania_siege_revision") and old_save.ship_id == promoted_save.ship_id, "Historical Titania payload keeps its old shape")
	var old_restored := Save.new().decode(old_save, Rules)
	check(old_restored != null and old_restored.ship() == stock and old_restored.upgraded_cards[old_id].upgrade_level == 1 and not Save.encode(old_restored).has("titania_siege_revision"), "Pre-revision saves preserve original deck and signature upgrade")
	build.lock()
	var locked := State.new()
	locked.start(2, Rules, 1501, options, State.SkillProgress.GRID)
	check(locked.ship() == ships.PLAYERS[2] and locked.developer_test.is_empty(), "Lock rejects overrides but revised public Hull Doctrine remains")
	check(preload("res://scripts/tutorial/tutorial_profile.gd").unlock_fleet_for_testing() == ERR_UNAUTHORIZED, "Fleet unlock cannot be invoked when developer access is locked")
	check(candidate.ship() == alternate, "Active test keeps its launch snapshot")
	build.unlock(build.DEVELOPER_PIN)



func verify_titania_hull() -> void:
	var ships := preload("res://scripts/ships/ship_library.gd")
	var build := preload("res://scripts/build_profile.gd")
	var cards := preload("res://scripts/cards/card_library.gd")
	var effects := preload("res://scripts/cards/card_effects.gd")
	var contract := preload("res://scripts/cards/card_effect_contract.gd")
	var ground_cards := preload("res://scripts/prototypes/planetary_cards.gd")
	var execution := preload("res://scripts/combat/combat_execution.gd")
	var modifier := preload("res://scripts/combat_modifier.gd")
	var normal := State.new()
	var candidate := State.new()
	var other := State.new()
	build.set_titania_hull(false)
	check(not build.titania_hull_enabled(), "Hull Doctrine defaults off")
	var options := Launch.configuration("defense", 1, -1, "", "", {"titania_hull": true})
	build.set_titania_hull(true)
	normal.start(2, Rules, 1501, {}, State.SkillProgress.GRID)
	candidate.start(2, Rules, 1501, options, State.SkillProgress.GRID)
	other.start(0, Rules, 1501, options, State.SkillProgress.GRID)
	check(normal.ship() == ships.PLAYERS[2] and candidate.ship() == ships.TITANIA_HULL, "Opt-in affects only a new Titania Developer Test")
	check(other.ship() == ships.PLAYERS[0] and not other.developer_test.has("titania_hull"), "No effect on other ships")
	check(normal.starting_discipline() == candidate.starting_discipline(), "Variant retains Titania skill discipline")
	check(candidate.ship().hull_capacity == 40 and candidate.ship().shields == 6 and candidate.player_pool().size() == normal.player_pool().size(), "Keep base durability and 29-card pool")
	check(candidate.player_pool().has(preload("res://cards/experimental/last_stand.tres")) and not candidate.player_pool().has(ships.TITANIA_SIEGE.signature_card), "Last Stand retained; original Siege signature absent")
	var setup := candidate.preview_battle_setup(-1, ships.ENEMIES[0])
	check(setup.player_profile == ships.TITANIA_HULL and setup.player_cards.has(ships.TITANIA_HULL.signature_card), "Actual battle setup uses Hull Doctrine")
	var attack: Resource = cards.TITANIA_HULL_TEST_CARDS[0]
	var supply: Resource = cards.TITANIA_HULL_TEST_CARDS[1]
	var repair: Resource = cards.TITANIA_HULL_TEST_CARDS[2]
	for base in cards.TITANIA_HULL_TEST_CARDS:
		check(candidate.player_pool().has(base) and not cards.REWARD_CARDS.has(base), "Comparator starter only: " + base.card_name)
		check(cards.CARDS.has(base) == (base != supply) and normal.player_pool().has(base) == (base != supply), "Only the original 3-Hull Reclamation stays private")
		check(contract.card(base).is_empty(), "Valid definition: " + base.card_name)
		for level in range(3):
			var card: Resource = base.with_upgrade(level)
			check(contract.card(card).is_empty(), "Valid upgraded definition: " + card.card_name)
			var actor := setup.player_state.snapshot()
			var target := setup.enemy_state.snapshot()
			actor.hull = 18
			actor.shields = 6
			target.hull = 40
			target.shields = 0
			var initial := actor.duplicate(true)
			check(effects.play(card, actor, target, null, true), "Affordable card resolves: " + card.card_name)
			if base == attack:
				check(actor.hull == 14 and actor.shields == 6 and actor.energy == initial.energy - 6 and target.hull == 40 - [10, 13, 16][level], "Reactor Overload consumes Hull directly and deals exact damage")
			elif base == supply:
				check(actor.hull == 15 and actor.shields == 6 and actor.crew == initial.crew - 2 and actor.materials == initial.materials + [5, 7, 9][level], "Reclamation trades Hull and Crew for Materials")
			else:
				check(actor.hull == 18 + [9, 11, 13][level] and actor.materials == initial.materials - 6, "Below-half reconstruction restores stronger amount only once")
				actor = setup.player_state.snapshot()
				actor.hull = 20
				check(effects.play(card, actor, target, null, true) and actor.hull == 20 + [6, 8, 10][level], "Exactly half uses normal repair")
	for base in [attack, supply]:
		var actor := setup.player_state.snapshot()
		var target := setup.enemy_state.snapshot()
		actor.hull = base.effects.hull_sacrifice
		var initial := actor.duplicate(true)
		var enemy_initial := target.duplicate(true)
		check(not effects.can_pay(base, actor) and not effects.play(base, actor, target, null, true) and actor == initial and target == enemy_initial, "Unaffordable Hull cost makes no changes")
		check(execution.resolve(base, true, actor, target) != null and actor.hull == initial.hull, "Discard remains available without Hull cost")
	var actor := setup.player_state.snapshot()
	var target := setup.enemy_state.snapshot()
	actor.hull = 5
	target.shields = 0
	var old_target := target.duplicate(true)
	check(modifier.resolve_effects(attack, actor, target, {"kind": 4, "active": true}, null, {}, null, true) and actor.hull == 1 and actor.energy == 8 and target == old_target, "Nebula miss retains the paid Hull cost and misses damage")
	actor = setup.player_state.snapshot()
	target = setup.enemy_state.snapshot()
	actor.hull = 5
	target.hull = 40
	target.shields = 0
	check(modifier.resolve_effects(attack, actor, target, {"kind": 2, "active": true, "ion_factor": 2.0}, null, {}) and actor.hull == 1 and target.hull == 20, "Storm amplitude changes attack, not Hull cost")
	var compatible_siege: Array = ships.TITANIA_SIEGE.starting_cards.filter(func(card):
		return not card.effects.has("trap") and not bool(card.effects.get("swap_shields", false)))
	check(ground_cards.filtered(candidate.player_pool()) == compatible_siege, "Ground uses compatible ordinary Titania loadout, not orbital Hull sacrifice or traps")
	check(ground_cards.assault_equivalent(attack.with_upgrade(2)).identity_key() == ships.TITANIA_SIEGE.signature_card.identity_key(), "Ground signature substitutes original identity")
	check(ground_cards.assault_equivalent(attack.with_upgrade(2)).upgrade_level == 2, "Ground substitution respects earned upgrades")
	candidate.skills.upgrades = 1
	check(candidate.spend_card_upgrade(attack.identity_key()), "Private experimental cards can be upgraded during the test")
	var store := Save.new()
	store.path = "user://hull-test-isolation.json"
	store.clear_run()
	# The revised normal deck is deliberately not the unsaved comparator.
	var revised_supply := preload("res://cards/experimental/hull_reclamation_revised.tres")
	check(normal.ship().hull_capacity == 34 and normal.hull == 34 and normal.ship().synthesizer == 3 and normal.player_pool().size() == 29, "Fresh normal Titania is Hull Doctrine 34")
	check(normal.player_pool().has(revised_supply) and revised_supply in cards.CARDS and not revised_supply in cards.REWARD_CARDS, "Revised supply is save-registered and not a shared reward")
	check(ground_cards.filtered(normal.player_pool()) == compatible_siege, "Public ground pool keeps only eligible Siege equivalents")
	var normal_setup := normal.preview_battle_setup(-1, ships.ENEMIES[0])
	check(normal_setup.player_profile == ships.PLAYERS[2] and normal_setup.player_state.hull_capacity == 34 and normal_setup.player_cards.has(attack), "Normal combat uses revised profile and signature")
	for level in range(3):
		var revised_card := revised_supply.with_upgrade(level)
		var payer := normal_setup.player_state.snapshot()
		var opponent := normal_setup.enemy_state.snapshot()
		payer.hull = 3
		var starting_materials: int = payer.materials
		check(effects.play(revised_card, payer, opponent, null, true) and payer.hull == 1 and payer.materials == starting_materials + [5, 7, 9][level], "Revised Reclamation pays exactly 2 Hull at each tier")
		payer.hull = 2
		var unchanged := payer.duplicate(true)
		check(not effects.can_pay(revised_card, payer) and not effects.play(revised_card, payer, opponent, null, true) and payer == unchanged, "Revised Reclamation cannot consume final Hull")
	normal.skills.upgrades = 2
	check(normal.spend_card_upgrade(attack.identity_key()) and normal.spend_card_upgrade(revised_supply.identity_key()), "Public doctrine upgrades use normal progression")
	var fresh_save := Save.encode(normal)
	check(fresh_save.get("titania_hull_revision", false) and not fresh_save.has("titania_siege_revision") and fresh_save.ship_id == "res://ships/player/titania.tres", "New revision retains canonical save identity")
	var bad_save := fresh_save.duplicate(true)
	bad_save.titania_siege_revision = true
	check(Save.new().decode(bad_save, Rules) == null, "Conflicting Titania revisions rejected")
	check(store.save_run(normal), "Ordinary revised Titania can save")
	var saved := FileAccess.get_file_as_bytes(store.path)
	check(not store.save_run(candidate) and FileAccess.get_file_as_bytes(store.path) == saved, "Experimental save attempt preserves ordinary save")
	var restored := store.load_run().state as Resource
	check(restored != null and restored.ship() == ships.PLAYERS[2] and restored.hull == 34 and restored.upgraded_cards[attack.identity_key()].upgrade_level == 1 and restored.upgraded_cards[revised_supply.identity_key()].upgrade_level == 1, "Resume preserves revised Hull Doctrine and upgrades")
	store.clear_run()
	build.lock()
	var locked := State.new()
	locked.start(2, Rules, 1501, options, State.SkillProgress.GRID)
	check(not build.titania_hull_enabled() and locked.ship() == ships.PLAYERS[2], "Lock blocks new experimental launches")
	check(candidate.ship() == ships.TITANIA_HULL, "Existing unsaved session keeps selected deck")
	build.unlock(build.DEVELOPER_PIN)


func click(control: Control, touch: bool = false) -> void:
	for down in [true, false]:
		if touch:
			var event := InputEventScreenTouch.new()
			event.position = root.get_screen_transform() * control.get_global_rect().get_center()
			event.pressed = down
			Input.parse_input_event(event)
			Input.flush_buffered_events()
		else:
			var event := InputEventMouseButton.new()
			event.position = control.get_global_rect().get_center()
			event.button_index = MOUSE_BUTTON_LEFT
			event.pressed = down
			root.push_input(event, true)
		await process_frame


func keyboard(key: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.pressed = down
		root.push_input(event, true)
		await process_frame


func verify_menu() -> void:
	root.size = Vector2i(960, 540)
	var store := Save.new()
	store.path = "user://developer-launch-normal.json"
	store.clear_run()
	var normal := State.new()
	normal.start(2, Rules, 1723)
	if not store.save_run(normal):
		check(false, "Writes a normal save fixture: " + store.error)
		return
	var saved := FileAccess.get_file_as_bytes(store.path)
	var menu = MENU.instantiate()
	menu.save_store = store
	root.add_child(menu)
	current_scene = menu
	menu.showcase.skip_cinematics = true
	if menu.showcase.phase != menu.showcase.Phase.PRESS_TO_PLAY:
		menu.showcase.advance()
	menu._reveal_title_menu()
	await process_frame
	if not menu.title_settings_button.is_visible_in_tree():
		check(false, "Settings are available at the title menu")
		return
	menu.continue_fade_duration = 0.02
	menu.map_reveal_duration = 0.02
	menu._select(2)
	await click(menu.title_settings_button)
	var tutorial := preload("res://scripts/tutorial/tutorial_profile.gd")
	check(tutorial.reset_for_testing() == OK and not tutorial.fleet_unlocked(), "FTUE reset locks the fleet")
	menu.settings_button.menu._refresh_developer_controls()
	var unlock := menu.settings_button.menu.find_child("UnlockTestFleet", true, false) as Button
	check(unlock != null and not unlock.disabled and unlock.is_visible_in_tree() and menu.start_button.disabled, "Locked fleet and developer unlock button are visible")
	if unlock != null:
		menu.settings_button.menu._settings_scroll.ensure_control_visible(unlock)
		await process_frame
		await click(unlock)
		check(tutorial.fleet_unlocked() and not tutorial.skipped() and not tutorial.opening_complete() and not menu.start_button.disabled, "Fleet unlock enables ship selection independently of FTUE")
		var reset_button: Button = menu.settings_button.menu._force_ftue_button
		menu.settings_button.menu._settings_scroll.ensure_control_visible(reset_button)
		await process_frame
		await click(reset_button)
		check(not tutorial.fleet_unlocked() and not unlock.disabled and menu.start_button.disabled, "Force FTUE restores the lock and re-enables the unlock button")
	check(menu.settings_button.menu.find_child("TitaniaSiegePreview", true, false) == null, "Obsolete Siege experiment toggle is gone")
	var hull_toggle := menu.settings_button.menu.find_child("TitaniaHullPreview", true, false) as CheckButton
	check(hull_toggle != null and hull_toggle.is_visible_in_tree() and not hull_toggle.button_pressed, "Title developer settings shows Hull Doctrine, default off")
	if hull_toggle != null:
		menu.settings_button.menu._settings_scroll.ensure_control_visible(hull_toggle)
		await process_frame
		await click(hull_toggle)
		check(preload("res://scripts/build_profile.gd").titania_hull_enabled(), "Real Settings input enables Hull Doctrine")
	await click(menu.settings_button.menu.main_menu_button)
	var dialog = menu.developer_menu
	if not is_instance_valid(dialog):
		check(false, "Mouse input opens Developer Testing from Settings")
		return
	check(paused and root.gui_get_focus_owner() == dialog.mode, "Opening the menu pauses the title and focuses Game Mode")
	for dimensions in [Vector2i(1280, 720), Vector2i(1680, 720), Vector2i(686, 384), Vector2i(960, 540)]:
		root.size = dimensions
		for frame in 4:
			await process_frame
		for control in [dialog.mode, dialog.stage, dialog.difficulty, dialog.back_button, dialog.launch_button]:
			check(root.get_visible_rect().encloses(control.get_global_rect()), "Test controls fit at %s" % dimensions)
	dialog.mode.select(1)
	dialog.stage.select(4)
	dialog._update_scenario_selectors()
	root.size = Vector2i(686, 384)
	for frame in 4: await process_frame
	for control in [dialog.formation, dialog.faction, dialog.back_button, dialog.launch_button]:
		check(control.is_visible_in_tree() and root.get_visible_rect().encloses(control.get_global_rect()),
			"Later Starfront selectors fit compact landscape")
	await click(dialog.geography_button, true)
	check(dialog.geography_rows.visible and not dialog.setup_rows.visible, "Touch opens separate environment options")
	for option in [dialog.environment, dialog.system_size, dialog.home_region, dialog.binary, dialog.expedition_seed]:
		check(root.get_visible_rect().encloses(option.get_global_rect()), "Environment option fits Android landscape")
	await click(dialog.geography_button, true)
	check(dialog.setup_rows.visible and not dialog.geography_rows.visible, "Touch returns to scenario options")

	await click(dialog.formation, true)
	check(dialog.formation.get_popup().visible, "Touch opens the Formation selector")
	dialog.formation.get_popup().hide()
	dialog.stage.select(2)
	dialog._update_scenario_selectors()
	check(dialog.formation.is_item_disabled(4) and dialog.formation.is_item_disabled(5),
		"System 3 rules out late formations in the selector")
	dialog.mode.select(0)
	dialog.stage.select(0)
	dialog._update_scenario_selectors()
	dialog.mode.grab_focus()
	await keyboard(KEY_TAB)
	check(root.gui_get_focus_owner() == dialog.stage, "Keyboard advances between selectors")
	await keyboard(KEY_TAB)
	check(root.gui_get_focus_owner() == dialog.difficulty, "Keyboard reaches Enemy Difficulty")
	await click(dialog.difficulty, true)
	var tiers: PopupMenu = dialog.difficulty.get_popup()
	check(tiers.visible, "Touch opens the difficulty dropdown")
	tiers.hide()
	dialog.difficulty.select(1)
	await click(dialog.launch_button, true)
	var launch_deadline := Time.get_ticks_msec() + 20000
	while (current_scene == menu or current_scene.has_node("SceneLoadingCover") or paused) and Time.get_ticks_msec() < launch_deadline: await process_frame
	if current_scene == menu:
		check(false, "Simulated touch activates Launch Test")
		return
	var test = current_scene
	check(test.state.is_warzone() and test.state.system_number == 1 and test.state.developer_enemy_rank() == 0,
		"Launch Test enters Warzone directly at the chosen settings")
	check(not test.persistence_enabled and not paused, "The unsaved test map is interactive")
	check(test.state.ship().subtitle == "Hull Doctrine", "Actual title launch uses the selected Hull test profile")
	check(test.screen.overview_hud.system_name.begins_with("Test ·"), "The map identifies the session as a test")
	var fight: int = -1
	for index in test.state.encounters.size():
		if test.state.encounters[index].kind != "battle":
			continue
		var fleet: Dictionary = test.state.warzone_fleet(index)
		if not fleet.is_empty() and test.state.warzone.active(fleet):
			test.state.navigation.checkpoint_position(State.Defense.wire(fleet.position))
			if test.state.can_engage(index):
				fight = index
				break
	check(fight >= 0, "Warzone presents a playable encounter")
	if fight >= 0:
		test.start_battle(fight, 701)
		check(is_instance_valid(test.battle), "The existing combat scene starts")
		if is_instance_valid(test.battle):
			check(test.battle.hand.cards[0].card_name == "Reactor Overload", "Actual battle opening contains Hull Doctrine signature")
			var settings = test.battle.settings_button.menu
			check(settings.main_menu_button.text == "Exit Developer Test", "Battle settings offer test exit")
			test.state.salvage += 50
			test._save_progress()
			var director = test.battle.cinematic_director
			if director.skip_button.is_visible_in_tree():
				await click(director.skip_button, true)
			await process_frame
			await click(test.battle.settings_button)
			var lethal_hit := test.battle.settings_button.find_child("DeveloperOneHitKill", true, false) as CheckButton
			check(lethal_hit != null and not lethal_hit.button_pressed, "Developer battle toggle starts off")
			if lethal_hit != null:
				await click(lethal_hit, true)
				check(lethal_hit.button_pressed and test._developer_one_hit_kill and test.battle.developer_one_hit_kill,
					"Touch enables One-Hit Kill and retains it on the expedition")
			await click(test.battle.settings_button.settings_option)
			await process_frame
			check(settings.shade.visible, "Battle settings open after the intro")
			await click(settings.main_menu_button)
	var exit_deadline := Time.get_ticks_msec() + 20000
	while (current_scene == test or current_scene.has_node("SceneLoadingCover")) and Time.get_ticks_msec() < exit_deadline: await process_frame
	check(current_scene != test and current_scene.saved_run.state.seed_used == 1723,
		"Exit restores the original Continue Expedition")
	check(FileAccess.get_file_as_bytes(store.path) == saved, "The normal save remains byte-for-byte identical")
	if current_scene != test:
		menu = current_scene
		menu._open_developer_testing()
		check(menu.developer_menu.difficulty.selected == 1, "The chosen configuration is remembered in this session")
		await keyboard(KEY_ESCAPE)
		await create_timer(0.18, true).timeout
		check(not paused, "Backing out restores title interaction")
	current_scene.queue_free()
	await process_frame
	store.clear_run()
	preload("res://scripts/build_profile.gd").set_titania_hull(false)


func verify_live_lethal_hit() -> void:
	var host = load("res://scenes/expedition.tscn").instantiate()
	host.developer_test = Launch.configuration("warzone", 1, 0)
	host.play_system_intro = false
	root.add_child(host)
	var state: State = host.state
	state.navigation.checkpoint_position(State.Defense.wire(state.warzone_fleet(0).position))
	host.start_battle(0, 1234)
	var board = host.battle
	var toggle := board.settings_button.find_child("DeveloperOneHitKill", true, false) as CheckButton
	toggle.button_pressed = true
	board.battle_effects.enabled = false
	board.modifier.configure(0)
	var card := CardData.new()
	card.effects = {"damage": 1}
	board.player_shields = 100
	board.enemy_shields = 100
	var hull: int = board.player_hull
	board._resolve_card("enemy", 0, false, card)
	check(board.player_hull == hull and board.player_shields == 99 and board.winner.is_empty(),
		"Enemy attacks ignore the developer toggle")
	board._resolve_card("player", 0, false, card)
	check(board.winner == "player" and board.result_recorded and state.warzone.player_victories == 1
		and state.encounters[0].completed and state.pending_choice.is_empty() and state.skills.unspent > 0,
		"A shielded enemy is defeated through normal Warzone victory and rewards")
	host._battle_finished(board)
	state.navigation.checkpoint_position(State.Defense.wire(state.warzone_fleet(1).position))
	host.start_battle(1, 1235)
	check(is_instance_valid(host.battle) and host.battle.developer_one_hit_kill,
		"The next encounter inherits the enabled toggle")
	host._remove_battle()
	host.start_expedition()
	check(not host._developer_one_hit_kill, "A new test expedition resets the toggle")
	host.free()
	await process_frame


func run() -> void:
	verify_generation()
	verify_titania_siege()
	verify_titania_hull()
	await verify_live_lethal_hit()
	await verify_menu()
	print("Developer launch: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
