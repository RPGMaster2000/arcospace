extends RefCounted
## Assault-only eligibility and display. Never modify the expedition's owned cards.
const Library = preload("res://scripts/cards/card_library.gd")

static func eligible(card: Resource) -> bool:
	# Armour is physical equipment. Exchanging it between opposing formations
	# has no useful ground analogue, including the two upgraded variants.
	# Reactive traps cannot reliably trigger across three separate lanes.
	return card != null and not bool(card.effects.get("swap_shields", false)) and not card.effects.has("trap")

static func assault_equivalent(card: Resource) -> Resource:
	if card == null: return null
	var original: Resource = Library.TITANIA_HULL_GROUND_EQUIVALENTS.get(card.identity_key())
	if original == null: return card
	return original.with_upgrade(card.upgrade_level) if card.upgrade_level > 0 else original


static func filtered(pool: Array) -> Array[Resource]:
	var result: Array[Resource] = []
	for card in pool:
		if not eligible(card): continue
		var equivalent := assault_equivalent(card)
		# Titania’s historical Reactor Overload equivalent is a trap.
		if not eligible(equivalent): continue
		# If the original was also acquired during the test, keep its actual version.
		if equivalent != card and pool.any(func(other): return other != null and other.identity_key() == equivalent.identity_key()):
			continue
		result.append(equivalent)
	return result

static func battle_pool(pool: Array, stock: Array) -> Array[Resource]:
	var result := filtered(pool)
	if result.is_empty(): result = filtered(stock)
	# CardHand otherwise silently uses unfiltered space cards on an empty pool.
	if result.is_empty(): result = filtered(Library.BASE_CARDS)
	return result

static func words(value: String) -> String:
	return value.replace("Replace a chosen", "Replace first eligible").replace("Shields are", "Armor is").replace("Shields", "Armor").replace("Shield", "Armor").replace("Shld.", "Armor").replace("shields", "armor").replace("shield", "armor").replace("Hull", "Health").replace("hull", "health")

# Theme names only; leave strike effects, costs and orbital-support weapons as authored.
static func title(value: String) -> String:
	var base := value.trim_suffix("+").trim_suffix("+")
	var suffix := value.substr(base.length())
	var aliases := {
		"Boarding Party": "Assault Team",
		"Boarding Specialists": "Assault Specialists",
		"Boarding Operations": "Assault Operations",
		"Boarding Raid": "Ground Raid",
		"Precision Boarding": "Precision Assault",
		"Shield Boarding": "Armor Assault",
		"Fleet Quartermaster": "Field Quartermaster",
	}
	return words(str(aliases.get(base, base))) + suffix

static func display(card: Resource, tactical_extra_used := false) -> Resource:
	if card == null: return null
	var result: Resource = card.duplicate()
	result.set_meta("card_identity", card.identity_key())
	result.set_meta("planetary_copy", true)
	if tactical_extra_used and card.play_again and card.effects.has("hand_tactic"):
		result.set_meta("tactical_extra_spent", true)
	result.card_name = title(card.card_name)
	result.description = words(card.description).replace("another card of your choice", "the first eligible card")
	return result
