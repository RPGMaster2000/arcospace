extends RefCounted

const Holo = preload("res://scripts/ui/holographic/skin.gd")
const HoloMotion = preload("res://scripts/ui/holographic/motion.gd")

const Sound = preload("res://scripts/audio/sfx.gd")

# RESPONSIBILITY: Share encounter glyphs, colors, fonts and control styling.
# Presentation only: replace glyphs here later without touching encounter logic.
const EMOJI_FONT = preload("res://assets/fonts/ArcospaceEmoji.ttf")
const UI_FONT = preload("res://assets/fonts/emoji_ui.tres")
const DISPLAY_FONT = preload("res://assets/fonts/ui/display_font.tres")
const ICONS = {
	"fuel_depot": ["🏪", "DEPOT"],
	"sensor_relay": ["📡", "RELAY"],
	"ancient_navigation_array": ["✨", "ARRAY"],
	"raider_cache": ["☠️", "CACHE"],
	"mining_operation": ["⛏️", "MINE"],
	"gas_giant": ["🪐", "GAS"],
	"derelict_starship": ["🚀", "WRECK"],
	"research_station": ["🛰️", "LAB"],
	"trading_outpost": ["⚖", "TRADE"],
	"spatial_anomaly": ["✨", "RIFT"],
	"radiation_nebula": ["☢️", "RAD"],
	"distress_signal": ["📡", "SOS"],
	"pirate_debris_field": ["☠️", "DEBRIS"],
	"unstable_wormhole": ["🌀", "RIFT"],
	"quarantined_colony": ["⚕️", "COLONY"],
	"battle": ["🚀", "COMBAT"],
	"synthesizer": ["🛠️", "SYNTH"],
	"reactor": ["⚡", "REACTOR"],
	"quarters": ["👥", "QUARTERS"],
	"approach": ["🔎", "SCAN"],
	"card": ["🃏", "CARD"],
	"automated": ["⚙️", "AUTO"],
	"industrial": ["🏭", "INDUSTRY"],
	"deep_mining": ["💎", "CORE"],
	"elite": ["⚔️", "ELITE"],
	"boss": ["⚔️", "BOSS"],
	"hull": ["❤️", "HULL"],
	"shields": ["🛡️", "SHIELDS"],
	"salvage": ["🪨", "SALVAGE"],
	"materials": ["🛠️", "MATERIALS"],
	"energy": ["⚡", "ENERGY"],
	"crew": ["👥", "CREW"],
	"travel": ["🌌", "FTL"],
	"jump": ["⚡", "EMP"],
	"hazard": ["⚠️", "HAZARD"]
}
const EMP_ACTION := "Fire at full charge to disable the enemy and end the battle."
const FTL_ACTION := "Use FTL Jump to leave a secured system."
const MEANINGS = {
	"hull": "Hull — Damage carries over. Excess Hull is temporary Ablative Plating.",
	"shields": "Shields — temporary protection, reset between battles.",
	"salvage": "Salvage — persistent expedition currency for repairs and services.",
	"materials": "Materials — combat resource produced by Synthesizer.",
	"energy": "Energy — combat resource produced by Reactor.",
	"crew": "Crew — combat resource produced by Quarters.",
	"synthesizer": "Synthesizer — Materials gained each normal turn.",
	"reactor": "Reactor — Energy gained each normal turn.",
	"quarters": "Quarters — Crew gained each normal turn.",
	"travel": FTL_ACTION,
	"jump": "EMP Pulse — " + EMP_ACTION,
	"hazard": "Hazard / modifier — tap to inspect conditions and effects.",
	"card": "Cards — Equip owned cards in Tactical Archive to draw them in battle."
}


static func meaning(key: String) -> String:
	return MEANINGS.get(key, key.replace("_", " ").capitalize())


static func modifier_key(kind: int) -> String:
	return [
		"approach", "mining_operation", "energy", "hazard", "radiation_nebula", "spatial_anomaly", "materials", "crew"
	][clampi(kind, 0, 7)]


const COLORS = {
	"ordinary": Color("5d9c7b"),
	"hazard": Color("d69b58"),
	"battle": Color("ce7777"),
	"special": Color("6aa7d7")
}


static func icon(key: String, font: Font, text_only: bool = false) -> String:
	var entry: Array = ICONS.get(key, ICONS.approach)
	if (
		not text_only
		and (
			EMOJI_FONT.has_char(str(entry[0]).unicode_at(0))
			or font.has_char(str(entry[0]).unicode_at(0))
		)
	):
		return entry[0]
	return "[" + str(entry[1]) + "]"


static func approach_key(poi: Resource, slot: int, approach: Resource) -> String:
	if approach.has_meta("strategic_reward") and approach.get_meta("strategic_reward").has("extraction"):
		return "automated"
	if poi_key(poi) == "mining_operation" and slot < 4:
		return ["mining_operation", "automated", "industrial", "deep_mining"][slot]
	var requirement: String = approach.requirement
	return requirement if not requirement.is_empty() else poi_key(poi)


static func classification(encounter: Dictionary) -> String:
	if encounter.kind == "battle":
		return "battle"
	if encounter.poi.hazardous:
		return "hazard"
	return "special" if encounter.poi.anomalous_presentation else "ordinary"


static func poi_key(poi: Resource) -> String:
	return poi.resource_path.get_file().get_basename()


static func style(accent: Color, selected: bool = false, muted: bool = false, role: String = "panel") -> Holo.Frame:
	return Holo.frame(role, accent, "disabled" if muted else ("selected" if selected else ""))


# Retain a Window for exclusive input and focus above a paused Settings
# layer. The same panel, typography and touch target serve every write notice.
static func storage_notice() -> AcceptDialog:
	var dialog := AcceptDialog.new()
	dialog.process_mode = Node.PROCESS_MODE_ALWAYS
	dialog.borderless = true
	dialog.dialog_autowrap = true
	dialog.add_to_group(&"storage_notice")
	dialog.theme = Theme.new()
	dialog.theme.set_constant("buttons_min_width", "AcceptDialog", 180)
	dialog.theme.set_constant("buttons_min_height", "AcceptDialog", 52)
	var panel := Holo.frame("dialog", Holo.DEFAULT.warning)
	panel.set_content_margin_all(18)
	dialog.theme.set_stylebox("panel", "AcceptDialog", panel)
	var label := dialog.get_label()
	label.add_theme_font_override("font", UI_FONT)
	label.add_theme_color_override("font_color", Holo.DEFAULT.text)
	label.add_theme_font_size_override("font_size", 22)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var close := dialog.get_ok_button()
	action(close, true)
	close.text = "Close"
	dialog.about_to_popup.connect(func(): close.custom_minimum_size = Vector2(180, 52))
	return dialog


static func action(button: Button, primary: bool = false, skin: Holo.Settings = Holo.DEFAULT) -> void:
	Holo.action(button, Color.TRANSPARENT, primary, skin)
	if not Engine.is_editor_hint():
		Sound.bind_ui(button, primary)
		HoloMotion.bind_button(button)
