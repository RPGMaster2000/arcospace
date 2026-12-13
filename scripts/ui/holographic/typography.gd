extends RefCounted
## Shared authored type roles for the tactical interface.
const Identity = preload("res://assets/fonts/ui/tactical/Exo_2/Exo2-ExtraBoldItalic.ttf")
const Command = preload("res://assets/fonts/ui/tactical/Exo_2/Exo2-BoldItalic.ttf")
const Reserve = preload("res://assets/fonts/ui/tactical/Exo_2/Exo2-Bold.ttf")
const Price = preload("res://assets/fonts/ui/tactical/Exo_2/Exo2-ExtraBold.ttf")
const Heading = preload("res://assets/fonts/ui/tactical/Barlow_Semi_Condensed/BarlowSemiCondensed-Bold.ttf")
const Body = preload("res://assets/fonts/ui/tactical/Barlow_Semi_Condensed/BarlowSemiCondensed-SemiBold.ttf")
const Fallback = preload("res://assets/fonts/emoji_ui.tres")

static var _faces: Dictionary[Font, FontVariation] = {}


static func face(base: Font) -> FontVariation:
	if not _faces.has(base):
		var variation := FontVariation.new()
		variation.base_font = base
		variation.fallbacks = [Fallback]
		if base in [Reserve, Price]:
			variation.opentype_features = {TextServerManager.get_primary_interface().name_to_tag("tnum"): 1}
		_faces[base] = variation
	return _faces[base]
