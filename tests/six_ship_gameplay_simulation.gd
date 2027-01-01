extends "res://tests/card_progression_simulation.gd"
# Reproducible single-encounter diagnostic using production draw, effects, modifier,
# AI, failure and EMP components. No presentation, rewards or expedition bonuses.
const Persistent = preload("res://scripts/combat/persistent_effects.gd")
const Modifier = preload("res://scripts/combat_modifier.gd")
const Drive = preload("res://scripts/ftl_drive.gd")
const Board = preload("res://scripts/board.gd")
const SEEDS = 20
const ROUND_LIMIT = 100
const ACTION_LIMIT = 100

func source_revision() -> String:
	var output: Array = []
	if OS.execute("git", ["-C", ProjectSettings.globalize_path("res://"), "rev-parse", "HEAD"], output) == 0:
		return str(output[0]).strip_edges()
	return "unknown"
var records: Array = []

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var selected := int(args[0]) if not args.is_empty() else -1
	for player_index in range(Ships.PLAYERS.size()):
		if selected >= 0 and player_index != selected:
			continue
		var player: Resource = Ships.PLAYERS[player_index]
		for enemy in Config.enemy_ships:
			for kind in range(Modifier.NAMES.size()):
				for seed_value in range(1, SEEDS + 1):
					records.append(play_match(player, enemy, kind, seed_value))
		print("Completed %s: %d battles" % [player.ship_name, records.size()])
	var suffix := str(selected) if selected >= 0 else "all"
	var output := FileAccess.open("res://.godot/six-ship-simulation-" + suffix + ".json", FileAccess.WRITE)
	output.store_string(JSON.stringify({"source_revision": source_revision(), "seeds": SEEDS, "round_limit": ROUND_LIMIT, "matches": records}))
	output.close()
	quit()

func outcome(states: Array, clock: RefCounted) -> String:
	return Execution.outcome({"player": states[0], "enemy": states[1]}, clock)

func make_ai() -> Node:
	return AI.new()

func make_modifier() -> Node:
	return Modifier.new()

func play_match(player: Resource, enemy: Resource, kind: int, seed_value: int, audit: Dictionary = {}) -> Dictionary:
	var modern := not audit.is_empty()
	var hands: Array = [Hand.new(), Hand.new()]
	var brains: Array = [make_ai(), make_ai()]
	var states: Array = [state(player), state(enemy)]
	var overdrive = preload("res://scripts/combat/resource_overdrive.gd").new()
	overdrive.linked_resource = audit.get("overdrive_link", "")
	var overdrive_metrics := {"opportunities": 0, "delayed": 0, "attacks": 0, "defenses": 0,
		"released": 0, "spent": 0, "damage": 0, "shields": 0}
	if audit.has("battle_setup"):
		states[0] = audit.battle_setup.player_state.snapshot()
		if audit.battle_setup.enemy_state != null:
			states[1] = audit.battle_setup.enemy_state.snapshot()
	var names: Array[String] = ["player", "enemy"]
	var clock = Failure.new()
	var modifier = make_modifier()
	modifier.configure(kind)
	modifier.rng.seed = seed_value * 127 + kind
	modifier.next_round = 1 + modifier.rng.randi_range(modifier.MIN_INTERVAL, modifier.MAX_INTERVAL)
	var drive = Drive.new()
	drive.charge_target = player.ftl_turns
	drive.failure_multiplier = 1.0 - player.ftl_resistance
	drive.rng.seed = seed_value * 131 + kind
	var use_emp: bool = player.ship_name != "Titania"
	var support: Dictionary = audit.get("support", {})
	var support_hits := 0
	var permanent_capacity: int = audit.get("permanent_capacity", player.hull_capacity)
	for side in range(2):
		hands[side].rng.seed = seed_value * 101 + side
		hands[side].card_pool.assign([player, enemy][side].starting_cards)
		hands[side].drop_multiplier = modifier.TEMPORAL_DROP_MULTIPLIER if kind == 5 else 1.0
		brains[side].rng.seed = seed_value * 109 + side
		brains[side].hull_capacity = states[side].hull_capacity
	hands[0].configure_player_allocation(2.0)
	# Historical trace fixtures explicitly opt out of the new soft draw preference.
	if player.has_meta("legacy_draws"): hands[0].anti_repeat_enabled = false
	hands[1].family_weights = enemy.card_family_weights
	if audit.get("expedition_pool", false) and enemy.starting_cards.is_empty():
		hands[1].card_pool.assign(Cards.BASE_CARDS)
	hands[1].effect_weights = enemy.card_effect_weights
	brains[1].tactical_weights = enemy.tactical_weights
	brains[1].tactical_variation = enemy.tactical_variation
	brains[1].planning_proficiency = enemy.enemy_planning
	if modern:
		modifier.configure(kind, seed_value)
		drive.rng.seed = seed_value ^ 109
		hands[0].rng.seed = seed_value ^ 101
		hands[1].rng.seed = seed_value ^ 103
		brains[0].rng.seed = seed_value ^ 113
		brains[1].rng.seed = seed_value ^ 107
		hands[0].configure_player_allocation(preload("res://resources/power_allocation.tres").matching_draw_weight)
		hands[0].signature_card = player.signature_card
		if audit.has("battle_setup"):
			hands[0].card_pool.assign(audit.battle_setup.player_cards)
			hands[0].identity_weights = audit.battle_setup.identity_weights.duplicate()
			var rates: Vector2 = audit.battle_setup.enemy_draw_rates
			if rates.x >= 0.0 or audit.get("use_setup_enemy_deck", false):
				hands[1].card_pool.assign(audit.battle_setup.enemy_cards)
			if rates.x >= 0.0:
				hands[1].tier_two_chance = rates.x if hands[1].card_pool.any(func(card): return card.tier == 2) else 0.0
				hands[1].tier_three_chance = rates.y if hands[1].card_pool.any(func(card): return card.tier == 3) else 0.0
		if audit.has("rarity_policy"):
			hands[0].tier_three_chance = audit.rarity_policy.chance
			hands[0].tier_three_locked_turns = audit.rarity_policy.locked
			hands[1].tier_three_chance = audit.rarity_policy.enemy_chance
			hands[1].card_pool.assign(audit.battle_setup.enemy_cards)
		if audit.has("progression"):
			for card in audit.progression.acquired:
				hands[0].card_pool.append(card)
				hands[0].identity_weights[card.identity_key()] = Config.acquired_card_draw_weight
			hands[0].apply_upgrades(audit.progression.upgrades)
		brains[0].tactical_weights = audit.weights
		drive.charge_target += int(audit.get("emp_bonus", 0))
		if audit.get("route_study", false) and audit.has("battle_setup"):
			drive.charge = mini(drive.charge_target, int(audit.battle_setup.emp_charge))
			drive.disabled_turns = int(audit.battle_setup.emp_offline)
			if audit.has("support") and audit.battle_setup.chasedown_charge_cap:
				drive.charge = mini(drive.charge, maxi(0, drive.charge_target - 2))
		use_emp = audit.emp
	if Persistent.uses_history(hands[0].card_pool) or Persistent.uses_history(hands[1].card_pool):
		for combatant in states: combatant.combat_history = Persistent.history()
	for side in range(2):
		var combatant: Dictionary = states[side]
		hands[side].occupied_trap_slot = func(): return Execution.Traps.occupied(combatant)
	hands[0].deal_player_opening()
	hands[1].deal(6)
	var stats: Dictionary = audit.get("cards", {})
	var detailed := audit.has("enemy_cards")
	var enemy_stats = audit.get("enemy_cards")
	if modern:
		for card in hands[0].cards: _count_card(stats, card, "drawn")
	if detailed:
		for card in hands[1].cards: _count_card(enemy_stats, card, "drawn")
	var trap_counts := [{}, {}]
	var protected_builds := 0
	var tactics := {"played": {}, "discarded": {}, "counts": {}, "spent": 0,
		"longest_chain": 0, "paid_tax": 0, "jammed_discard": 0, "additional_draw_playable": 0}
	var flows := [{}, {}]
	if detailed:
		for flow in flows:
			flow.merge({"income": [0, 0, 0], "reserves": [0, 0, 0], "spent": [0, 0, 0],
				"hull_dealt": 0, "hull_restored": 0, "shields_gained": 0, "shields_lost": 0,
				"damage": 0, "offensive_plays": 0, "recovery_plays": 0})
	var resource_sum := Vector3.ZERO
	var samples := 0
	var dead_hands := [0, 0]
	var turns := [0, 0]
	var gross_damage := 0
	var result := ""
	var rounds := 0
	var actions := 0
	var disruptions := 0
	var activations := [0, 0]
	var recovery_run := 0
	var recovery_sequences := 0
	var recovery_sequence_turns := 0
	var longest_recovery_run := 0
	var track_effects: bool = audit.get("track_effects", false)
	var activity := {"plays": 0, "discards": 0, "spent": 0, "created": 0, "replaced": 0,
		"declined": 0, "expired_unused": 0, "active_unused_at_end": 0, "longest_chain": 0,
		"scheduled_damage": 0}
	var cursor: Dictionary = {"side": "player", "round": 1}
	while cursor.round <= ROUND_LIMIT:
		var round_number: int = cursor.round
		var side: int = 0 if cursor.side == "player" else 1
		rounds = round_number
		for hand in hands:
			hand.current_round = round_number
		if side == 0:
			var before_hull: int = states[0].hull
			var notice: String = modifier.begin_round(round_number)
			if kind == 1 and not notice.is_empty():
				modifier.asteroid_strike(states[0], states[1])
				if drive.take_hull_damage(Board.permanent_damage(before_hull, states[0].hull, permanent_capacity)):
					disruptions += 1
			result = outcome(states, clock)
			if not result.is_empty(): break
			if not support.is_empty() and round_number > 1 and (round_number - 1) % int(support.interval) == 0:
				Modifier.shielded_hit(states[1], support.damage)
				support_hits += 1
				result = outcome(states, clock)
				if not result.is_empty(): break
			drive.begin_player_turn()
		var scheduled := Execution.begin_turn(states[side], states[1-side], modifier.shields_disabled())
		if int(scheduled.get("direct_damage", 0)) > 0:
			if side == 0:
				activity.scheduled_damage += int(scheduled.direct_damage)
			else:
				var prior: int = scheduled.target_before
				var loss: int = Board.permanent_damage(prior, prior - int(scheduled.target), permanent_capacity)
				gross_damage += loss
				if drive.take_hull_damage(loss): disruptions += 1
			result = outcome(states, clock)
			if not result.is_empty(): break
		if side == 0 and overdrive.charging >= 0:
			var released: Dictionary = overdrive.release(states[0], states[1], modifier.shields_disabled())
			if not released.is_empty():
				overdrive_metrics.released += 1
				overdrive_metrics.damage += int(released.get("direct_damage", 0))
				overdrive_metrics.shields += int(released.shields_gained)
				if released.actor > 0:
					var loss: int = Board.permanent_damage(released.get("actor_before", states[0].hull + released.actor), states[0].hull, states[0].hull_capacity)
					gross_damage += loss
					if drive.take_hull_damage(loss): disruptions += 1
				var trap_slot: int = released.get("trap", {}).get("slot", -1)
				if trap_slot >= 0 and states[1].hull > 0:
					_refill(hands, 1, trap_slot, round_number, enemy_stats if detailed else null)
				result = outcome(states, clock)
				if not result.is_empty(): break
		if detailed:
			for i in Rules.RESOURCES.size():
				flows[side].income[i] += scheduled.income[Rules.RESOURCES[i]]
				flows[side].reserves[i] += states[side][Rules.RESOURCES[i]]
			if side == 1:
				for held in hands[1].cards:
					_count_card(enemy_stats, held, "held_turns")
					if Execution.can_play(held, false, states[1]): _count_card(enemy_stats, held, "affordable")
		var used_slot := -1
		var chain := 0
		if modern:
			turns[side] += 1
			var actor: Dictionary = states[side]
			if not hands[side].cards.any(func(card): return card != null and Execution.can_play(card, false, actor)):
				dead_hands[side] += 1
			if side == 0:
				resource_sum += Vector3(actor.materials, actor.energy, actor.crew)
				samples += 1
				for card in hands[0].cards:
					_count_card(stats, card, "held_turns")
					if card != null and Execution.can_play(card, false, actor): _count_card(stats, card, "affordable")
		# EMP is legal before taking an action and can save an expiring ship.
		if side == 0 and audit.has("emp_policy"):
			use_emp = audit.emp_policy.call(states[0], Execution.Traps.public_ship(states[1]))
		if side == 0 and use_emp and drive.can_warp():
			result = "emp_escape"
			break
		var completed_turn := false
		var enemy_damage_before: int = flows[1].get("damage", 0)
		var enemy_recovery_before: int = flows[1].get("recovery_plays", 0)
		for action_index in range(ACTION_LIMIT):
			if side == 0 and action_index == 0 and not overdrive.linked_resource.is_empty() \
				and overdrive.cooldown == 0 and states[0][overdrive.linked_resource] >= overdrive.DATA.cost:
				overdrive_metrics.opportunities += 1
				var policy := _overdrive_strategy(states[0], states[1], modifier.shields_disabled())
				if overdrive.activate(policy, states[0], modifier.shields_disabled()):
					overdrive_metrics.spent += overdrive.DATA.cost
					overdrive_metrics["attacks" if policy == 1 else "defenses"] += 1
					completed_turn = true
					actions += 1
					break
				overdrive_metrics.delayed += 1
			for index in range(2):
				states[index].systems_failure_remaining = clock.remaining[names[index]]
			if side == 0:
				var allocation: String = audit.get("allocation", "balanced")
				if audit.has("allocate"):
					allocation = audit.allocate.call(states[0], Execution.Traps.public_ship(states[1]), modifier.forecast_context())
				hands[0].select_allocation("systems" if Rules.systems_failure_triggered(states[0]) else allocation)
			var context: Dictionary = modifier.forecast_context() if modern else {}
			var advantage: String = audit.get("attack_advantage", "") if side == 0 else ""
			if not advantage.is_empty(): context.attack_advantage = advantage
			if audit.has("tactical_study"):
				context = Execution.Tactics.ai_options(hands[side], hands[1-side], states[side], states[1-side], context)
			var move: Dictionary
			if side == 0 and audit.has("pilot"):
				move = audit.pilot.call(hands[0].cards, states[0], Execution.Traps.public_ship(states[1]), context)
			else:
				move = brains[side].choose(hands[side].cards, states[side], states[1-side], context)
			if move.is_empty():
				completed_turn = true
				break
			var card: Resource = hands[side].cards[move.slot]
			assert(Execution.can_play(card, move.discard, states[side], modifier.forecast_context()))
			var before_hull: int = states[0].hull
			var old_shields: int = states[side].shields
			var old_hull: int = states[side].hull
			var old_resource: int = states[side][card.family]
			var target_shields: int = states[1-side].shields
			var target_hull: int = states[1-side].hull
			var armed_round: int = states[side].get("armed_trap", {}).get("round", round_number)
			var hand_action := {"hand": hands[side], "opposing": hands[1-side], "selected": move.get("selected", -1)}
			var jammed: bool = hands[side].locked_slot == move.slot
			var resolution = Execution.resolve(card, move.discard, states[side], states[1-side], modifier, null, advantage, false, move.slot, round_number, hand_action)
			if audit.has("tactical_study"):
				if side == 0:
					tactics.longest_chain = maxi(tactics.longest_chain, action_index + 1)
					if card in Cards.TACTICAL_CARDS:
						_count_card(tactics.discarded if move.discard else tactics.played, card, "count")
						tactics.spent += resolution.paid
				tactics.paid_tax += resolution.tax_paid
				tactics.jammed_discard += int(jammed and move.discard)
				var command: String = resolution.tactic.get("kind", "")
				if not command.is_empty():
					tactics.counts[command] = int(tactics.counts.get(command, 0)) + 1
				if resolution.tactic.get("targeted", false):
					tactics.counts.targeted = int(tactics.counts.get("targeted", 0)) + 1
				if command == "replace":
					tactics.additional_draw_playable += int(Execution.can_play(resolution.tactic.after, false, states[side], context))
			assert(resolution != null)
			if audit.has("trap_study"):
				if resolution.armed:
					_count_card(trap_counts[side], card, "armed")
					_count_card(trap_counts[side], card, "paid", resolution.paid)
				if resolution.disarmed:
					_count_card(trap_counts[side], card, "disarmed")
					_count_card(trap_counts[side], card, "rounds_to_remove", round_number - armed_round)
				if resolution.hull_damage.has("trap"):
					var fired: Dictionary = resolution.hull_damage.trap
					var reacted: Resource = hands[1-side].cards[int(fired.slot)]
					_count_card(trap_counts[1-side], reacted, "activated")
					_count_card(trap_counts[1-side], reacted, "realized", int(resolution.hull_damage.trap_value))
					_count_card(trap_counts[1-side], reacted, "rounds_to_trigger", round_number - int(fired.round))
					_count_card(trap_counts[1-side], reacted, "lethal_prevented", int(resolution.hull_damage.get("lethal_prevented", false)))
					var hit: Dictionary = resolution.hull_damage
					for metric in ["trap_damage", "trap_hull", "trap_shields", "trap_lethal"]:
						_count_card(trap_counts[1-side], reacted, metric, int(hit.get(metric, 0)))
					_count_card(trap_counts[1-side], reacted, "production_lost", int(hit.has("trap_production")))
					_count_card(trap_counts[1-side], reacted, "prevented", int(hit.trap_value) if fired.kind in ["counter", "plating"] else 0)
			if track_effects and side == 0:
				activity.spent += resolution.paid
				if move.discard:
					activity.discards += 1
				else:
					activity.plays += 1
					chain += 1
					activity.longest_chain = maxi(activity.longest_chain, chain)
					for event in resolution.hull_damage.get("persistent_events", []): activity[event] += 1
			if detailed:
				if side == 1: _count_card(enemy_stats, card, "discarded" if move.discard else "played")
				if not move.discard:
					var active_flow: Dictionary = flows[side]
					var target_flow: Dictionary = flows[1-side]
					var damage: Dictionary = resolution.hull_damage
					active_flow.spent[Rules.RESOURCES.find(card.family)] += resolution.paid
					active_flow.hull_dealt += damage.target
					active_flow.damage += resolution.direct_damage
					active_flow.offensive_plays += int(resolution.direct_damage > 0)
					var restored: int = maxi(0, states[side].hull - old_hull + int(damage.actor))
					var shield_gain: int = maxi(0, states[side].shields - old_shields)
					active_flow.hull_restored += restored
					active_flow.shields_gained += shield_gain
					if side == 1 and old_shields >= 20 and shield_gain > 0 and not resolution.direct_damage:
						protected_builds += 1
					active_flow.shields_lost += maxi(0, old_shields - states[side].shields)
					active_flow.recovery_plays += int(restored > 0 or shield_gain > 0)
					target_flow.hull_restored += maxi(0, states[1-side].hull - target_hull + int(damage.target))
					target_flow.shields_gained += maxi(0, states[1-side].shields - target_shields)
					target_flow.shields_lost += maxi(0, target_shields - states[1-side].shields)
			if not move.discard:
				# Intermediate damage precedes any same-card healing.
				var key := "actor" if side == 0 else "target"
				var report: Dictionary = resolution.hull_damage
				var amount: int = report.get(key, 0)
				var prior: int = report.get(key + "_before", before_hull)
				gross_damage += Board.permanent_damage(prior, prior - amount, permanent_capacity)
				if drive.take_hull_damage(Board.permanent_damage(prior, prior - amount, permanent_capacity)):
					disruptions += 1
			if modern:
				if side == 0:
					_count_card(stats, card, "discarded" if move.discard else "played")
					if audit.has("emp_policy") and not move.discard:
						if card.upgrade_level > 0: _count_card(stats, card, "upgraded")
						_count_card(stats, card, "sacrifice", card.effects.get("hull_sacrifice", 0))
					if not move.discard:
						_count_card(stats, card, "target_hull", resolution.hull_damage.get("target", 0))
						_count_card(stats, card, "shield_gain", maxi(0, states[0].shields - old_shields))
						_count_card(stats, card, "hull_gain", maxi(0, states[0].hull - old_hull))
						_count_card(stats, card, "family_net", states[0][card.family] - old_resource)
				if not resolution.armed:
					hands[side].cards[move.slot] = null
					used_slot = move.slot
			elif not resolution.armed: hands[side].replace_card(move.slot)
			actions += 1
			var previous: Dictionary = clock.remaining.duplicate()
			clock.sync({"player": states[0], "enemy": states[1]}, names[side], failure_turns)
			for index in range(2):
				if previous[names[index]] < 0 and clock.remaining[names[index]] >= 0:
					activations[index] += 1
			result = outcome(states, clock)
			if not result.is_empty():
				break
			if resolution.hull_damage.has("trap"):
				_refill(hands, 1-side, int(resolution.hull_damage.trap.slot), round_number, stats if side == 1 and modern else enemy_stats)
			if modern and resolution.extra_action:
				var sought: bool = not hands[side].next_draw_filter.is_empty()
				_refill(hands, side, used_slot, round_number, stats if side == 0 else enemy_stats)
				if sought and hands[side].last_seek_matched:
					tactics.counts.matched = int(tactics.counts.get("matched", 0)) + 1
					Execution.Skills.after_tactic(states[side], "seek_success")
				used_slot = -1
			if side == 0 and use_emp and drive.can_warp():
				result = "emp_escape"
				break
			if not resolution.extra_action:
				completed_turn = true
				break
		if detailed and side == 1:
			if flows[1].recovery_plays > enemy_recovery_before and flows[1].damage - enemy_damage_before < 3:
				recovery_run += 1
				if recovery_run == 2:
					recovery_sequences += 1
					recovery_sequence_turns += 2
				elif recovery_run > 2:
					recovery_sequence_turns += 1
				longest_recovery_run = maxi(longest_recovery_run, recovery_run)
			else:
				recovery_run = 0
		if not result.is_empty():
			break
		if not completed_turn:
			result = "action_limit"
			break
		var expired: Array[Dictionary] = []
		Execution.end_turn({"player": states[0], "enemy": states[1]}, clock, names[side], failure_turns, expired if track_effects else null)
		if side == 0: overdrive.end_player_turn()
		for effect in expired:
			if effect.source in audit.get("starter_effect_ids", []) and not effect.used: activity.expired_unused += 1
		result = outcome(states, clock)
		if not result.is_empty():
			break
		cursor = Execution.next_turn(names[side], round_number)
		hands[side].end_tactical_turn()
		if modern and used_slot >= 0:
			var sought: bool = not hands[side].next_draw_filter.is_empty()
			_refill(hands, side, used_slot, cursor.round, stats if side == 0 else enemy_stats)
			if sought and hands[side].last_seek_matched:
				tactics.counts.matched = int(tactics.counts.get("matched", 0)) + 1
				Execution.Skills.after_tactic(states[side], "seek_success")
	if result.is_empty():
		result = "round_limit"
	assert(modern or not (player.ship_name == "Titania" and result == "emp_escape"))
	var record := {"player": player.ship_name, "enemy": enemy.ship_name, "rank": enemy.enemy_rank, "modifier": Modifier.NAMES[kind], "seed": seed_value, "outcome": result, "rounds": rounds, "actions": actions, "emp_disruptions": disruptions, "failure_activations": activations}
	if audit.has("pilot"):
		if audit.has("emp_policy"):
			record.support_hits = support_hits
			record.charge = drive.charge
			record.reserves = Rules.RESOURCES.map(func(key): return states[0][key])
		record.protected_builds = protected_builds
		record.enemy_production = Rules.PRODUCTION.map(func(key): return states[1][key])
		record.final_hull = [states[0].hull, states[1].hull]
		record.final_shields = [states[0].shields, states[1].shields]
		record.production = Rules.PRODUCTION.map(func(key): return states[0][key])
	if audit.has("tactical_study"): record.tactics = tactics
	if modern:
		record.merge({"hull_lost": maxi(0, player.hull_capacity - states[0].hull), "gross_hull_damage": gross_damage,
			"resource_sum": [int(resource_sum.x), int(resource_sum.y), int(resource_sum.z)],
			"resource_samples": samples, "dead_hands": dead_hands, "turns": turns})
	if audit.get("route_study", false): record.remaining_hull = states[0].hull
	if audit.has("trap_study"):
		for side in 2:
			if states[side].has("armed_trap"):
				var held: Dictionary = states[side].armed_trap
				_count_card(trap_counts[side], hands[side].cards[int(held.slot)], "inactive")
				_count_card(trap_counts[side], hands[side].cards[int(held.slot)], "rounds_to_end", rounds - int(held.round))
		record.traps = trap_counts
	if track_effects:
		for combatant in states:
			for effect in combatant.get(Persistent.ACTIVE, {}).values():
				if effect.source in audit.get("starter_effect_ids", []) and not effect.used: activity.active_unused_at_end += 1
		record.phase_two = activity
		record.production = Rules.PRODUCTION.map(func(key): return states[0][key])
	if audit.has("rarity_policy"):
		record.remaining_hull = states[0].hull
		record.remaining_shields = states[0].shields
		record.production = Rules.PRODUCTION.map(func(key): return states[0][key])
	if audit.has("skill_study"):
		record.skill_activations = states[0].get(Execution.Skills.USED, {}).keys()
		record.starting_stats = audit.battle_setup.player_state.snapshot()
	if detailed:
		record.flows = flows
		record.enemy_resource = enemy.get_meta("audit_resource", enemy.resource_path)
		record.recovery_sequences = recovery_sequences
		record.recovery_sequence_turns = recovery_sequence_turns
		record.longest_recovery_run = longest_recovery_run
	if audit.has("enemy_development"):
		record.overdrive = overdrive_metrics
		record.final_reserves = states.map(func(ship): return Rules.RESOURCES.map(func(key): return ship[key]))
		record.final_hull = states.map(func(ship): return ship.hull)
		record.final_shields = states.map(func(ship): return ship.shields)
		record.enemy_passives_used = states[1].get(Execution.Skills.USED, {}).keys()
		record.enemy_cards = enemy_stats
		record.starting_production = audit.battle_setup.enemy_state.snapshot()
		record.enemy_upgrades = audit.battle_setup.enemy_cards.map(func(card): return card.upgrade_level)
	for node in hands + brains + [modifier, drive]:
		node.free()
	return record


func _overdrive_strategy(actor: Dictionary, target: Dictionary, shields_offline: bool) -> int:
	# Explicit surplus policy. Hold when either mode has little immediate value,
	# or when spending a turn charging under pressure is too dangerous.
	if not shields_offline and actor.hull > 8 and actor.hull < actor.hull_capacity * 0.60 and actor.shields < 12:
		return 0
	var protection: int = 0 if shields_offline else target.shields
	if actor.hull + actor.shields > 15 and (target.hull + protection >= 25 or target.hull <= 15):
		return 1
	return -1

func _refill(hands: Array, side: int, slot: int, round_number: int, stats: Variant) -> void:
	hands[side].current_round = round_number
	hands[side].replace_card(slot)
	if stats != null:
		var card: Resource = hands[side].cards[slot]
		_count_card(stats, card, "drawn")
		if card != null:
			var item: Dictionary = stats[card.identity_key()]
			if not item.has("first_draw_round"):
				item.first_draw_round = round_number

func _count_card(stats: Dictionary, card: Resource, metric: String, amount: int = 1) -> void:
	if card == null: return
	var key: String = card.identity_key()
	if not stats.has(key): stats[key] = {"name": card.card_name, "family": card.family, "tier": card.tier}
	var item: Dictionary = stats[key]
	item[metric] = int(item.get(metric, 0)) + amount
