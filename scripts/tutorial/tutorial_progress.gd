extends RefCounted
## One optional, validated record for expedition-specific continuation.
const STEPS := [
	"welcome", "mission", "ship", "hostiles", "homeworld", "poi", "intercept", "briefing", "enter",
	"turns", "victory_hull", "victory_emp", "victory_systems", "protection", "materials", "energy",
	"crew", "hand", "battle", "rewards_salvage", "rewards_skills", "rewards_hull", "develop",
	"skill_open", "skill_region", "skill_node", "skill_buy", "skill_done", "archive", "upgrade",
	"upgrade_done", "ready", "free"
]


static func create(opening: bool) -> Dictionary:
	return {"step":"welcome" if opening else "free", "encounter":-1}


static func restore(data: Variant, encounter_count: int) -> Dictionary:
	if not data is Dictionary or data.get("step") not in STEPS: return {}
	var index: Variant = data.get("encounter")
	if not (index is int or index is float) or index != floor(index) or index < -1 or index >= encounter_count: return {}
	var restored := {"step":data.step, "encounter":int(index)}
	if data.get("receipt") is Dictionary:
		var rewards := {}
		for key in ["salvage", "skills", "hull"]:
			var value: Variant = data.receipt.get(key)
			if (value is int or value is float) and value == floor(value) and value >= 0 and value <= 1000000000:
				rewards[key] = int(value)
		if rewards.size() == 3: restored.receipt = rewards
	return restored
