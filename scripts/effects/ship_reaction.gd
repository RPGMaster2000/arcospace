extends RefCounted
## Body-local translation and torque for an observed impulse. Positive damage
## is a resolved delta. Fire profiles supply their own presentation strength.
const SHIELD := &"shield"
const COLLAPSE := &"collapse"
const HULL := &"hull"
const RESPONSE := {
	SHIELD: Vector3(0.024, 0.009, 0.27),
	COLLAPSE: Vector3(0.048, 0.016, 0.36),
	HULL: Vector3(0.112, 0.038, 0.51),
}


static func response(kind: StringName, amount: int, mass: float) -> Vector3:
	var base: Vector3 = RESPONSE[kind]
	var strength := clampf(0.44 + sqrt(float(maxi(0, amount))) * 0.20, 0.55, 1.4)
	return Vector3(base.x * strength / mass, base.y * strength / mass, base.z * sqrt(mass))


static func envelope(progress: float, rise: float) -> float:
	# A single push followed by damped recovery. No oscillation past the rest pose.
	return smoothstep(0.0, rise, progress) * (1.0 - smoothstep(rise, 1.0, progress))
