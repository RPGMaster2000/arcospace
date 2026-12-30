extends RefCounted
## Owned exclusively by the builder, then the worker, then the builder again.
## No scene, model, renderer or shared RNG. LiteTerrain's sampler is created
## offline, never attached to a tree, and freed before yielding the result.
const Sampler = preload("res://third_party/liteterrain/terrain_gen.gd")
const Biomes = preload("res://third_party/liteterrain/terrain_biomes.gd")
const HALF := 84.0
const SIDE := 169
const STEP := 1.0
const TERRACE_INNER := 4.8
const TERRACE_OUTER := 10.8
var samples: Array[PackedVector3Array] = []
const SEGMENTS_PER_BLOCK := 6
var _road_bounds: Array[PackedVector4Array] = []
var _road_points: Array[PackedVector2Array] = []
var _road_envelopes: Array[Vector4] = []

var terrain_profile: int
var theme_id: int
var phase: float
var foundations: Array[Dictionary]
var landscape: Dictionary
var clumps := FastNoiseLite.new()
var detail := FastNoiseLite.new()
var height_grid := PackedFloat32Array()
var arrays := []

func sampler(field_seed: int) -> LiteTerrainGen:
	var biomes := Biomes.new()
	biomes.desert_on = false
	biomes.salt_on = false
	biomes.mountains_on = false
	var gen := Sampler.new()
	gen.gen_seed = field_seed
	gen.apply_params({"scale": [54.0,68.0,43.0][terrain_profile], "power": 1.65, "amplitude": [16.0,12.0,21.0][terrain_profile], "mountains": 0.4, "canyon": false})
	gen.begin_sampling(biomes)
	return gen


func _raw_height(x: float, z: float, sampled: float) -> float:
	# A landscape exists before the routes. Three very different geological profiles.
	var wave := sin(x*.065+phase)
	var back_axis := -33.0 + 8.0*wave
	var front_axis := 34.0 + 6.0*sin(x*.047-phase)
	var relief := 0.0
	match terrain_profile:
		0: # Highland pass: dramatic back ridge and intermittent foothills.
			relief = exp(-pow((z-back_axis)/19.5,2.0))*(15.0+5.0*wave+3.0*cos(x*.17))
			relief += exp(-pow((z-front_axis)/18.0,2.0))*(7.0+2.5*sin(x*.075-phase))
		1: # Broad valley: wide rolling floor punctuated by two separate hills.
			relief = exp(-pow((x+17.0)/18.0,2.0)-pow((z+31.0)/16.0,2.0))*19.0
			relief += exp(-pow((x-30.0)/22.0,2.0)-pow((z-35.0)/21.0,2.0))*14.0
			relief += exp(-pow((z+43.0+5.0*wave)/25.0,2.0))*6.0
		2: # Broken uplands: isolated ridges run diagonally instead of parallel.
			var ridge := z + .34*x + 19.0 + 5.0*wave
			relief = exp(-pow(ridge/16.0,2.0))*(10.0+6.0*sin(x*.075+phase))
			relief += exp(-pow((x-22.0)/22.0,2.0)-pow((z-22.0)/15.0,2.0))*18.0
			relief += exp(-pow((x+35.0)/18.0,2.0)-pow((z-24.0)/19.0,2.0))*10.0
	relief*=float(landscape.relief)
	var crags := (1.0-absf(detail.get_noise_2d(x*1.7,z*1.7)))*relief*.18*float(landscape.rough)
	var meteor_basin:=0.0
	if theme_id==4:
		var crater:=Vector2(x-23.0+sin(phase)*8.0,z+24.0).length()
		meteor_basin=-7.0*exp(-pow(crater/11.0,2.0))+4.2*exp(-pow((crater-17.0)/4.3,2.0))
	return -3.2 + sampled*.53 + relief + crags + detail.get_noise_2d(x,z)*1.1 + meteor_basin


func _outer_geology(x: float, z: float) -> float:
	# This is applied only when building the visible heightfield, after the
	# routes have been planned against _raw_height. It cannot change a lane,
	# checkpoint, or the random stream used to construct either one.
	# The warped axes keep the two sides from becoming mirror images.
	var u := x + 7.0 * sin(z * .035 + phase)
	var v := z + 6.0 * sin(x * .042 - phase * .7)
	var grain := detail.get_noise_2d(x * .65 + 31.0, z * .65 - 17.0)
	var feature := 0.0
	match theme_id:
		0: # Glacial shoulders, with a broad, scoured trough.
			feature = 7.0 * exp(-pow((v + 37.0 + .18 * u) / 15.0, 2.0))
			feature -= 3.0 * exp(-pow((v - 39.0 + .12 * u) / 12.0, 2.0))
		1: # Broken sedimentary benches and an eroded side canyon.
			var band := v + .22 * u + grain * 3.0
			feature = 5.0 * smoothstep(29.0, 38.0, absf(band))
			feature += 3.0 * smoothstep(44.0, 54.0, absf(band))
			feature -= 4.0 * exp(-pow((u + 22.0 + 8.0 * sin(v * .045 + phase)) / 9.0, 2.0))
		2: # Fractured volcanic ridges and a low ash basin.
			var fissure := absf(sin(u * .055 + v * .032 + phase + grain * .45))
			feature = 7.0 * pow(1.0 - fissure, 3.0) - 2.5
		3: # Soft, asymmetric foothills around the temperate valley.
			feature = 6.5 * exp(-pow((u + 27.0) / 24.0, 2.0) - pow((v + 36.0) / 18.0, 2.0))
			feature += 4.5 * exp(-pow((u - 35.0) / 20.0, 2.0) - pow((v - 38.0) / 20.0, 2.0))
		4: # Overlapping impact scars on the airless plain.
			var crater := Vector2(u + 30.0 + 8.0 * sin(phase), v - 38.0).length()
			feature = -5.0 * exp(-pow(crater / 12.0, 2.0)) + 3.5 * exp(-pow((crater - 17.0) / 4.5, 2.0))
		5: # Tilted, wind-cut alien strata.
			var strata := v + .38 * u + 5.0 * sin(u * .055 + phase)
			feature = 6.0 * exp(-pow((strata + 36.0) / 9.0, 2.0))
			feature += 4.0 * exp(-pow((strata - 39.0) / 13.0, 2.0))
	return feature


func _landform_weight(x: float, z: float) -> float:
	# Preserve the combat shelves around the actual curved routes.  Outside
	# them, landforms can reach into the camera framing rather than being
	# restricted to a fixed strip at the edge of the map.
	return _landform_weight_from_roads(_nearby_roads(x, z))


func _landform_weight_from_roads(nearest: Array[Vector2]) -> float:
	var gap := 20.0
	for item in nearest: gap = minf(gap, item.x)
	return smoothstep(8.0, 20.0, gap)


func _nearby_roads(x: float, z: float) -> Array[Vector2]:
	var nearest: Array[Vector2] = []
	for lane in samples.size():
		var box := _road_envelopes[lane]
		# The route is contained by this box. A point outside its padded
		# extent cannot contribute to either a shelf or a landform fade.
		if x < box.x - 20.0 or x > box.z + 20.0 or z < box.y - 20.0 or z > box.w + 20.0:
			nearest.append(Vector2(20.0, 0.0))
		else:
			nearest.append(_route_nearest(x, z, lane, 20.0))
	return nearest


# Index the final graded polylines once. Even a steep bend is contained by
# its block's endpoint bounds. Keep the original search window and tie order.
func _index_roads() -> void:
	_road_bounds.clear()
	_road_points.clear()
	_road_envelopes.clear()
	for lane in samples:
		var points := PackedVector2Array()
		var envelope_low := Vector2(INF, INF)
		var envelope_high := -envelope_low
		for p in lane:
			var point := Vector2(p.x, p.z)
			points.append(point)
			envelope_low = envelope_low.min(point)
			envelope_high = envelope_high.max(point)
		_road_envelopes.append(Vector4(envelope_low.x, envelope_low.y, envelope_high.x, envelope_high.y))
		var bounds := PackedVector4Array()
		for start in range(0, points.size() - 1, SEGMENTS_PER_BLOCK):
			var low := points[start]
			var high := low
			for i in range(start + 1, mini(start + SEGMENTS_PER_BLOCK + 1, points.size())):
				low = low.min(points[i])
				high = high.max(points[i])
			bounds.append(Vector4(low.x, low.y, high.x, high.y))
		_road_points.append(points)
		_road_bounds.append(bounds)


func _route_nearest(x: float, z: float, lane: int, limit := INF) -> Vector2:
	var p := samples[lane]
	var points := _road_points[lane]
	var bounds := _road_bounds[lane]
	var lo := 0
	var hi := p.size() - 1
	while hi - lo > 1:
		var mid := (hi + lo) >> 1
		if p[mid].x < x: lo = mid
		else: hi = mid
	var at := Vector2(x, z)
	var best := Vector2(limit, 0)
	var first := maxi(0, lo - 22)
	var end := mini(p.size() - 1, hi + 22)
	# A point in the window gives an upper bound before the first projection.
	# Pad for float32 lerp rounding and keep ties in the original order.
	var bound := minf(limit, at.distance_to(points[lo])) + 0.0001
	@warning_ignore("integer_division")
	for block in range(first / SEGMENTS_PER_BLOCK, (end - 1) / SEGMENTS_PER_BLOCK + 1):
		var box := bounds[block]
		if at.x < box.x - bound or at.x > box.z + bound or at.y < box.y - bound or at.y > box.w + bound:
			continue
		var start := block * SEGMENTS_PER_BLOCK
		for j in range(maxi(start, first), mini(start + SEGMENTS_PER_BLOCK, end)):
			var a := points[j]
			var b := points[j + 1]
			var seg := b - a
			var t := clampf((at - a).dot(seg) / maxf(seg.length_squared(), .0001), 0, 1)
			var gap := at.distance_to(a.lerp(b, t))
			if gap < best.x:
				best = Vector2(gap, lerpf(p[j].y, p[j + 1].y, t) - .12)
				bound = gap + 0.0001
	return best


func _sculpt(x:float,z:float,h:float,row: Array[Dictionary],nearest_roads: Array[Vector2]) -> Vector2:
	# Keep the exact road corridor; extend its broad shelf laterally.
	# Near overlaps, blend adjacent shelves outside the core rather than
	# leaving narrow tall ridges or an abrupt nearest-lane seam.
	var weight:=0.0
	var weighted_goal:=0.0
	var total_weight:=0.0
	var road_distance:=INF
	var closest_grade:=h
	for lane in 3:
		# All road influence is zero beyond the widest possible shoulder.
		var nearest := nearest_roads[lane]
		if nearest.x >= TERRACE_OUTER: continue
		if nearest.x<road_distance:
			road_distance=nearest.x
			closest_grade=nearest.y
		var shoulder:=lerpf(8.7,TERRACE_OUTER,clampf(absf(h-nearest.y)/12.0,0.0,1.0))
		var blend:=1.0-smoothstep(TERRACE_INNER,shoulder,nearest.x)
		# Squared weight keeps the nearest terrace dominant.
		weighted_goal+=nearest.y*blend*blend
		total_weight+=blend*blend
		weight=maxf(weight,blend)
	var blended_grade:=weighted_goal/maxf(total_weight,.0001)
	var goal:=lerpf(closest_grade,blended_grade,smoothstep(3.0,TERRACE_INNER,road_distance))
	var graded:=lerpf(h,goal,weight)
	# Fully level inner support with a rounded broad shoulder. Blend
	# neighboring feather zones; a hard switch between heights makes spikes.
	var pad_weight:=0.0
	var pad_goal:=graded
	var summed_height:=0.0
	var summed_weight:=0.0
	for pad in row:
		var delta:=Vector3(x-pad.center.x,0,z-pad.center.z)
		var forward:Vector3=pad.forward
		var side:=forward.cross(Vector3.UP)
		var q:=Vector2(absf(delta.dot(forward)),absf(delta.dot(side)))-Vector2(pad.dim)*.5
		var gap:=q.max(Vector2.ZERO).length()+minf(maxf(q.x,q.y),0.0)
		var w:=1.0-smoothstep(1.25,4.25,gap)
		# Checkpoint terraces can share a shoulder with the engagement shelf.
		# Give the actual road grade priority there, even inside a pad core.
		if pad.get("protect_shelf", false):
			w *= smoothstep(4.0, 5.5, road_distance)
		var strength:=w*w*w*w
		summed_height+=float(pad.center.y)*strength
		summed_weight+=strength
		if w>pad_weight:
			pad_weight=w;pad_goal=pad.center.y
	var core:=1.0-smoothstep(1.55,3.25+detail.get_noise_2d(x*2.0,z*2.0)*.32,road_distance)
	# Exact pad cores take priority. Outside them use a continuous blend,
	# preserving the original natural ridges rather than creating raised lumps.
	var shared_goal:=lerpf(summed_height/maxf(summed_weight,.0001),pad_goal,smoothstep(.70,1.0,pad_weight))
	# Feather zones may overlap the engagement shelf, but the rigid core
	# must remain exact. Outside the core, fade the pad influence near lanes.
	var feather_protection:=lerpf(smoothstep(3.0,5.8,road_distance),1.0,smoothstep(.72,1.0,pad_weight))
	return Vector2(lerpf(graded,shared_goal,pad_weight*feather_protection*smoothstep(1.35,2.45,road_distance)),core)


func generate(field_seed: int) -> void:
	var gen := sampler(field_seed)
	var source := gen.sample_grid(-HALF,-HALF,SIDE,STEP)
	gen.free()
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	vertices.resize(SIDE*SIDE)
	normals.resize(SIDE*SIDE)
	colors.resize(SIDE*SIDE)
	height_grid.resize(SIDE*SIDE)
	indices.resize((SIDE - 1) * (SIDE - 1) * 6)
	for z in SIDE:
		# Half diagonal encloses every rotated footprint. The feather
		# reaches another 4.25 units, padded here for float32 rounding.
		var row: Array[Dictionary] = []
		for pad in foundations:
			if absf(float(z)*STEP-HALF-pad.center.z) <= Vector2(pad.dim).length()*.5 + 4.26:
				row.append(pad)
		for x in SIDE:
			var i := z*SIDE+x
			var wx := float(x)*STEP-HALF
			var wz := float(z)*STEP-HALF
			var nearest_roads := _nearby_roads(wx, wz)
			var h := _raw_height(wx,wz,source[i])
			var landform_weight := _landform_weight_from_roads(nearest_roads)
			if landform_weight > 0.0:
				h += _outer_geology(wx,wz) * landform_weight
			var land := Vector2(h,0)
			if absf(wz)<35 or not row.is_empty(): land = _sculpt(wx,wz,h,row,nearest_roads)
			height_grid[i] = land.x
			vertices[i] = Vector3(wx,land.x,wz)
			colors[i] = Color(.5+.5*clumps.get_noise_2d(wx,wz),.5+.5*detail.get_noise_2d(wx,wz),land.y,1)
			if x<SIDE-1 and z<SIDE-1:
				var base := (z * (SIDE - 1) + x) * 6
				indices[base] = i
				indices[base + 1] = i + 1
				indices[base + 2] = i + SIDE
				indices[base + 3] = i + 1
				indices[base + 4] = i + SIDE + 1
				indices[base + 5] = i + SIDE
	for z in SIDE:
		for x in SIDE:
			var dx := vertices[z*SIDE+mini(x+1,SIDE-1)]-vertices[z*SIDE+maxi(x-1,0)]
			var dz := vertices[mini(z+1,SIDE-1)*SIDE+x]-vertices[maxi(z-1,0)*SIDE+x]
			normals[z*SIDE+x] = dz.cross(dx).normalized()
			# Small geometric ambient occlusion for concave gullies and cut banks.
			var i:=z*SIDE+x
			var surround:float=(vertices[z*SIDE+maxi(0,x-1)].y+vertices[z*SIDE+mini(SIDE-1,x+1)].y+vertices[maxi(0,z-1)*SIDE+x].y+vertices[mini(SIDE-1,z+1)*SIDE+x].y)*.25
			var color:Color=colors[i]
			# Wider concavity response catches cliff feet as well as tiny creases.
			# A planar slope averages to its own height; it does not darken.
			var wide:float=(vertices[z*SIDE+maxi(0,x-3)].y+vertices[z*SIDE+mini(SIDE-1,x+3)].y+vertices[maxi(0,z-3)*SIDE+x].y+vertices[mini(SIDE-1,z+3)*SIDE+x].y)*.25
			var cavity:=clampf(maxf(0.0,surround-vertices[i].y)*.35+maxf(0.0,wide-vertices[i].y)*.12,0.0,.34)
			# Quiet navigable roads: do not introduce exaggerated dark stripes.
			color.a=1.0-cavity*(1.0-.65*color.b)
			colors[i]=color

	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices


func height_at(x:float,z:float) -> float:
	var p := Vector2((x+HALF)/STEP,(z+HALF)/STEP).clamp(Vector2.ZERO,Vector2.ONE*float(SIDE-1)-Vector2.ONE*.001)
	var a := Vector2i(p.floor())
	var t := p-Vector2(a)
	var idx := a.y*SIDE+a.x
	# The rendered mesh is triangulated, not bilinear. Match its two planes.
	if t.x+t.y<=1.0:
		return height_grid[idx]+t.x*(height_grid[idx+1]-height_grid[idx])+t.y*(height_grid[idx+SIDE]-height_grid[idx])
	return height_grid[idx+SIDE+1]+(1.0-t.x)*(height_grid[idx+SIDE]-height_grid[idx+SIDE+1])+(1.0-t.y)*(height_grid[idx+1]-height_grid[idx+SIDE+1])
