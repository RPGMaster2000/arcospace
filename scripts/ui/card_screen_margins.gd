extends RefCounted

const Layout = preload("res://scripts/ui/battle_layout.gd")
const Holo = preload("res://scripts/ui/holographic/skin.gd")


## Safe-area margins position the outer frame; the stylebox reserves real inner padding.
static func framed_content(margin: MarginContainer, horizontal: int, vertical: int) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = "ContentFrame"
	var style := Holo.frame("dialog")
	style.content_margin_left = horizontal
	style.content_margin_right = horizontal
	style.content_margin_top = vertical
	style.content_margin_bottom = vertical
	panel.add_theme_stylebox_override("panel", style)
	margin.add_child(panel)
	return panel


static func fit(margin: MarginContainer, padding: int) -> void:
	var window := DisplayServer.window_get_size()
	var inset := Layout.scaled_insets(DisplayServer.get_display_safe_area(), window, margin.size) 		if OS.has_feature("android") or OS.has_feature("ios") else Vector4.ZERO
	apply(margin, padding, inset)


static func apply(margin: MarginContainer, padding: int, inset: Vector4) -> void:
	var sides := ["left", "top", "right", "bottom"]
	for side in sides.size():
		margin.add_theme_constant_override("margin_" + sides[side], padding + maxi(0, roundi(inset[side])))
