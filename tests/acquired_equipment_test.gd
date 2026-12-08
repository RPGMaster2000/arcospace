extends SceneTree
# Current progression: acquisition commits first; the optional modal only changes equipment.
const Host = preload("res://scenes/expedition.tscn")
const State = preload("res://scripts/expedition_state.gd")
const Graph = State.SkillGraph
const Save = preload("res://scripts/persistence/expedition_save.gd")
const Prefs = preload("res://scripts/ui/menu_preferences.gd")
const Tutorial = preload("res://scripts/tutorial/tutorial_profile.gd")
var failures := 0
var checks := 0

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	Prefs.set_skip_cinematics(true)
	Prefs.set_ui_motion(0)
	Tutorial.skip(true)
	root.size = Vector2i(1280,720)
	var host := Host.instantiate()
	host.persistence_enabled = false
	host.rules = host.rules.duplicate(true)
	host.rules.game_mode = "exploration"
	host.rules.warzone_campaign_enabled = false
	host.rules.log_rolls = false
	host.rules.debug_seed = 88115
	host.selected_ship = 1
	root.add_child(host)
	host.start_expedition(State.SkillProgress.GRID)
	var state: Resource = host.state
	var grid = host.skill_grid
	var modal = host.card_management
	state.grant_skill_points(12)
	check(state.purchase_skill("thunderbolt/energy"), "Entry node acquired")
	# Below capacity, acquiring a card automatically equips it and opens no modal.
	host.show_system()
	await process_frame
	host._show_skill_grid()
	grid._select("thunderbolt")
	grid._select("thunderbolt/tactical_assessment")
	grid._purchase("")
	var first_id: String = Graph.nodes()["thunderbolt/tactical_assessment"].card
	check(state.card_equipped(first_id) and not modal.shade.visible, "Free slot equips automatically")
	# Fill remaining slots without consuming station inventory or the next node reward.
	var incoming_id: String = Graph.nodes()["thunderbolt/coordinated_assault"].card
	for card in Graph.Cards.CARDS:
		if state.player_pool().size() == state.deck_limit(): break
		if card.signature_ship >= 0 or card.identity_key() in state.arsenal.inventory or card.identity_key() == incoming_id:
			continue
		state._deck.grant(card,state.ship(),state.rules)
	check(state.player_pool().size() == state.deck_limit(), "Fixture deck full")
	var outgoing: Resource = state.equipment_swap_candidates()[0]
	var outgoing_id: String = outgoing.identity_key()
	check(state.spend_card_upgrade(outgoing_id), "Outgoing upgrade established")
	var owned_before: int = state.owned_cards().size()
	var sp_before: int = state.skills.unspent
	grid._select("thunderbolt/coordinated_assault")
	grid._purchase("")
	check(state.owns_card(incoming_id) and not state.card_equipped(incoming_id)
		and state.owned_cards().size() == owned_before + 1 and state.skills.unspent == sp_before - 1, "Skill reward committed before optional swap")
	check(modal.mode == "equip" and modal.shade.visible and modal.incoming.identity_key() == incoming_id, "Skill purchase presents new equipment modal")
	if modal.mode != "equip":
		host.free()
		quit(1)
		return
	check(modal.confirm_button.disabled and modal.decline_button.visible, "No automatic replacement; decline available")
	check(modal.gallery.cards.all(func(card): return card.signature_ship < 0 and state.card_equipped(card.identity_key())), "Only eligible equipped cards listed")
	var signature: Resource = state.ship().signature_card
	modal.select_card(signature)
	check(modal.confirm_button.disabled and modal.selected_card == null, "Signature cannot be selected")
	var restored: Resource = Save.new().decode(JSON.parse_string(JSON.stringify(Save.encode(state))),state.rules)
	check(restored != null and restored.owns_card(incoming_id) and not restored.card_equipped(incoming_id), "Acquired card survives save before choosing equipment")
	var selected: Resource = modal.gallery.cards.filter(func(card): return card.identity_key() == outgoing_id)[0]
	modal.select_card(selected)
	var revision: int = modal.revision
	modal.confirm_button.pressed.emit()
	check(state.card_equipped(incoming_id) and not state.card_equipped(outgoing_id)
		and state.owns_card(outgoing_id) and state.upgraded_cards[outgoing_id].upgrade_level == 1
		and state.player_pool().size() == state.deck_limit(), "Swap preserves both identities, upgrade and capacity")
	host._management_confirmed("equip",selected,revision)
	check(state.owned_cards().size() == owned_before + 1 and state.card_equipped(incoming_id), "Stale confirmation cannot repeat acquisition")
	check(host.command_center.shade.visible and host.command_center.process_mode == Node.PROCESS_MODE_INHERIT
		and host.screen.process_mode == Node.PROCESS_MODE_DISABLED, "Return to Engineering with underlying HUD still locked")
	host.command_center.dismiss()
	state.service = {"kind":"service","poi":state.rules.trading_outpost,"title":state.rules.trading_outpost.title,"completed":false}
	state.salvage = 300
	host.show_outpost()
	host._show_arsenal("merchant")
	var merchant: Resource = null
	for card in modal.gallery.cards:
		if not state.owns_card(card.identity_key()):
			merchant = card
			break
	check(merchant != null, "Unowned merchant offer")
	if merchant != null:
		var price: int = state.merchant_price(merchant.identity_key())
		var balance: int = state.salvage
		var stock_revision: int = state.service_revision
		var equipped: Array = state.player_pool()
		modal.select_card(merchant)
		modal.confirm_button.pressed.emit()
		check(modal.mode == "equip" and state.owns_card(merchant.identity_key())
			and state.salvage == balance-price and state.service_revision == stock_revision+1, "Merchant grants and charges once before equipment decision")
		modal.decline_button.pressed.emit()
		check(state.player_pool() == equipped and state.owns_card(merchant.identity_key())
			and not state.card_equipped(merchant.identity_key()) and host.view_kind == "poi", "Keep in Collection returns to station with deck unchanged")
		check(not state.purchase_merchant_card(merchant.identity_key(),state.service_revision), "No repurchase of unequipped card")
	check(state.purchase_progression_service("random",state.service_revision), "Random Arsenal prepaid")
	host._show_arsenal("random")
	var random_card: Resource = modal.gallery.cards[0]
	var paid_balance: int = state.salvage
	modal.select_card(random_card)
	modal.confirm_button.pressed.emit()
	check(modal.mode == "equip" and state.owns_card(random_card.identity_key()) and state.arsenal.random_offers.is_empty()
		and state.salvage == paid_balance, "Prepaid acquisition offers the same optional swap without a second charge")
	modal.decline_button.pressed.emit()
	check(state.owns_card(random_card.identity_key()) and not state.card_equipped(random_card.identity_key()), "Declining equipment never declines the reward")
	check(state.available_reward_cards().all(func(card): return not state.owns_card(card.identity_key())), "Rewards exclude the entire owned collection")
	host.free()
	await process_frame
	print("Acquired equipment: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
