extends RefCounted
## SDR grading math. Neutral controls are identity; no overlay is added to the image.
const GROUPS := [
	["Primary", [
		["exposure", "Exposure · EV", -1.5, 1.5, 0.0],
		["contrast", "Contrast", 0.65, 1.55, 1.0],
		["pivot", "Contrast pivot", 0.12, 0.62, 0.42],
		["saturation", "Saturation", 0.0, 1.65, 1.0],
		["warmth", "Warmth", -1.0, 1.0, 0.0],
		["tint", "Green / magenta", -1.0, 1.0, 0.0],
		["toe", "Black point", -0.07, 0.12, 0.0],
		["shoulder", "Highlight roll-off", 0.0, 1.0, 0.0],
		["mix", "Grade amount", 0.0, 1.0, 1.0],
	]],
	["Shadows", [
		["lift", "Master lift", -0.14, 0.14, 0.0],
		["lift_r", "Red", -0.16, 0.16, 0.0],
		["lift_g", "Green", -0.16, 0.16, 0.0],
		["lift_b", "Blue", -0.16, 0.16, 0.0],
	]],
	["Midtones", [
		["gamma", "Master gamma", -0.45, 0.45, 0.0],
		["gamma_r", "Red", -0.35, 0.35, 0.0],
		["gamma_g", "Green", -0.35, 0.35, 0.0],
		["gamma_b", "Blue", -0.35, 0.35, 0.0],
	]],
	["Highlights", [
		["gain", "Master gain", -0.35, 0.35, 0.0],
		["gain_r", "Red", -0.30, 0.30, 0.0],
		["gain_g", "Green", -0.30, 0.30, 0.0],
		["gain_b", "Blue", -0.30, 0.30, 0.0],
	]],
	["Starfront sky", [
		["sky_exposure", "Nebula exposure · EV", -1.5, 1.0, 0.0],
		["sky_black", "Nebula black point", -0.10, 0.16, 0.0],
		["sky_peak", "Filament highlights", 0.45, 1.45, 1.0],
		["sky_stars", "Star intensity", 0.35, 1.60, 1.0],
		["sky_glow", "Cloud glow", 0.0, 1.80, 1.0],
		["sky_structure", "Cloud detail", 0.0, 2.0, 1.0],
		["sky_distance", "Distant color", 0.0, 2.0, 1.0],
		["sky_grain", "Star point size", 0.55, 1.35, 1.0],
	]],
]

static func sanitized(input: Variant = {}) -> Dictionary:
	var source: Dictionary = input if input is Dictionary else {}
	var result := {}
	for group in GROUPS:
		for spec in group[1]:
			var value: Variant = source.get(spec[0], spec[4])
			var number: float = float(value) if value is float or value is int else spec[4]
			result[spec[0]] = clampf(number, spec[2], spec[3]) if is_finite(number) else spec[4]
	return result

static func has_color_grade(grade: Dictionary) -> bool:
	if grade.mix <= 0.0: return false
	for i in range(4):
		for spec in GROUPS[i][1]:
			if spec[0] != "mix" and not is_equal_approx(grade[spec[0]], spec[4]): return true
	return false

static func channel(x: float, lift: float, gamma: float, gain: float, grade: Dictionary) -> float:
	var y := maxf(0.0, x * pow(2.0, grade.exposure))
	var toe: float = grade.toe
	y = maxf(0.0, (y - toe) / (1.0 - toe))
	# Contrast anchored at black. Unlike an additive S-curve, it never creates
	# a grey floor at positive levels unless the artist actually adds lift.
	var pivot: float = grade.pivot
	y = pivot * pow(y / pivot, grade.contrast)
	y += lift * pow(1.0 - minf(y, 1.0), 2.4)
	y = pow(maxf(y, 0.0), pow(2.0, -gamma))
	y *= 1.0 + gain * smoothstep(0.35, 1.0, y)
	var over := maxf(0.0, y - 0.62)
	y = lerpf(y, minf(y, 0.62) + over / (1.0 + over * 3.2), grade.shoulder)
	return lerpf(x, clampf(y, 0.0, 1.0), grade.mix)

static func lut(grade: Dictionary) -> ImageTexture:
	var image := Image.create_empty(1024, 1, false, Image.FORMAT_RGBAH)
	var warm: float = grade.warmth * 0.14
	var tint: float = grade.tint * 0.10
	for i in range(1024):
		# LUT hardware samples normalized UVs at texel centers.
		var x := (float(i) + 0.5) / 1024.0
		image.set_pixel(i, 0, Color(
			channel(x, grade.lift + grade.lift_r, grade.gamma + grade.gamma_r + warm + tint * 0.5, grade.gain + grade.gain_r, grade),
			channel(x, grade.lift + grade.lift_g, grade.gamma + grade.gamma_g - tint, grade.gain + grade.gain_g, grade),
			channel(x, grade.lift + grade.lift_b, grade.gamma + grade.gamma_b - warm + tint * 0.5, grade.gain + grade.gain_b, grade)
		))
	return ImageTexture.create_from_image(image)
