extends RefCounted
## Reuse the repository's existing card-effect artwork across progression screens.
const Motifs = preload("res://scripts/ui/card_motifs.gd")
const KINDS := {"energy": "energy", "crew": "resource_store", "materials": "materials",
	"shields": "shield", "hull_capacity": "hull", "hull": "hull", "reactor": "production",
	"synthesizer": "production", "quarters": "production", "damage": "attack", "trap": "risk",
	"repair": "repair", "salvage": "materials", "card": "resource_store"}


static func texture(key: String) -> Texture2D:
	return Motifs.texture_for_kind(KINDS.get(key, ""))


static func key_for(key: String) -> String:
	return KINDS.get(key, "resource_store")
