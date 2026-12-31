extends SceneTree
## Review projections only. Runtime routing never reads descriptions or projected damage.
const Library = preload("res://scripts/cards/card_library.gd")
const Bank = preload("res://scripts/audio/space_bank.gd")
const Director = preload("res://scripts/presentation/command_presentation_director.gd")
const Weapons = preload("res://resources/presentation/combat_weapons.tres")
const GAINS = "materials_gain energy_gain crew_gain"
const HIT = "shield_hit shield_break blocked hull_hit breach pierce ship_destroyed destruction_burst"
const TRAPS = {
	"screen": "shield_restore", "plating": "blocked", "emergency": "shield_restore",
	"reserve": GAINS, "agent": "blocked production_loss", "counter": "blocked production_loss",
	"absorb": "energy_gain", "reclaim": "materials_gain", "salvage": "production_loss materials_gain"
}

var cues := {}
var effects := {}
var launches := {}
var id: String
var failed := false


func add(names: String) -> void:
	for name in names.split(" ", false):
		if not Bank.CUES.has(name):
			push_error("Missing cue " + name)
			failed = true
		cues[name] = true


func shot(style: Resource) -> void:
	var cue := Bank.launch(id, style, style.sound)
	launches[cue] = true
	add(cue)
	if style.family != &"boarding": add("weapon_charge")
	add(HIT)
	if style.impact in ["blast", "torpedo", "shock", "embers", "breach"]: add("ordnance_impact")


func visit(values: Dictionary) -> void:
	for key in values:
		var value = values[key]
		effects[key] = true
		match key:
			"conditional":
				visit(value.get("then", {}))
				visit(value.get("else", {}))
			"damage":
				if value > 0:
					var style: Resource = Weapons.for_identity(id)
					shot(Weapons.styles[&"laser_single"] if style.delivery in ["local", "transfer"] else style)
					add("miss")
			"trap":
				var kind: String = value.kind
				effects["trap/" + kind] = true
				add("trap_arm trap_trigger")
				add(TRAPS.get(kind, ""))
				if value.has("strike") or kind in ["salvo", "pursuit", "reflect"]:
					shot(Weapons.styles[Director.TRAP_STYLES[kind]])
					shot(Weapons.for_identity(id))
			"persistent":
				add("status")
				effects["persistent/" + value.kind] = true
				match value.kind:
					"scheduled_damage": add("scheduled " + HIT)
					"scheduled_gain": add(value.stat + "_gain" if value.has("stat") else GAINS)
					"scheduled_shields": add("shield_restore")
					"production_jam": add("jam")
					"production_boost": add(GAINS)
					"hull_guard", "production_guard", "repair_block", "shield_suppression": add("blocked")
			"hand_tactic":
				effects["hand/" + value.kind] = true
				add("jam" if value.kind in ["jam", "scramble"] else "tactic")
			"shield_sacrifice": add("shield_spend")
			"hull_sacrifice", "self_damage": add("hull_spend")
			"self_damage_regular", "shield_collapse": add("hull_spend shield_hit shield_break")
			"energy_on_shield_break": add("energy_gain")
			"materials_from_shields": add("materials_gain")
			"hull": add("hull_repair production_gain blocked" if value > 0 else "hull_hit")
			"shields": add("shield_restore blocked" if value > 0 else "shield_hit shield_break")
			"break_shields", "shield_collapse_below": add("shield_hit shield_break miss")
			"swap_shields": add("transfer shield_hit shield_break shield_restore")
			"swap_resource": add("transfer resource_drain " + value + "_gain")
			"steal": add("transfer blocked resource_drain")
			"drain": add("resource_drain blocked")
			"random_gain", "random_gain_other", "random_gain_range_other": add(GAINS)
			"materials", "energy", "crew": add(key + "_gain" if value > 0 else "resource_drain")
			"production_other": add("production_gain " + GAINS)
			"enemy_production": visit(value)
			"random_sabotage", "sabotage": add("production_loss blocked")
			"synthesizer", "reactor", "quarters": add("production_gain" if value > 0 else "production_loss blocked")
			"pierce", "retaliation": pass # Modifies the actual hit, no second discharge.
			_:
				push_error("Unmapped effect " + key)
				failed = true


func _initialize() -> void:
	var out := FileAccess.open("res://docs/space_sfx_cards.csv", FileAccess.WRITE)
	out.store_csv_line(["identity", "card", "authored_style", "base_and_upgrade_effects", "possible_launch", "possible_cues"])
	var cards := Library.CARDS + Library.TITANIA_HULL_TEST_CARDS + [preload("res://cards/enemy/iron_counterbattery.tres")]
	for card in cards:
		id = card.identity_key().get_file().get_basename()
		cues.clear()
		launches.clear()
		effects.clear()
		if not card.effects.has("trap"): add("card_play")
		add("card_discard")
		if card.play_again: add("extra")
		visit(card.effects)
		for upgrade in card.upgrade_effects: visit(upgrade)
		out.store_csv_line([id, card.card_name, Weapons.cards.get(id, &"laser_pulse"),
			" ".join(effects.keys()), " ".join(launches.keys()), " ".join(cues.keys())])
	out.close()
	out = FileAccess.open("res://docs/space_sfx_cues.csv", FileAccess.WRITE)
	out.store_csv_line(["cue", "alternating_slots", "trim_db", "pitch", "priority", "group", "cooldown_s", "secondary"])
	for cue in Bank.CUES:
		var spec: Array = Bank.CUES[cue]
		out.store_csv_line([cue, spec[0], str(spec[1]), str(spec[2]), str(spec[3]), spec[4],
			str(spec[5]), spec[6] if spec.size() > 6 else ""])
	out.close()
	print("Space SFX matrix ", cards.size(), " cards and ", Bank.CUES.size(), " cues")
	quit(int(failed))
