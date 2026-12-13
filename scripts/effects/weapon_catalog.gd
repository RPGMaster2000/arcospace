extends Resource

const Style := preload("res://scripts/effects/weapon_style.gd")

@export var styles: Dictionary[StringName, Style] = {}
@export var cards: Dictionary[String, StringName] = {}


func for_identity(identity: String) -> Style:
	var key := identity.get_file().get_basename()
	return styles.get(cards.get(key, &"laser_pulse"))


func for_card(card: Resource) -> Style:
	return for_identity(card.identity_key()) if card != null else styles[&"laser_pulse"]
