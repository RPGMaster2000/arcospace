extends SceneTree

const State = preload("res://scripts/expedition_state.gd")
const Save = preload("res://scripts/persistence/expedition_save.gd")
const Graph = State.SkillGraph
const Rules = preload("res://encounters/expedition_rules.tres")

var failures := 0


func _initialize() -> void:
	var catalog_counts := {"thunderbolt": 8, "titania": 6, "ganymede": 7,
		"callisto": 7, "orion": 8, "endeavour": 8, "universal": 0}
	check(Graph.nodes().size() == 135 and Graph.Catalog.REGIONS.size() == 7, "128 purchasable nodes and seven starts")
	for error in Graph.validate():
		check(false, error)
	check(Graph.Catalog.MERCHANT.size() == 30, "Merchant contains the explicit 30 identities")
	var capstones := 0
	for region in catalog_counts:
		var count := 0
		for node in Graph.nodes().values():
			if node.region != region or node.effect != "card":
				continue
			count += 1
			capstones += int(Graph.cards()[node.card].tier == 3)
		check(count == catalog_counts[region], "Authored card count for " + region)
	check(capstones == 13, "Thirteen Tier III capstones")
	for card in Graph.Cards.PROTOTYPES:
		check(card.with_upgrade(2).upgrade_level == 2 and card.with_upgrade(2).cost == card.cost, "Both prototype upgrades: " + card.card_name)
	_test_run()
	_test_complete_grid()
	_test_discoveries_and_transition()
	print("Expedition skill grid: %d failures" % failures)
	quit(1 if failures else 0)


func _test_run() -> void:
	var rules := Rules.duplicate()
	rules.game_mode = "exploration"
	rules.warzone_campaign_enabled = false
	rules.log_rolls = false
	var state := State.new()
	state.start(1, rules, 88115, {}, State.SkillProgress.GRID)
	check(state.skills.disciplines == ["thunderbolt", "universal"], "Starting discipline and Universal")
	check(state.player_pool().size() == 29 and state.deck_limit() == 34, "Starter identities and deck capacity")
	state.grant_skill_points(12)
	check(state.purchase_skill("thunderbolt/energy"), "Entry node purchasable")
	check(state.purchase_skill("thunderbolt/tactical_assessment"), "Adjacent identity acquired")
	check(state.purchase_skill("thunderbolt/coordinated_assault"), "Deepening branch")
	check(state.purchase_skill("thunderbolt/execution_beam"), "Fourth node")
	check(state.purchase_skill("thunderbolt/ion_interdictor"), "Fifth node")
	check(state.skills.pending_disciplines == 1 and state.skills.unspent == 7 and state.skills.upgrades == 5, "Milestone and one entitlement per node")
	check(state.purchase_skill("universal/U01"), "Universal circle entry")
	check(state.skills.pending_disciplines == 1, "Universal purchases excluded")
	var id := "res://cards/61_tactical_assessment.tres"
	check(state.set_card_equipped(id, false), "Unequip an owned identity")
	check(state.spend_card_upgrade(id) and state.spend_card_upgrade(id), "Consecutive upgrades on an unequipped identity")
	check(not state.spend_card_upgrade(id) and state.skills.upgrades == 4, "Maximum preserves banked upgrades")
	check(not state.set_card_equipped(state.ship().signature_card.identity_key(), false), "Signature equipment is protected")
	var snapshot := Save.encode(state)
	var codec := Save.new()
	var restored: Resource = codec.decode(JSON.parse_string(JSON.stringify(snapshot)), rules)
	check(restored != null, "Grid checkpoint round trip")
	if restored == null:
		return
	check(restored.skills.pending_disciplines == 1 and restored.unlock_discipline("orion"), "Pending opportunity survives, unlock is free")
	check(restored.skills.upgrades == 4 and not restored.unlock_discipline("titania"), "No extra unlock or upgrade")
	check(restored.set_card_equipped(id, true) and restored.upgraded_cards[id].upgrade_level == 2, "Owned upgrade survives save and equip")
	check(restored.arsenal.inventory == state.arsenal.inventory and restored.arsenal.inventory.size() == 7, "Persistent seven-card inventory")
	check(restored.merchant_price("res://cards/02_shield_array.tres") == 9, "Tier I uses printed base cost")
	check(restored.merchant_price("res://cards/89_industrial_conversion.tres") == 20, "Tier II premium")
	_test_arsenal(restored)
	_test_battle(restored)


func _test_arsenal(state: Resource) -> void:
	# Service presence is the normal purchase gate. Star systems without a dock
	# still generate their stock, so attach the existing outpost for this fixture.
	if state.service.is_empty():
		state.service = {"kind": "service", "poi": state.rules.trading_outpost}
	state.salvage = 300
	check(state.purchase_progression_service("research", state.service_revision), "Research is available")
	check(not state.purchase_progression_service("research", state.service_revision), "Research limited per system")
	check(state.station_progression_price("upgrade") == 6, "First paid upgrade price")
	check(state.purchase_progression_service("upgrade", state.service_revision) and state.station_progression_price("upgrade") == 10, "Upgrade premium accumulates")
	for price in [12, 18, 24]:
		check(state.station_progression_price("shield") == price, "Shield preparation price")
		check(state.purchase_progression_service("shield", state.service_revision), "Purchase Shield preparation")
	check(state.arsenal.shields == 15 and state.station_progression_price("shield") < 0, "Purchased Shields capped at 15")
	check(state.purchase_progression_service("random", state.service_revision), "Commit Random Arsenal")
	var offers: Array = state.arsenal.random_offers.duplicate()
	check(offers.size() == 3 and not state.purchase_progression_service("random", state.service_revision), "No free reroll")
	check(state.arsenal.random_offers == offers, "Pending offer stable")
	check(state.choose_arsenal_card(offers[0], state.service_revision), "Committed offer grants ownership")
	check(not state.choose_arsenal_card(offers[1], state.service_revision), "Pending selection consumed")
	for offered in state.arsenal.inventory:
		if not state.owns_card(offered):
			check(state.purchase_merchant_card(offered, state.service_revision), "Purchase a visible card")
			check(not state.purchase_merchant_card(offered, state.service_revision), "Sold card cannot be purchased twice")
	check(state.player_pool().size() == 34 and state.owned_cards().size() > 34, "Collection continues growing at the equip limit")


func _test_battle(state: Resource) -> void:
	var battle_index := -1
	for index in state.encounters.size():
		if state.encounters[index].kind == "battle":
			battle_index = index
			break
	check(battle_index >= 0, "Deterministic system has a battle")
	if battle_index < 0:
		return
	var setup: RefCounted = state.prepare_battle(battle_index)
	check(setup.player_state.energy == state.ship().energy + 4, "Starting Energy includes two separate purchased bonuses")
	check(setup.player_state.shields == state.ship().shields + 15 and state.arsenal.shields == 0, "Purchased Shields applied once")
	var result := State.BattleResult.new()
	result.system_number = state.system_number
	result.encounter_index = battle_index
	result.winner = "player"
	result.player_hull = state.hull
	result.salvage = state.salvage
	var reward: int = state.battle_upgrade_count(result)
	var previous: int = state.skills.earned
	check(state.record_battle(result), "Commit battle")
	check(result.skill_points == reward and state.skills.earned == previous + reward, "Existing battle allowance converted to SP")
	check(state.upgrades_remaining == 0 and state.pending_choice.is_empty(), "No legacy victory offer")
	check(not state.record_battle(result), "Battle cannot grant a second reward")


func _test_complete_grid() -> void:
	var rules := Rules.duplicate()
	rules.game_mode = "exploration"
	rules.warzone_campaign_enabled = false
	var expedition := State.new()
	expedition.start(1, rules, 53245, {}, State.SkillProgress.GRID)
	expedition.grant_skill_points(135)
	var nodes := Graph.nodes()
	for index in 128:
		if expedition.skills.pending_disciplines > 0:
			for discipline in State.SkillProgress.SHIP_DISCIPLINES:
				if expedition.unlock_discipline(discipline):
					break
		var accessible := nodes.values().filter(func(node): return expedition.skills.accessible(node, nodes))
		if accessible.is_empty():
			check(false, "All nodes remain reachable after buying %d" % index)
			return
		var node: Dictionary = accessible[0]
		if node.effect == "production_choice":
			check(not expedition.purchase_skill(node.id), "Power Core requires an explicit family")
		check(expedition.purchase_skill(node.id, "quarters" if node.effect == "production_choice" else ""), "Purchase " + node.id)
	check(expedition.skills.disciplines.size() == 7 and expedition.skills.pending_disciplines == 0, "All six ship disciplines and Universal unlocked")
	check(expedition.owned_cards().size() == 29 + 44, "Every authored card unlock grants a unique identity")
	check(expedition.skills.upgrades == 135 and expedition.skills.unspent == 0, "Exhaustion banks remaining points")
	check(expedition.skills.choices["universal/U14"] == "quarters", "Power Core commits once")
	expedition.grant_skill_points(3)
	check(expedition.skills.upgrades == 138 and expedition.skills.unspent == 0, "Combat progression can continue at grid exhaustion")
	var restored: Resource = Save.new().decode(JSON.parse_string(JSON.stringify(Save.encode(expedition))), rules)
	check(restored != null and restored.skills.choices["universal/U14"] == "quarters" and restored.skill_bonuses() == expedition.skill_bonuses(), "Full grid and Power Core survive save")


func _test_discoveries_and_transition() -> void:
	var rules := Rules.duplicate()
	rules.game_mode = "exploration"
	rules.warzone_campaign_enabled = false
	rules.log_rolls = false
	var expedition := State.new()
	expedition.start(1, rules, 88115, {}, State.SkillProgress.GRID)
	var derelict := preload("res://encounters/derelict_starship.tres")
	var raiders := preload("res://encounters/raider_cache.tres")
	expedition.production_upgrades["quarters"] = 6
	var base_hull := expedition.hull
	for index in 3:
		expedition.encounters[index] = {"kind": "poi", "title": "Discovery",
			"poi": derelict if index < 2 else raiders, "completed": false}
	check(expedition.resolve_approach(0, 1, 0.99), "Failed ordinary discovery commits")
	check(expedition.skills.earned == 0 and expedition.salvage == 2 and expedition.modifier_value("crew") == -3, "Failure penalty and unrelated Salvage remain")
	check(not expedition.resolve_approach(0, 1, 0.0), "Cannot repeat a failed or successful discovery")
	check(expedition.resolve_approach(1, 1, 0.0), "Ordinary card discovery succeeds")
	check(expedition.resolve_approach(2, 3, 0.0), "Exceptional card discovery succeeds")
	check(expedition.skills.earned == 3 and expedition.owned_cards().size() == 29 and expedition.pending_choice.is_empty(), "Ordinary and exceptional awards replace cards with SP")
	check(expedition.salvage == 21 and expedition.hull == base_hull - 4, "Discovery Salvage and Hull consequences preserved")
	expedition.ftl_access = true
	expedition.arsenal.upgrades_bought = 4
	expedition.arsenal.research_bought = true
	expedition.arsenal.shields = 10
	check(expedition.generate_system(), "Finished system advances")
	check(expedition.skills.earned == 5 and expedition.skills.completed_system == 1, "System completion awards once")
	check(expedition.arsenal.upgrades_bought == 0 and not expedition.arsenal.research_bought and expedition.arsenal.shields == 10, "System counters reset while unused preparation carries")


func check(condition: bool, issue: String) -> void:
	if not condition:
		failures += 1
		push_error(issue)
