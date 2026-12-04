extends RefCounted
## An opening exercise authored with the ordinary card library and resolver.
const Profile = preload("res://scripts/tutorial/tutorial_profile.gd")
const Seed := 0x47554944
const PLAYER_HAND = [
	preload("res://cards/12_laser_burst.tres"),
	preload("res://cards/10_shield_recharge.tres"),
	preload("res://cards/03_hull_patch.tres"),
	preload("res://cards/11_reactor_upgrade.tres"),
	preload("res://cards/20_torpedo_salvo.tres"),
	preload("res://cards/14_energy_surge.tres")
]
const PLAYER_REFILLS = [
	preload("res://cards/13_plasma_strike.tres"),
	preload("res://cards/30_siege_driver.tres"),
	preload("res://cards/20_torpedo_salvo.tres"),
	preload("res://cards/01_shield_plating.tres"),
	preload("res://cards/28_breach_charge.tres"),
	preload("res://cards/03_hull_patch.tres")
]
const ENEMY_HAND = [
	preload("res://cards/12_laser_burst.tres"),
	preload("res://cards/20_torpedo_salvo.tres"),
	preload("res://cards/10_shield_recharge.tres"),
	preload("res://cards/03_hull_patch.tres"),
	preload("res://cards/16_missile_team.tres"),
	preload("res://cards/01_shield_plating.tres")
]


static func applies(state: Resource, index: int) -> bool:
	return state != null and state.system_number == 1 and state.battles_won == 0 and index >= 0 and state.guided.get("encounter", -1) == index


static func configure(setup: RefCounted) -> void:
	setup.guided = true
	setup.modifier = 0
	var player: RefCounted = setup.player_state
	player.shields = 7
	player.crew = 1
	player.quarters = 1
	player.materials = 16
	player.energy = 16
	var enemy: RefCounted = setup.enemy_state
	enemy.hull = 9
	enemy.hull_capacity = 9
	enemy.shields = 4
	enemy.materials = 12
	enemy.energy = 10
	enemy.crew = 20
	enemy.synthesizer = 2
	enemy.reactor = 2
	enemy.quarters = 2


static func active(board: Node) -> bool:
	return (board.battle_setup != null and board.battle_setup.guided
		and board.expedition.guided.get("step") != "free" and not Profile.skipped())


static func expected_slot(board: Node) -> int:
	# The extra-action flag is presentation state. The saved replacement is
	# also sufficient to recognize a settled Play Again checkpoint.
	if not active(board) or board.turn_number > 6: return -1
	var slot: int = board.turn_number - 1
	return slot if board.hand.cards[slot] == PLAYER_HAND[slot] else -1


static func player_refill(board: Node, slot: int) -> Resource:
	if not active(board) or board.turn_number > 6 or slot != board.turn_number - 1:
		return null
	return PLAYER_REFILLS[slot]


static func enemy_move(board: Node) -> int:
	if not active(board) or board.turn_number > 5: return -1
	var slot: int = board.turn_number - 1
	var card: Resource = board.enemy_hand.cards[slot]
	if card == ENEMY_HAND[slot] and board._can_play_card(card, false, "enemy"): return slot
	return -1
