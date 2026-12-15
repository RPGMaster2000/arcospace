extends RefCounted
## Motion defaults for the authored delivery styles. Each vector stores the
## anticipation share, launch displacement and beam release in seconds.
const LIGHT_RAIL := Vector3(0.20, 0.045, 0.00)
const HEAVY_RAIL := Vector3(0.38, 0.115, 0.00)
const DELIVERY := {
	"pulse": Vector3(0.18, 0.026, 0.00),
	"beam": Vector3(0.40, 0.030, 0.16),
	"phase": Vector3(0.32, 0.025, 0.10),
	"orb": Vector3(0.30, 0.055, 0.00),
	"guided": Vector3(0.24, 0.050, 0.00),
	"arc": Vector3(0.24, 0.018, 0.08),
	"pod": Vector3(0.15, 0.030, 0.00),
	"breach": Vector3(0.14, 0.024, 0.00),
}


static func profile(style: Resource, weapon_strength: int) -> Vector3:
	if style.delivery == "rail":
		if style.count > 1: return LIGHT_RAIL
		var weight := clampf((weapon_strength - 7) / 15.0, 0.0, 1.0)
		return LIGHT_RAIL.lerp(HEAVY_RAIL, weight)
	return DELIVERY.get(style.delivery, DELIVERY.pulse)


static func contact_front(progress: float) -> float:
	return lerpf(0.025, 1.0, smoothstep(0.0, 1.0, progress))
