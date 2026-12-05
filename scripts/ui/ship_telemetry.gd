extends RefCounted
## Compact resource and subsystem readouts shared by ship selection and Ship Status.
const Icons = preload("res://scripts/ui/skill_icons.gd")
const Holo = preload("res://scripts/ui/holographic/skin.gd")
const Typography = preload("res://scripts/ui/encounter_presentation.gd")
const RESOURCES := {"materials": "synthesizer", "energy": "reactor", "crew": "quarters"}
const EMP := Color("bd96f8")


static func icon(parent: Control, key: String, tint: Color, extent := 19.0) -> void:
	var image := TextureRect.new()
	image.texture = Icons.texture(key)
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.custom_minimum_size = Vector2.ONE * extent
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	image.modulate = tint
	parent.add_child(image)


static func caption(parent: Control, text: String, points: int, tint: Color, display := false) -> Label:
	var item := Label.new()
	item.text = text
	item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	item.add_theme_font_override("font", Typography.DISPLAY_FONT if display else Typography.UI_FONT)
	item.add_theme_font_size_override("font_size", points)
	item.add_theme_color_override("font_color", tint)
	parent.add_child(item)
	return item


static func resource_row(parent: Control, family: String, producer: String) -> Array[Label]:
	var tint := Holo.family(family)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)
	icon(row, family, tint)
	var name := caption(row, family.capitalize(), 17, tint)
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var reserve := caption(row, "", 24, tint, true)
	var production := caption(row, "", 16, tint)
	production.custom_minimum_size.x = 117
	production.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	production.tooltip_text = producer.capitalize() + " income per turn"
	return [name, reserve, production]
