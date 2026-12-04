extends Node
## Adapts the battle's public state and existing actions to the shared focus presenter.
const Focus = preload("res://scripts/ui/focus_presentation.gd")
const Card = preload("res://scenes/card.tscn")
const Forecast = preload("res://scripts/combat/combat_forecast.gd")
const Persistent = preload("res://scripts/combat/persistent_effects.gd")
const Traps = preload("res://scripts/combat/traps.gd")
const Tactics = preload("res://scripts/combat/hand_tactics.gd")
const Holo = preload("res://scripts/ui/holographic/skin.gd")
const Stats = preload("res://scripts/combat/ship_combat_state.gd")
const Developer = preload("res://scripts/build_profile.gd")

var board: Control
var focus: Focus
var hand_ids: Array[StringName] = []
var selected_slot := -1
var selected_card: Resource
var last_forecast: Dictionary = {}
var guidance: Callable


func setup(owner: Control) -> void:
	board = owner
	focus = Focus.new()
	add_child(focus)
	focus.dismissed.connect(_clear_selection)
	focus.covered = func():
		var inspection := get_tree().root.get_node_or_null("CardInspection")
		return is_instance_valid(inspection) and inspection.is_open()
	for i in board.card_slots.size():
		var id := StringName("combat.hand.slot_%d" % i)
		hand_ids.append(id)
		focus.register_target(id, board.get_node(board.card_slots[i]))
	for side in ["player", "enemy"]:
		for i in Stats.RESOURCES.size():
			var tile: Node = board.get_node("%sResource%d" % [side.capitalize(), i + 1])
			for stat in [Stats.RESOURCES[i], Stats.PRODUCTION[i]]:
				focus.register_target("combat.%s.%s" % [side, stat], tile.get_node(stat))
		focus.register_target("combat.%s.hull" % side, board.get_node(side.capitalize() + "HullLabel"))
		focus.register_target("combat.%s.shields" % side, board.get_node(side.capitalize() + "ShieldsLabel"))
	if is_instance_valid(board.overdrive_button):
		focus.register_target(&"combat.overdrive", board.overdrive_button)


func choose(slot: int) -> void:
	if not board.card_input_ready() or slot < 0 or slot >= hand_ids.size(): return
	if focus.active and focus.policy == Focus.Policy.RESTRICTED and hand_ids[slot] not in focus.allowed: return
	var card: Resource = board.hand.cards[slot]
	var source := focus.resolve(hand_ids[slot])
	if card == null or source == null: return
	if focus.active and selected_slot == slot and selected_card == card: return
	board.hud.close_panels(true)
	board.hud.tactical.dismiss(true)
	if is_instance_valid(board.allocation_popup): board.allocation_popup.dismiss()
	_clear_selection()
	var guide: Dictionary = guidance.call(slot) if guidance.is_valid() else {}
	var directed := guide.has("discard")
	var player: Dictionary = board.ship_snapshot("player")
	var enemy: Dictionary = Traps.public_ship(board.ship_snapshot("enemy"))
	var armed: bool = Traps.occupied(player) == slot
	var trap: bool = card.effects.has("trap")
	var target: bool = card.effects.get("hand_tactic", {}).get("kind", "") == "replace"
	var can_play: bool = board._shown_card(card, slot).affordable
	var price := Persistent.cost(card, player)
	var reserve: int = player[card.family]
	var family: String = card.family.capitalize()
	var reason := ""
	var rows: Array[Dictionary] = []
	if not guide.is_empty() and not directed: rows.append({"text":guide.instruction, "color":Holo.DEFAULT.edge})
	if not armed:
		rows.append({"text":"Cost · %d %s" % [price, family], "color":Holo.family(card.family)})
		if reserve >= price:
			rows.append({"text":"%s after payment · %d → %d" % [family, reserve, reserve - price]})
		if not can_play:
			if board.hand.locked_slot == slot: reason = "This slot is jammed. You can still discard it."
			elif reserve < price: reason = "Need %d more %s." % [price - reserve, family]
			elif board.modifier.shields_disabled() and card.effects.has("shield_sacrifice"):
				reason = "Shields are offline in the current environment."
			elif target: reason = "No eligible replacement card in this hand."
			else: reason = "This card is unavailable."
			rows.append({"text":reason, "color":Holo.DEFAULT.warning})
	var context: Dictionary = board.modifier.forecast_context()
	context.attack_advantage = board.battle_environment.get("mothership_advantage", "")
	if armed:
		rows.append({"text":"Armed until triggered or disarmed. Disarming spends the action and refunds no resources."})
	elif trap:
		rows.append({"text":Traps.describe(card.effects.trap)})
		rows.append({"text":"Arming occupies this hand slot. Only one trap can be armed at a time."})
	elif can_play:
		last_forecast = Forecast.predict(card, player, enemy, context)
		_forecast_rows(rows, last_forecast, player, enemy, card.family, reserve - price)
		if card.effects.has("persistent"): rows.append({"text":Persistent.describe(card.effects.persistent)})
		if card.effects.has("hand_tactic"): rows.append({"text":Tactics.describe(card.effects.hand_tactic)})
	var refund := floori(card.cost / 3.0)
	if not armed:
		rows.append({"text":"Discard refund · +%d %s" % [refund, family] if refund > 0 else "Discard refund · none", "color":Holo.DEFAULT.muted})
	var actions: Array[Dictionary] = []
	if not armed and not guide.get("discard", false):
		actions.append({"text":"Arm Trap" if trap else ("Select Target" if target else "Play Card"),
			"run":_commit.bind(slot, card, false), "disabled":not can_play, "reason":reason,
			"role":Holo.ActionRole.PRIMARY})
	if not directed or guide.discard:
		actions.append({"text":"Disarm" if armed else "Discard", "run":_commit.bind(slot, card, true),
			"role":Holo.ActionRole.CONSEQUENTIAL})
	if not directed:
		actions.append({"text":"Inspect", "run":_inspect.bind(slot, card)})
	actions.append({"text":"Back", "run":func(): focus.dismiss()})
	if directed:
		actions.append({"text":"Settings", "run":guide.settings})
		actions.append({"text":"Skip Tutorial", "run":guide.skip})
	var visual = Card.instantiate()
	visual.inspection_enabled = false
	visual.presentation_settings = source.presentation_settings
	visual.card_data = source.card_data
	visual.focus_mode = Control.FOCUS_NONE
	visual.mouse_filter = Control.MOUSE_FILTER_IGNORE
	visual.get_node("DiscardButton").hide()
	visual.get_node("DiscardButton").mouse_filter = Control.MOUSE_FILTER_IGNORE
	var name_with_level: String = card.card_name
	if card.upgrade_level > 0: name_with_level += " · " + ["I", "II"][card.upgrade_level - 1]
	if focus.present({"targets":[hand_ids[slot]], "allowed":[hand_ids[slot]] if directed else hand_ids,
			"policy":Focus.Policy.RESTRICTED if directed else Focus.Policy.TACTICAL,
			"title":name_with_level, "rows":rows, "actions":actions}, visual, visual.size):
		selected_slot = slot
		selected_card = card
		source.set_preview_selected(true)


func demo(step := 0) -> void:
	if not Developer.developer_tools() or not board.card_input_ready(): return
	var player: Dictionary = board.ship_snapshot("player")
	var examples := [
		[&"combat.player.energy", "Energy reserve", "You currently have %d Energy. Energy is spent when playing Energy cards." % player.energy],
		[&"combat.player.reactor", "Reactor", "Your Reactor generates Energy at the beginning of each normal turn."],
		[&"combat.enemy.shields", "Enemy Shields", "Shields absorb ordinary damage before it reaches Hull. Some attacks bypass Shields."],
	]
	var skip := {"text":"Skip", "run":func(): focus.dismiss()}
	if step < examples.size():
		var example: Array = examples[step]
		focus.present({"targets":[example[0]], "policy":Focus.Policy.RESTRICTED, "outline":true,
			"title":example[1], "rows":[{"text":example[2]}],
			"actions":[{"text":"Next", "run":demo.bind(step + 1), "role":Holo.ActionRole.PRIMARY}, skip]})
	else:
		for i in hand_ids.size():
			if board.hand.cards[i] == null or focus.resolve(hand_ids[i]) == null: continue
			focus.present({"targets":[hand_ids[i]], "allowed":[hand_ids[i]], "policy":Focus.Policy.RESTRICTED, "outline":true,
				"title":"Select a card", "rows":[{"text":"Select the highlighted card to see what it does before spending resources."}],
				"actions":[skip]})
			focus.resolve(hand_ids[i]).grab_focus()
			break


func _forecast_rows(rows: Array[Dictionary], result: Dictionary, player: Dictionary, enemy: Dictionary,
		family: String, after_payment: int) -> void:
	if result.outcomes.is_empty(): return
	if result.uncertain:
		rows.append({"text":"Possible outcomes", "color":Holo.DEFAULT.edge})
	else:
		rows.append({"text":"Forecast", "color":Holo.DEFAULT.edge})
	for side in ["target", "actor"]:
		var before := enemy if side == "target" else player
		var prefix := "Enemy" if side == "target" else "Your"
		for stat in ["shields", "hull", "hull_capacity"] + Stats.RESOURCES + Stats.PRODUCTION:
			var current: int = before[stat]
			if side == "actor" and stat == family: current = after_payment
			var low := 2147483647
			var high := -2147483648
			for outcome in result.outcomes:
				var value: int = outcome[side][stat]
				low = mini(low, value)
				high = maxi(high, value)
			if low != current or high != current:
				var predicted := str(low) if low == high else "%d–%d" % [low, high]
				rows.append({"text":"%s %s · %d → %s" % [prefix, stat.capitalize(), current, predicted]})
	for note in result.limitations:
		rows.append({"text":note, "color":Holo.DEFAULT.warning})


func _matches(slot: int, card: Resource) -> bool:
	return focus.active and board.card_input_ready() and selected_slot == slot and selected_card == card and board.hand.cards[slot] == card


func _commit(slot: int, card: Resource, discard: bool) -> void:
	if not _matches(slot, card) or (not discard and not board._shown_card(card, slot).affordable): return
	focus.dismiss(false, false)
	if discard:
		board._discard_card(slot)
		return
	board._on_card_pressed(slot)
	if card.effects.get("hand_tactic", {}).get("kind", "") == "replace" and is_instance_valid(board.tactic_picker):
		var picker: Control = board.tactic_picker.shade
		if picker.visible:
			picker.visibility_changed.connect(_restore_after_picker.bind(slot, card), CONNECT_ONE_SHOT | CONNECT_DEFERRED)


func _restore_after_picker(slot: int, card: Resource) -> void:
	if board.card_input_ready() and board.hand.cards[slot] == card: choose(slot)


func _inspect(slot: int, card: Resource) -> void:
	if not _matches(slot, card): return
	var source := focus.resolve(hand_ids[slot])
	if source != null: source.hold_input.overlay().present(source, source, source.presentation_settings)


func _clear_selection() -> void:
	if selected_slot >= 0:
		var source := focus.resolve(hand_ids[selected_slot])
		if source != null: source.set_preview_selected(false)
	selected_card = null
	selected_slot = -1
	last_forecast.clear()


func synchronize() -> void:
	if not focus.active: return
	if not board.card_input_ready() or (selected_slot >= 0 and board.hand.cards[selected_slot] != selected_card):
		focus.dismiss(false, false)
