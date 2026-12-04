extends Node

# RESPONSIBILITY: Deal an opening hand and replace used cards.
# DOES NOT: Pay costs, apply effects or manage turns.
const CardLibrary = preload("res://scripts/cards/card_library.gd")
# An empty pool uses card_library.gd. Drag in .tres files for a custom pool.
@export var card_pool: Array[Resource] = []
# An empty starting hand draws randomly. Assign cards for a fixed test hand.
@export var starting_hand: Array[Resource] = []
## For standard player openings only; the signature still uses its ordinary pool draw weight later.
var signature_card: Resource
## Optional query into the owning ship state. The hand never stores a second trap record.
var occupied_trap_slot: Callable
var guided_refill: Callable
# Information belongs to the hand being observed. Only its opponent sees the scan.
var revealed_slot := -1
var reveal_turns := 0
var locked_slot := -1
var tactical_extra_used := false
var next_draw_filter := ""
var last_seek_matched := false
## Player-only soft preference: other identities remain eligible, including small pools.
var anti_repeat_enabled: bool = false
var last_replaced_identity: String = ""
@export_range(0.0, 1.0, 0.05) var held_duplicate_weight: float = 0.25
@export_range(0.0, 1.0, 0.05) var immediate_repeat_weight: float = 0.10
@export_range(1, 6, 1) var max_copies: int = 2
## TUNE: Tier 2 chance when the hand has room: 0.15 = 15%.
@export_range(0.0, 1.0, 0.01) var tier_two_chance: float = 0.15
## TUNE: Tier 3 chance when eligible. Zero disables random Tier 3 draws.
@export_range(0.0, 1.0, 0.01) var tier_three_chance: float = 0.05
## Tier 3 unlocks independently of Tier 2.
@export_range(0, 20, 1) var tier_three_locked_turns: int = 5
## TUNE: Tier 2 is unavailable through this full round, including opening hands.
@export_range(0, 20, 1) var tier_two_locked_turns: int = 2
var identity_weights: Dictionary = {}
var family_weights: Dictionary = {}
var effect_weights: Dictionary = {}
const Preferences = preload("res://scripts/cards/card_preferences.gd")
var current_round: int = 1
var drop_multiplier: float = 1.0
var cards: Array[Resource] = []
var rng := RandomNumberGenerator.new()
var allocation_mode: String = "balanced"
var _allocation_enabled: bool = false
var _allocation_multiplier: float = 1.0

#region Allocation and opening


# Only Board's player hand opts in. No RNG or current-hand changes on mode selection.
func configure_player_allocation(multiplier: float) -> void:
	_allocation_enabled = true
	anti_repeat_enabled = true
	_allocation_multiplier = maxf(1.0, multiplier) if is_finite(multiplier) else 1.0
	allocation_mode = "balanced"


func select_allocation(mode: String) -> bool:
	if not _allocation_enabled or mode not in ["balanced", "offense", "defense", "systems"]:
		return false
	allocation_mode = mode
	return true


func deal(size: int) -> void:
	if occupied_trap_slot.is_valid() and int(occupied_trap_slot.call()) >= 0: return
	reset_tactics()
	last_replaced_identity = ""
	cards.clear()
	for slot in range(size):
		var initial: Resource = starting_hand[slot] if slot < starting_hand.size() else null
		if initial != null and _eligible(initial, -1):
			cards.append(initial)
		else:
			cards.append(draw_card())


func deal_player_opening() -> void:
	if occupied_trap_slot.is_valid() and int(occupied_trap_slot.call()) >= 0: return
	reset_tactics()
	last_replaced_identity = ""
	# Opening only: two costs from each family, without changing replacement draws.
	# Fixed Inspector/test cards keep their slots when they satisfy quota and eligibility.
	cards.clear()
	cards.resize(6)
	var remaining: Dictionary = {"materials": 2, "energy": 2, "crew": 2}
	# Place the ship signature before other opening slots; keep the family quota intact.
	if signature_card != null and signature_card in card_pool and _eligible(signature_card, -1):
		cards[0] = signature_card
		remaining[signature_card.family] -= 1
	for slot in range(6):
		var initial: Resource = starting_hand[slot] if slot < starting_hand.size() else null
		if cards[slot] == null and initial != null and remaining.get(initial.family, 0) > 0 and _eligible(initial, -1):
			cards[slot] = initial
			remaining[initial.family] -= 1
	var families: Array[String] = []
	for family in remaining:
		for n in range(remaining[family]):
			families.append(family)
	# Shuffle slot families using this hand's seed, not the global RNG.
	for index in range(families.size() - 1, 0, -1):
		var other: int = rng.randi_range(0, index)
		var value: String = families[index]
		families[index] = families[other]
		families[other] = value
	for slot in range(6):
		if cards[slot] == null:
			cards[slot] = draw_card(-1, families.pop_back())


#endregion

#region Weighted draws


# Filter eligibility first, roll rarity, then weight identities within that rarity; cost is not a draw filter.
# EXTEND: New draw weights must preserve _eligible, tier fallback and player/enemy separation.
func _buckets(excluded_slot: int, required_family: String, filter: String, different := false) -> Dictionary:
	var pool: Array = card_pool if not card_pool.is_empty() else CardLibrary.BASE_CARDS
	var buckets: Dictionary = {1: [], 2: [], 3: []}
	for card in pool:
		# Custom repeated entries are weights, not extra hand slots; acquisitions use identity_weights.
		if (
			card != null
			and (required_family.is_empty() or card.family == required_family)
			and (not different or card.identity_key() != cards[excluded_slot].identity_key())
			and _matches_filter(card, filter)
			and _eligible(card, excluded_slot)
			and (not card_pool.is_empty() or card.signature_ship < 0)
		):
			buckets[card.tier].append(card)
	return buckets


static func _matches_filter(card: Resource, filter: String) -> bool:
	match filter:
		"repair": return card.effects.get("hull", 0) > 0
		"offense", "defense", "systems": return card.allocation_category == filter
		"materials", "energy", "crew": return card.family == filter
	return true


func can_draw_filtered(slot: int, filter: String, different := false) -> bool:
	var buckets := _buckets(slot, "", filter, different)
	return not buckets[1].is_empty() or (tier_two_chance * drop_multiplier > 0.0 and not buckets[2].is_empty()) or (tier_three_chance > 0.0 and not buckets[3].is_empty())


func draw_card(excluded_slot: int = -1, required_family: String = "", filter: String = "", different := false, fallback := false) -> Resource:
	var constrained := different or not filter.is_empty()
	var buckets := _buckets(excluded_slot, required_family, filter, different)
	if constrained and not fallback and buckets[1].is_empty() \
		and (tier_two_chance * drop_multiplier <= 0.0 or buckets[2].is_empty()) \
		and (tier_three_chance <= 0.0 or buckets[3].is_empty()):
		return null
	var roll: float = rng.randf()
	var tier: int = 1
	var tier_two_rate := clampf(tier_two_chance * drop_multiplier, 0, 1.0)
	if roll < tier_two_rate:
		tier = 2
	elif roll < tier_two_rate + tier_three_chance:
		tier = 3
	# A locked, empty or occupied higher tier falls back to Tier 1.
	var eligible: Array = buckets[tier] if not buckets[tier].is_empty() else buckets[1]
	if constrained and eligible.is_empty():
		# Reuse the rarity roll. A search cannot upgrade a failed roll.
		if not fallback: return null
		buckets = _buckets(excluded_slot, required_family, "")
		eligible = buckets[tier] if not buckets[tier].is_empty() else buckets[1]
	if eligible.is_empty():
		# Incomplete custom pools must not block a valid draw; bundled player pools meet 2/2/2.
		if not required_family.is_empty():
			return draw_card(excluded_slot)
		# Custom test pools may contain only Tier 2; respect the cap rather than overfill.
		push_warning("No eligible cards in the selected tier or Tier 1 fallback.")
		return null
	var total: float = 0.0
	for card in eligible:
		total += _draw_weight(card)
	var selection: float = rng.randf() * total
	for card in eligible:
		selection -= _draw_weight(card)
		if selection <= 0:
			return card
	return eligible.back()


func _draw_weight(card: Resource) -> float:
	var weight: float = (
		maxf(0.01, float(identity_weights.get(card.identity_key(), 1.0)))
		* Preferences.draw_weight(card, family_weights, effect_weights)
	)
	if (
		_allocation_enabled
		and allocation_mode != "balanced"
		and card.allocation_category == allocation_mode
	):
		weight *= _allocation_multiplier
	if anti_repeat_enabled:
		var held: int = 0
		for item in cards:
			if item != null and item.identity_key() == card.identity_key(): held += 1
		if held > 0: weight *= pow(held_duplicate_weight, held)
		if card.identity_key() == last_replaced_identity: weight *= immediate_repeat_weight
	return maxf(weight, 0.0001)


# Count identities excluding the replaced slot; upgrades keep original rarity and duplicate identity.
func _eligible(card: Resource, excluded_slot: int) -> bool:
	if (card.tier == 2 and current_round <= tier_two_locked_turns
		or card.tier == 3 and current_round <= tier_three_locked_turns):
		return false
	var copies: int = 0
	for slot in range(cards.size()):
		if slot == excluded_slot or cards[slot] == null:
			continue
		if card.tier > 1 and cards[slot].tier == card.tier:
			return false
		if cards[slot].identity_key() == card.identity_key():
			copies += 1
	return copies < max_copies


#endregion

#region Owned card updates


func apply_upgrades(upgrades: Dictionary, protected_slot := -1) -> void:
	for slot in range(card_pool.size()):
		card_pool[slot] = upgrades.get(card_pool[slot].identity_key(), card_pool[slot])
	for slot in range(cards.size()):
		if slot != protected_slot and cards[slot] != null:
			var upgraded: Resource = upgrades.get(cards[slot].identity_key(), cards[slot])
			if upgraded != cards[slot]: forget_slot(slot)
			cards[slot] = upgraded


func replace_card(slot: int) -> void:
	if occupied_trap_slot.is_valid() and int(occupied_trap_slot.call()) == slot: return
	if slot < 0 or slot >= cards.size():
		return
	# Exclude the used card when counting copies for its replacement.
	last_replaced_identity = cards[slot].identity_key() if cards[slot] != null else ""
	forget_slot(slot)
	var filter := next_draw_filter
	next_draw_filter = ""
	var authored: Resource = guided_refill.call(slot) if guided_refill.is_valid() and filter.is_empty() else null
	cards[slot] = authored if authored != null else draw_card(slot, "", filter, false, true)
	last_seek_matched = not filter.is_empty() and cards[slot] != null and _matches_filter(cards[slot], filter)


func force_replace(slot: int, filter: String) -> bool:
	if not targetable(slot): return false
	var drawn := draw_card(slot, "", filter, true)
	if drawn == null: return false
	last_replaced_identity = cards[slot].identity_key()
	forget_slot(slot)
	cards[slot] = drawn
	return true


func targetable(slot: int) -> bool:
	return (slot >= 0 and slot < cards.size() and cards[slot] != null
		and (not occupied_trap_slot.is_valid() or slot != int(occupied_trap_slot.call())))


func revealed_card() -> Resource:
	return cards[revealed_slot] if reveal_turns > 0 and targetable(revealed_slot) else null


func forget_slot(slot: int) -> void:
	if revealed_slot == slot:
		revealed_slot = -1
		reveal_turns = 0
	if locked_slot == slot: locked_slot = -1


func end_tactical_turn() -> void:
	if reveal_turns > 0:
		reveal_turns -= 1
		if reveal_turns == 0: revealed_slot = -1
	locked_slot = -1
	tactical_extra_used = false


func reset_tactics() -> void:
	revealed_slot = -1
	reveal_turns = 0
	locked_slot = -1
	tactical_extra_used = false
	next_draw_filter = ""

#endregion
