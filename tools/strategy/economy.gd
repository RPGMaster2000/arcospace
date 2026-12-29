extends RefCounted
## Preferences, never substitute prices or rewards. The owner performs each transaction.
const ORDERS = {
	"repair":["repair","plating","shield","upgrade","research"],
	"invest":["research","merchant","random","upgrade","repair","shield"],
	"counter":["turret","disruption","ion","repair","shield"],
	"reserve":["repair","supplies","research","shield"],
	"adaptive":["repair","research","disruption","upgrade","shield","ion","plating","supplies"],
}
var policy: String
var pilot: RefCounted
var row: Dictionary
var rotation: int

func _init(name: String, driver: RefCounted, data: Dictionary) -> void:
	policy = name
	pilot = driver
	row = data
	rotation = data.seed
	row.merge({"spent":{}, "buys":{}, "uses":{}, "short":{}, "offered":{}, "skills":{}, "upgrades":{}, "acquired":{}})

func count(bucket: Dictionary, key: String, amount := 1) -> void:
	bucket[key] = bucket.get(key, 0) + amount

func paid(key: String, cost: int) -> void:
	count(row.buys, key)
	count(row.spent, key, cost)

func preferred(cards: Array) -> Resource:
	var best: Resource = cards.front()
	for card in cards:
		if pilot.preference(card) > pilot.preference(best): best = card
	return best

func settle(s: Resource) -> void:
	for attempt in 8:
		match s.pending_choice:
			"upgrade": s.choose_upgrade(preferred(s.upgrade_candidates()).identity_key())
			"battle_reward": s.choose_battle_reward(false)
			"card": s.choose_card(s.card_offers.find(preferred(s.card_offers)))
			"card_batch","replace": s.decline_over_limit_reward()
			_: break
	assert(s.pending_choice.is_empty())
	if not s.can_manage_progression(): return
	var nodes: Dictionary = s.SkillGraph.nodes()
	for point in s.skills.unspent:
		for id in s.skills.SHIP_DISCIPLINES:
			if s.skills.pending_disciplines <= 0: break
			s.unlock_discipline(id)
		var best := -INF
		var pick := {}
		for node in nodes.values():
			if not s.skills.accessible(node, nodes): continue
			var score := 1.0
			match node.effect:
				"production_choice": score = 7
				"stat":
					score = 3
					if node.stat in ["reactor","synthesizer","quarters"]: score = 6
					if node.stat in ["hull_capacity","shields"]: score = 8 if policy == "repair" else 4
				"card": score = pilot.preference(s.SkillGraph.cards()[node.card]) + (4 if policy == "invest" else 0)
				"victory_repair","victory_salvage": score = 6
			if score > best:
				best = score
				pick = node
		if pick.is_empty(): break
		var production: String = {"defense":"synthesizer","systems":"quarters"}.get(pilot.weights[5],"reactor")
		var ok: bool = s.purchase_skill(pick.id, production if pick.effect == "production_choice" else "")
		assert(ok)
		count(row.skills, pick.id)
	# F keeps grid upgrade entitlements unspent, including purchased ones.
	if row.get("arm") == "F": return
	for entitlement in s.skills.upgrades:
		var options: Array = s.upgrade_candidates()
		if options.is_empty(): break
		var card := preferred(options)
		var ok: bool = s.spend_card_upgrade(card.identity_key())
		assert(ok)
		count(row.upgrades, card.card_name)

func field(s: Resource) -> void:
	if not s.can_navigate() or s.defense.complete: return
	var target: float = {"repair":1.0,"invest":0.55,"reserve":0.48,"counter":0.6,"adaptive":0.85}[policy]
	s.field_repairs_open = true
	var amount := mini(s.field_repair_limit(), ceili(target * s.hull_capacity()) - s.hull)
	if amount <= 0: return
	var before: int = s.salvage
	var ok: bool = s.field_repair(amount, s.service_revision)
	assert(ok)
	paid("field", before - s.salvage)
	count(row.uses, "field_hp", amount)

func visit(s: Resource) -> bool:
	if s.service.is_empty() or s.navigation_origin == s.SERVICE_INDEX or row.stops >= 2: return false
	var minimum: int = {"repair":12,"invest":10,"counter":8,"reserve":35,"adaptive":16}[policy]
	return s.salvage >= minimum and (row.stops == 0 or row.battles > row.last_stop + 1)

func dock(s: Resource) -> void:
	assert(s.navigation_origin == s.SERVICE_INDEX and not s.navigation.leg_active)
	row.stops += 1
	row.last_stop = row.battles
	var order: Array = ORDERS[policy].duplicate()
	# Rotate equally plausible first choices, independent of the sector RNG stream.
	if policy in ["counter","invest"]:
		var first: int = (rotation + row.stops) % (3 if policy == "counter" else 4)
		order.push_front(order.pop_at(first))
	if policy == "adaptive" and s.defense.integrity < 60: order.push_front("turret")
	for item in order:
		if row.get("arm") == "G" and item in ["turret","disruption","ion"]: continue
		if row.get("arm") == "H" and item == "plating": continue
		var funds: int = s.salvage - (12 if policy == "reserve" and s.hull > 10 else 0)
		var revision: int = s.service_revision
		var slot := -1
		var qty := 1
		var id := ""
		var cost := -1
		match item:
			"repair","plating":
				if (item == "plating") != s.station_plating_mode() or s.hull >= s.station_hull_ceiling(): continue
				for i in s.service.poi.approaches.size():
					if s.service_is_repair(i): slot = i
				if slot < 0: continue
				qty = maxi(1, mini(s.station_repair_limit(), floori(float(funds) / s.station_hull_unit_cost())))
				cost = s.service_cost(slot, qty)
			"supplies":
				for i in s.service.poi.approaches.size():
					if s.service.poi.approaches[i].success.resource_choice > 0: slot = i
				if slot < 0: continue
				cost = s.service_cost(slot)
			"turret":
				if s.turret_purchase_locked_reason() == "Turret capacity reached": continue
				cost = s.defense.tuning.turret_salvage_cost
			"ion","disruption":
				if s.pulse_count(item) >= s.Pulses.CAPACITY: continue
				cost = s.Pulses.PRICE[item]
			"merchant":
				var options := []
				for key in s.arsenal.inventory:
					if not s.owns_card(key): options.append(s.SkillGraph.cards()[key])
				if options.is_empty(): continue
				id = preferred(options).identity_key()
				cost = s.merchant_price(id)
			_: cost = s.station_progression_price(item)
		if cost < 0: continue
		count(row.offered, item)
		if cost > s.salvage: count(row.short, item)
		if cost > funds: continue
		var before: int = s.salvage
		var ok := false
		match item:
			"repair","plating","supplies": ok = s.purchase_service(slot, revision, qty)
			"turret": ok = s.purchase_turret(revision)
			"ion","disruption": ok = s.purchase_pulse(item, revision)
			"merchant": ok = s.purchase_merchant_card(id, revision)
			_: ok = s.purchase_progression_service(item, revision)
		if not ok: continue
		assert(before - s.salvage == cost and s.service_revision > revision)
		paid(item, cost)
		if item == "random":
			var offers: Array = s.arsenal.random_offers.map(func(key): return s.SkillGraph.cards()[key])
			id = preferred(offers).identity_key()
			ok = s.choose_arsenal_card(id, s.service_revision)
			assert(ok)
		if not id.is_empty(): count(row.acquired, s.SkillGraph.cards()[id].card_name)
		if item == "supplies":
			ok = s.choose_attribute({"defense":"materials","systems":"crew"}.get(pilot.weights[5],"energy"))
			assert(ok)
		elif slot >= 0: count(row.uses, item + "_hp", qty)
	settle(s)

func deploy(s: Resource, player: Vector3) -> void:
	var fleet = s.defense
	if s.pulse_count("disruption") > 0 and s.fire_pulse("disruption"): count(row.uses, "disruption")
	for unit in fleet.units:
		if not fleet.available(unit): continue
		if s.pulse_count("ion") > 0 and s.fire_pulse("ion", unit.encounter): count(row.uses,"ion")
		if s.can_place_turret():
			for distance in [3.0,5.0,8.0,12.0]:
				if s.place_turret(fleet.home.move_toward(unit.position, distance)):
					count(row.uses,"turret")
					break
		if s.can_place_decoy():
			var at := player.move_toward(unit.position, 3.0)
			if not fleet.decoy_targets(at, fleet.tuning.decoy_attraction_radius).is_empty() and s.deploy_decoy(at):
				count(row.uses,"decoy")

func approach(s: Resource, index: int) -> int:
	var choices: Array = s.poi_approaches(index)
	var best := -INF
	var pick := -1
	for slot in choices.size():
		var item: Resource = choices[slot]
		if not s.locked_reason(item).is_empty(): continue
		var reward: Dictionary = item.get_meta("strategic_reward", {})
		var score := float(reward.get("salvage", 0)) + float(reward.get("hull", 0)) * (1.5 if s.hull < s.hull_capacity() else 0.0)
		if reward.has("salvage_range"): score += 9
		if reward.has("mothership") and not s.defense.mothership_destroyed(): score += 16
		if reward.has("production"): score += 9
		if reward.has("cards"): score += 14 if policy == "invest" else 6
		if reward.has("next_battle"): score += 5
		if reward.has("extraction"): score += 12
		if reward.has("fuel"): score += 7
		for key in ["pulse","turret","decoy","pause","pressure_relief"]:
			if reward.has(key): score += 20 if policy == "counter" else 4
		score -= float(item.get_meta("strategic_seconds", 0))
		if score > best:
			best = score
			pick = slot
	return pick
