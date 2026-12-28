extends Node

# RESPONSIBILITY: Schedule one encounter modifier and resolve its card adjustments.
# DOES NOT: Advance turns, change hands, or present animations.
# EXTEND: Record scaling/classification decisions in card_effect_contract.gd; preserve timing/RNG.
const Persistent = preload("res://scripts/combat/persistent_effects.gd")
const Effects = preload("res://scripts/cards/card_effects.gd")
const NAMES = ["None", "Asteroid belt", "Ion storm", "Solar flare", "Nebula", "Temporal Rift", "Metal storm", "Psionic storm"]
# One storm implementation; IDs 0..5 and the historical ion_factor field stay compatible.
const STORMS = {
	2: {"family":"energy", "short":"ION", "color":Color(0.12,0.45,1.0), "glow":Color(0.15,0.55,1.0)},
	6: {"family":"materials", "short":"METAL", "color":Color("d9a45a"), "glow":Color("d9a45a")},
	7: {"family":"crew", "short":"PSIONIC", "color":Color("c586ed"), "glow":Color("c586ed")},
}
static func storm_family(selection: int) -> String:
	return STORMS.get(selection,{}).get("family","")
static func storm_color(selection: int, glow: bool = false) -> Color:
	return STORMS.get(selection,{}).get("glow" if glow else "color",Color.WHITE)
static func storm_applies(card: Resource, context: Dictionary) -> bool:
	var selection: int = context.get("kind",0)
	return card != null and not card.effects.has("trap") and STORMS.has(selection) and context.get("active",false) and card.family == context.get("storm_family",storm_family(selection))
func affects_card(card: Resource) -> bool:
	return storm_applies(card,forecast_context())
func storm_text() -> String:
	return "%s AMPLIFIED ×2" % storm_family(kind).to_upper()

## TUNE: Full rounds between events, counted after an event ends.
const TEMPORAL_DROP_MULTIPLIER: float = 2.0  # TUNE: Tier 2 draw multiplier for the whole battle.
const MIN_INTERVAL: int = 3
const MAX_INTERVAL: int = 6
## TUNE: Event duration in complete player/enemy rounds.
const ACTIVE_ROUNDS: int = 3
## TUNE: Independent hit chance for EACH ship when the battlefield launches a shower.
const ASTEROID_CHANCE: float = 0.50
## TUNE: Damage per asteroid hit; shields absorb it first.
const ASTEROID_DAMAGE: int = 10
## TUNE: Internal miss rate: 30 means 70% starting sensor efficiency.
## Change MAX to set minimum efficiency (100 - MAX); STEP controls drift per round.
const NEBULA_START: int = 30
const NEBULA_STEP: int = 10
const NEBULA_MAX: int = 70
var kind: int = 0
var active: bool = false
# One announced multiplier for every storm; keep the public name for existing callers.
var ion_factor: float = 1.0
var next_round: int = 0
var ends_round: int = 0
var miss_rate: int = NEBULA_START
var last_hull_damage: Dictionary = {"actor": 0, "target": 0}
var rng := RandomNumberGenerator.new()


## Expedition distribution remains uniform, including None. Keep one RNG draw.
static func roll_encounter(generator: RandomNumberGenerator) -> int:
	return generator.randi_range(0, NAMES.size() - 1)


static func description(selection: int) -> String:
	var timing = (
		"First event on round %d–%d, then %d–%d rounds after each event ends"
		% [1 + MIN_INTERVAL, 1 + MAX_INTERVAL, MIN_INTERVAL, MAX_INTERVAL]
	)
	if STORMS.has(selection):
		var lore: String = {6:" Magnetized metallic dust disrupts fabrication and material transfer.",7:" Exotic particles disrupt neural coordination and crew communication."}.get(selection,"")
		return "%s: %s card effects ×2 for %d rounds, for both ships. Costs stay unchanged." % [timing,storm_family(selection).capitalize(),ACTIVE_ROUNDS] + lore
	match selection:
		1:
			return (
				"%s: each ship independently has a %d%% chance of taking %d damage, Shields first."
				% [timing, roundi(ASTEROID_CHANCE * 100), ASTEROID_DAMAGE]
			)
		3:
			return (
				"%s: both ships' Shields go offline for %d rounds. Stored Shields return afterward; restoration is suppressed during the flare."
				% [timing, ACTIVE_ROUNDS]
			)
		4:
			return (
				"Both ships start at %d%% combat-card hit rate. Miss chance drifts by up to %d points each round (0–%d%%). Misses still cost resources and retain explicit self-damage."
				% [100 - NEBULA_START, NEBULA_STEP, NEBULA_MAX]
			)
		5:
			return (
				"Tier 2 card draw chance ×%.0f for both hands throughout this battle. Early-round locks and hand caps still apply."
				% TEMPORAL_DROP_MULTIPLIER
			)
	return "No environmental battle modifier. Pending expedition effects still apply."


func configure(selection: int, battle_seed: int = -1) -> void:
	kind = clampi(selection, 0, NAMES.size() - 1)
	if battle_seed < 0:
		rng.randomize()
	else:
		rng.seed = battle_seed
	active = false
	ion_factor = 1.0
	miss_rate = NEBULA_START
	next_round = 1 + rng.randi_range(MIN_INTERVAL, MAX_INTERVAL)


func begin_round(round_number: int) -> String:
	if kind == 0 or kind == 5:
		return ""
	if kind == 4:
		if round_number > 1:
			miss_rate = clampi(
				miss_rate + rng.randi_range(-NEBULA_STEP, NEBULA_STEP), 0, NEBULA_MAX
			)
		return "NEBULA · SENSORS UNSTABLE" if round_number == 1 else ""
	if active and round_number >= ends_round:
		active = false
		ion_factor = 1.0
		next_round = round_number + rng.randi_range(MIN_INTERVAL, MAX_INTERVAL)
	if not active and round_number >= next_round:
		if kind == 1:
			# Asteroids are an instant third-party attack, not a round-long card effect.
			next_round = round_number + rng.randi_range(MIN_INTERVAL, MAX_INTERVAL)
			return "ASTEROID SHOWER"
		active = true
		ends_round = round_number + ACTIVE_ROUNDS
		if STORMS.has(kind):
			# Keep the historical RNG draw so seeded event timing remains identical.
			rng.randf()
			ion_factor = 2.0
			return NAMES[kind].to_upper() + " · " + storm_text()
		return ["", "ASTEROIDS INCOMING", "ION STORM ACTIVE", "SOLAR FLARE · SHIELDS OFFLINE"][kind]
	return ""


func shields_disabled() -> bool:
	return kind == 3 and active


func status_text(round_number: int) -> String:
	if kind == 5:
		return "TEMPORAL RIFT · Tier 2 drop rate ×%.0f" % TEMPORAL_DROP_MULTIPLIER
	if kind == 0:
		return ""
	if kind == 4:
		return "Targeting Sensor Efficiency · Hit rate: %d%%" % (100 - miss_rate)
	if active:
		return (
			NAMES[kind].to_upper()
			+ " ACTIVE · "
			+ ("Shields offline" if kind == 3 else storm_text())
			+ " · %d rounds left" % maxi(0, ends_round - round_number)
		)
	var phrases: Array[String] = ["", "asteroids pass by", "next ion storm", "next solar flare"]
	return "%d turns until %s" % [maxi(0, next_round - round_number), ("next " + NAMES[kind].to_lower()) if STORMS.has(kind) else phrases[kind]]


func meter_value(round_number: int) -> float:
	if kind == 5:
		return 100.0
	if kind == 4:
		return float(100 - miss_rate)
	return (
		100.0
		if active
		else clampf(100.0 * (1.0 - float(next_round - round_number) / MAX_INTERVAL), 0, 100)
	)


static func is_combat(effects: Dictionary) -> bool:
	if effects.has("retaliation"): return true
	if effects.get("persistent", {}).get("kind", "") in Persistent.HOSTILE or effects.get("hand_tactic", {}).get("kind", "") in ["jam", "scramble"]:
		return true
	for key in [
		"damage",
		"break_shields",
		"drain",
		"steal",
		"sabotage",
		"random_sabotage",
		"swap_shields",
		"shield_collapse_below",
		"shield_collapse",
		"swap_resource",
		"enemy_production"
	]:
		if effects.get(key, false):
			return true
	var condition: Dictionary = effects.get("conditional", {})
	return (
		is_combat(condition.get("then", {})) or is_combat(condition.get("else", {}))
		if not condition.is_empty()
		else false
	)


static func _scaled(effects: Dictionary, factor: float) -> Dictionary:
	var result: Dictionary = effects.duplicate(true)
	for key in result:
		if key in ["persistent", "retaliation", "trap", "hand_tactic"]: continue
		if key == "sabotage" and result[key] is bool:
			# Legacy true means -1 to each enemy production; ion scales this amount too.
			result[key] = int(floor((1.0 if result[key] else 0.0) * factor))
		elif result[key] is Dictionary:
			result[key] = _scaled(result[key], factor)
		elif (
			key not in ["pierce", "shield_collapse_below", "threshold", "chance", "shield_sacrifice", "hull_sacrifice"]
			and (result[key] is int or result[key] is float)
		):
			# TUNE: Half effects round down, including +1 production becoming zero.
			result[key] = int(floor(float(result[key]) * factor))
	return result


# Snapshot only current effect context, never the scheduler or RNG.
func forecast_context() -> Dictionary:
	return {"kind":kind,"active":active,"ion_factor":ion_factor,"miss_rate":miss_rate,"storm_family":storm_family(kind),"storm_factor":ion_factor}


# Shared detached-state execution. Caller owns snapshots, report and RNG/draw policy.
static func can_play_in_context(card: Resource, actor: Dictionary, context: Dictionary) -> bool:
	return Effects.can_pay(card, actor) and not (context.get("kind", 0) == 3
		and context.get("active", false) and card.effects.has("shield_sacrifice"))


static func resolve_effects(card: Resource, actor: Dictionary, target: Dictionary, context: Dictionary,
	generator: RandomNumberGenerator, report: Dictionary, forecast_draws: RefCounted = null,
	missed: bool = false, attack_advantage: String = "", presentation: RefCounted = null) -> bool:
	if not can_play_in_context(card, actor, context):
		return false
	var modified: Resource = card.duplicate(true)
	modified.set_meta("card_identity", card.identity_key())
	if missed:
		var retained: Dictionary = {}
		for key in ["self_damage", "hull_sacrifice"]:
			if card.effects.has(key): retained[key] = card.effects[key]
		modified.effects = retained
	elif storm_applies(card,context):
		modified.effects = _scaled(card.effects,context.get("storm_factor",context.get("ion_factor",1.0)))
	var saved_actor_shields: int = actor.shields
	var saved_target_shields: int = target.shields
	var flare: bool = context.get("kind",0) == 3 and context.get("active",false)
	if flare:
		if presentation != null:
			presentation.record("field_offline", "actor", "", 0, 0, int(modified.effects.get("shields", 0)),
				{"cause": "solar_flare", "actor_stored": saved_actor_shields, "target_stored": saved_target_shields})
		actor.shields = 0
		target.shields = 0
		modified.effects = modified.effects.duplicate(true)
		modified.effects.erase("shields")
		modified.effects.erase("swap_shields")
	var played: bool = Effects.play(modified,actor,target,generator,false,report,-1,forecast_draws,
		attack_advantage,flare,not missed,presentation)
	if flare:
		actor.shields = saved_actor_shields
		target.shields = saved_target_shields
	return played


# Live scheduler/RNG and notices stay here; forecast never calls this Node method.
func play(card: Resource, actor: Dictionary, target: Dictionary, roll: float = -1.0,
		attack_advantage: String = "", presentation: RefCounted = null) -> String:
	if not Effects.can_pay(card, actor) or (shields_disabled() and card.effects.has("shield_sacrifice")):
		return ""
	var new_command: bool = card.effects.has("hand_tactic") or card.effects.get("persistent", {}).get("kind", "") == "tax"
	var chance: float = rng.randf() if roll < 0.0 and (not new_command or kind == 4 and is_combat(card.effects)) else roll
	var missed: bool = kind == 4 and is_combat(card.effects) and chance < miss_rate / 100.0
	var notice: String = ""
	if missed:
		notice = "MISS · NEBULA INTERFERENCE"
	elif affects_card(card):
		notice = NAMES[kind].to_upper() + " · " + storm_text()
	resolve_effects(card,actor,target,forecast_context(),rng,last_hull_damage,null,missed,attack_advantage,presentation)
	return notice


static func shielded_hit(ship: Dictionary, damage: int) -> void:
	var blocked: int = mini(ship.shields, damage)
	ship.shields -= blocked
	ship.hull = maxi(0, ship.hull - damage + blocked)

func asteroid_strike(player: Dictionary, enemy: Dictionary, rolls: Array = []) -> String:
	var outcomes: Array[String] = []
	var ships: Array[Dictionary] = [player, enemy]
	for index in range(2):
		var roll: float = rng.randf() if rolls.is_empty() else float(rolls[index])
		var hit: bool = roll < ASTEROID_CHANCE
		if hit:
			shielded_hit(ships[index], ASTEROID_DAMAGE)
		outcomes.append(("YOU" if index == 0 else "ENEMY") + (" HIT" if hit else " MISSED"))
	return "ASTEROID SHOWER · " + " / ".join(outcomes)


# Return presentation data for the active matching-family storm; never apply a real combat action here.
func preview(card: Resource) -> Resource:
	if not affects_card(card):
		return card
	var shown = card.duplicate(true)
	shown.set_meta("inspection_base", card.get_meta("inspection_base", card))
	shown.effects = _scaled(card.effects, ion_factor)
	shown.description = "%s ×%s · %s" % [STORMS[kind].short, str(ion_factor), card.describe_effects(shown.effects)]
	if card.play_again:
		shown.description += "; play again"
	return shown
