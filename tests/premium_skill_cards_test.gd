extends SceneTree

const Graph = preload("res://scripts/expedition/skill_graph.gd")
const Effects = preload("res://scripts/cards/card_effects.gd")
const Forecast = preload("res://scripts/combat/combat_forecast.gd")

# Approved costs keyed by card number. The graph supplies all and only discipline rewards.
const COSTS := {34:22,48:19,51:18,52:21,55:20,56:23,58:19,60:18,61:14,63:19,64:23,65:18,67:19,68:16,85:36,86:32,87:34,88:32,90:16,91:18,92:19,93:21,94:18,95:20,96:16,97:17,98:21,99:20,100:17,101:17,102:20,103:18,104:18,105:20,106:18,107:34,108:32,109:32,110:30,111:34,112:32,113:30,114:32,115:32}
var failures := 0
var checks := 0
func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
func ship() -> Dictionary:
	return {"hull":39,"hull_capacity":100,"shields":20,"materials":80,"energy":80,"crew":80,"synthesizer":4,"reactor":4,"quarters":4}
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	var seen := {}
	for node in Graph.nodes().values():
		if node.effect != "card": continue
		var card: Resource = Graph.cards()[node.card]
		var number := int(String(node.card).get_file().get_slice("_",0))
		check(COSTS.has(number) and card.cost == COSTS.get(number), "Approved premium cost: " + card.card_name)
		check(not seen.has(number), "Unique reward: " + card.card_name)
		seen[number] = true
		check(card.max_upgrades == 2 and card.upgrade_effects.size() == 2, "Two authored upgrades: " + card.card_name)
		var previous: Dictionary = {}
		for level in range(3):
			var variant: Resource = card.with_upgrade(level)
			check(variant.cost == card.cost and variant.identity_key() == card.identity_key(), "Cost and identity preserved")
			check(variant.effects != previous, "Upgrade changes effects: " + variant.card_name)
			previous = variant.effects
			var actor := ship()
			var target := ship()
			var forecast := Forecast.predict(variant,actor,target)
			var report := {}
			check(Effects.play(variant,actor,target,null,false,report), "Affordable premium card resolves: " + variant.card_name)
			check(forecast.outcomes.any(func(row): return row.actor == actor and row.target == target), "Forecast matches premium card: " + variant.card_name)
			if variant.effects.has("hand_tactic"):
				check(report.get("hand_tactic") == variant.effects.hand_tactic, "Hand command is emitted: " + variant.card_name)
			var poor := ship()
			poor[variant.family] = variant.cost - 1
			var before := poor.duplicate(true)
			check(not Effects.play(variant,poor,ship()) and poor == before, "Unaffordable card rejected atomically")
	check(seen.size() == 44 and COSTS.size() == 44, "All 44 discipline rewards covered")
	for level in range(3):
		var actor := ship()
		var target := ship()
		target.shields = 0
		var science: Resource = preload("res://cards/65_scientific_breakthrough.tres").with_upgrade(level)
		check(science.play_again and science.effects.hand_tactic == {"kind":"seek","filter":"offense"}, "Scientific Breakthrough attack draw plus extra action")
		check(Effects.play(science,actor,target) and target.hull == 39-12-3*level and actor.crew == 62, "Scientific Breakthrough damage and payment")
		actor = ship()
		target = ship()
		var logistics: Resource = preload("res://cards/104_logistics_officers.tres").with_upgrade(level)
		check(logistics.effects.hand_tactic == {"kind":"seek","filter":"defense"} and not logistics.play_again, "Logistics defense draw")
		check(Effects.play(logistics,actor,target) and actor.hull == 47+3*level and actor.materials == 88+2*level, "Logistics recovery")
		actor = ship()
		target = ship()
		var siege: Resource = preload("res://cards/85_siege_lance.tres").with_upgrade(level)
		check(Effects.play(siege,actor,target) and target.shields == 0 and target.hull == 25-4*level, "Siege Lance escalating damage")
		actor = ship()
		target = ship()
		var factory: Resource = preload("res://cards/107_industrial_supremacy.tres").with_upgrade(level)
		check(Effects.play(factory,actor,target) and actor.materials == 46 and actor.energy == 98+3*level and actor.crew == 98+3*level and actor.reactor == 5 and actor.quarters == 5, "Industrial Supremacy economic payoff")
		actor = ship()
		target = ship()
		var fort: Resource = preload("res://cards/87_fortress_protocol.tres").with_upgrade(level)
		check(Effects.play(fort,actor,target) and actor.shields == 58+4*level and actor.hull == 49+2*level, "Fortress Protocol recovery")
		actor = ship()
		actor.shields = 3
		var power: Resource = preload("res://cards/60_auxiliary_power_link.tres").with_upgrade(level)
		var before := actor.duplicate(true)
		check(not Effects.play(power,actor,ship()) and actor == before, "Auxiliary Power Link requires Shields")
	print("Premium skill cards: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
