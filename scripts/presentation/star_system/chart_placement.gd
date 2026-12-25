extends RefCounted
## Generation-time estimate of the authored, flat +X chart footprints.
## Never used to move labels or planets after a sector has been committed.
const Chart = preload("res://scripts/presentation/star_system/chart_labels.gd")
const Names = preload("res://scripts/presentation/star_system/astronomical_names.gd")
const Layout = preload("res://scripts/expedition/system_layout.gd")
const Invasion = preload("res://scripts/expedition/starfront_invasion.gd")
# The default pitched view foreshortens the ground in Z. Reserve additional
# depth for the model silhouette; not a promise of zero occlusion at every tilt.
const DEPTH_FACTOR := 1.65
const PAD := 0.30
const HALF_TURN_STEPS := 72
const ANGLE_STEPS := HALF_TURN_STEPS * 2
const SWEEPS := 4

var regular_size: Vector2
var home_size: Vector2
var regular_above: float
var home_above: float


func _init(system_name: String = "") -> void:
	var primary := Chart._celestial_face(0.55, 0)
	var secondary := Chart._celestial_face(0.15, 0)
	for home in [false, true]:
		var key := 0 if home else 1
		var title := "HOMEWORLD" if home else system_name.to_upper() + " III"
		var subtitle := "INTEGRITY 100%" if home else "TERRESTRIAL WORLD"
		var title_pixel := Chart.label_world_pixel_size(key)
		var subtitle_pixel := Chart.label_world_pixel_size(key, true)
		var width := maxf((primary.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,Chart.FONT_SIZE).x + Chart.NAME_OUTLINE * 2) * title_pixel,
			(secondary.get_string_size(subtitle,HORIZONTAL_ALIGNMENT_LEFT,-1,Chart.FONT_SIZE).x + Chart.STATUS_OUTLINE * 2) * subtitle_pixel)
		var above := (primary.get_height(Chart.FONT_SIZE) * 0.5 + Chart.NAME_OUTLINE) * title_pixel + PAD
		var below := maxf(above,1.37 * Chart.CELESTIAL_LABEL_SCALE + (secondary.get_height(Chart.FONT_SIZE) * 0.5 + Chart.STATUS_OUTLINE) * subtitle_pixel + PAD)
		if home:
			home_size = Vector2(width + PAD * 2, above + below)
			home_above = above
		else:
			regular_size = Vector2(width + PAD * 2, above + below)
			regular_above = above


func footprint(at: Vector3, radius: float, home := false, occupied := false) -> Dictionary:
	var center := Vector2(at.x, at.z)
	var gap := radius * (2.20 if occupied else 1.12) + 0.21
	var size := home_size if home else regular_size
	var label := Rect2(center + Vector2(gap - PAD, -(home_above if home else regular_above)), size)
	# Occupation ring is also a visible mark; reserve its full planar envelope.
	var spread := maxf(radius, radius * 1.63 if occupied else radius)
	var silhouette := Vector2(spread + PAD, maxf(radius * DEPTH_FACTOR, spread) + PAD)
	return {"center": center, "silhouette": silhouette, "label": label}


func for_planet(body: Dictionary, invasion: Dictionary) -> Dictionary:
	var post: Dictionary = invasion.get("planets",{}).get(str(body.encounter),{})
	return footprint(body.position, float(body.radius)*1.5, body.index == 0, not post.is_empty())


# Continuous penetration penalties discourage any overlap, not only complete
# occlusion. Elliptical envelopes avoid treating every empty corner as a body.
static func _body_conflict(label: Rect2, center: Vector2, axes: Vector2) -> float:
	var nearest := center.clamp(label.position, label.end)
	var penetration := maxf(0.0, 1.0 - ((nearest-center)/axes).length())
	return penetration * 12.0


func conflict(entry: Dictionary, others: Array, stellar: float) -> float:
	var label: Rect2 = entry.label
	var score := _body_conflict(label, Vector2.ZERO, Vector2(stellar,stellar * DEPTH_FACTOR))
	for other in others:
		score += _body_conflict(label, other.center, other.silhouette)
		score += _body_conflict(other.label, entry.center, entry.silhouette)
		score += label.intersection(other.label).get_area() * 3.0
	return score


func layout_conflict(planets: Array, invasion: Dictionary, stellar: float) -> float:
	var entries: Array = planets.map(func(body): return for_planet(body, invasion))
	var total := 0.0
	for i in entries.size():
		total += conflict(entries[i],entries.slice(0,i),stellar)
	return total


# Rephase only new authoritative orbits, before environmental regions,
# installations and invasion reserves are generated. Preserve radius, home,
# initial fleet and infrastructure; never weaken the existing legal clearance.
static func rephase(state: Resource) -> void:
	var fleet: RefCounted = state.defense
	var sizes := Layout.planetary_radii(state.encounters, fleet.geometry.get("planet_scales",{}))
	if sizes.is_empty(): return
	var chart := new(Names.system_name(state.seed_used,state.system_number))
	var indices := sizes.keys()
	indices.sort()
	var original: Dictionary = fleet.anchors.duplicate()
	var entries := {-1: chart.footprint(fleet.home, 2.7, true)}
	for index in indices:
		entries[index] = chart.footprint(fleet.anchors[index],float(sizes[index])/1.035,false,Invasion.suitable(state.encounters[index].poi))
	# Keep the seed's original composition when it is already clear. Resolve
	# crowded layouts by the smallest angular movement which improves them.
	for _sweep in SWEEPS:
		var changed := false
		for index in indices:
			var radius: float = sizes[index]
			var occupied_label := Invasion.suitable(state.encounters[index].poi)
			var others: Array = entries.values().filter(func(entry): return entry != entries[index])
			var current: Vector3 = fleet.anchors[index]
			var current_cost := chart.conflict(entries[index],others,fleet.stellar_clearance())
			if current_cost < 0.001: continue
			var initial: Vector3 = original[index]
			var initial_phase := atan2(initial.z,initial.x)
			var distance := initial.length()
			var best := current
			var best_cost := current_cost + _angular_cost(current, initial)
			for step in range(1, HALF_TURN_STEPS + 1):
				for side in [-1.0, 1.0]:
					var phase: float = initial_phase + side * TAU * float(step)/ANGLE_STEPS
					var at := Vector3(cos(phase),0.0,sin(phase))*distance
					if not _legal(state, index, at, radius, sizes): continue
					var candidate := chart.footprint(at,radius/1.035,false,occupied_label)
					var score := chart.conflict(candidate,others,fleet.stellar_clearance()) + _angular_cost(at, initial)
					if score + 0.00001 < best_cost:
						best_cost = score
						best = at
				# Further candidates have a greater angular penalty; zero
				# overlap at the nearest legal angle is the desired result.
				if best_cost <= float(step) * TAU / ANGLE_STEPS * 0.06 + 0.00001: break
			if not best.is_equal_approx(current):
				fleet.anchors[index] = best
				entries[index] = chart.footprint(best,radius/1.035,false,occupied_label)
				changed = true
		if not changed: break


static func _angular_cost(at: Vector3, initial: Vector3) -> float:
	return at.angle_to(initial) * 0.06


static func _legal(state: Resource, key: int, at: Vector3, radius: float, sizes: Dictionary) -> bool:
	var fleet: RefCounted = state.defense
	if not Layout.navigable(at,state.layout_expansion,radius + 0.25): return false
	if at.distance_to(fleet.home) < 8.0 or at.distance_to(fleet.start) < maxf(3.65,radius + 2.2): return false
	for index in fleet.anchors:
		if index == key: continue
		var minimum := maxf(3.65, radius + float(sizes.get(index,1.2)) + state.orbit_clearance)
		if at.distance_to(fleet.anchors[index]) < minimum: return false
	for unit in fleet.units:
		if unit.status != "reserve" and at.distance_to(unit.position) < maxf(3.65,radius + 2.2): return false
	return true
