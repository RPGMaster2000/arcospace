extends RefCounted
## Pure cosmetic, deterministic service-site coordinates for the chart and
## a future Planet Analysis view. No expedition RNG, saves or gameplay touched.

static func from_seed(seed_value: int, system_number: int, encounter: int, kind: String, gas_giant: bool) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d:%d:planet-site:%d:v1" % [seed_value, system_number, encounter])
	var longitude := rng.randf_range(0.0, TAU)
	# Solid sites favour the northern latitudes visible in the strategic
	# overview. Gas giants have an elevated orbital site instead.
	var y := rng.randf_range(0.38, 0.56) if gas_giant else rng.randf_range(0.78, 0.94)
	var horizontal := sqrt(1.0 - y * y)
	var direction := Vector3(cos(longitude) * horizontal, y, sin(longitude) * horizontal)
	return {"encounter": encounter, "kind": kind, "direction": direction,
		"radius_factor": 1.35 if gas_giant else 1.045, "orbital": gas_giant}


static func world_point(surface: Node3D, radius: float, site: Dictionary) -> Vector3:
	return surface.to_global(Vector3(site.direction) * radius * float(site.radius_factor))


static func facing_alpha(surface: Node3D, site: Dictionary, at: Vector3, eye: Vector3) -> float:
	# The inverse transpose follows the actual flattened gas-giant surface.
	var normal := (surface.global_basis.inverse().transposed() * Vector3(site.direction)).normalized()
	return smoothstep(0.12, 0.36, normal.dot((eye - at).normalized()))


# Strategic sites are fixed on the astronomical map, not the slowly
# rotating cosmetic surface. The real destination index stays unchanged.
static func map_point(body: Node3D, site: Dictionary) -> Vector3:
	return body.global_position + Vector3(site.direction) * float(body.get_meta("radius", 1.0)) * float(site.radius_factor)
