extends Node3D
## Presentation-only seeded terrain experiment. Never reads or mutates a combat model.
const Sampler = preload("res://third_party/liteterrain/terrain_gen.gd")
const Biomes = preload("res://third_party/liteterrain/terrain_biomes.gd")
const ScatterRandom = preload("res://addons/proton_scatter/src/modifiers/create_inside_random.gd")
const ScatterDomain = preload("res://addons/proton_scatter/src/common/domain.gd")
const ScatterList = preload("res://addons/proton_scatter/src/common/transform_list.gd")
const TerrainShader = preload("res://scripts/prototypes/planetary_valley_terrain.gdshader")
const Themes = preload("res://scripts/prototypes/planetary_valley_themes.gd")
const Grounding = preload("res://scripts/prototypes/planetary_valley_grounding.gd")
const Copper = preload("res://scripts/prototypes/planetary_canyon_routes.gd")
const SurfaceFit = preload("res://scripts/prototypes/planetary_valley_surface.gd")
const AssetScatter = preload("res://scripts/prototypes/planetary_valley_asset_scatter.gd")
const ValleyQuality = preload("res://scripts/prototypes/planetary_valley_quality.gd")
const AssetRoot := "res://third_party/valley_polyhaven/"
const HALF := 84.0
const SIDE := 169
const STEP := 1.0
const ROAD_WIDTH := 4.4
# Combat approaches stay low and gently graded; surrounding relief is unrestricted.
const ROAD_MIN_Y := -2.0
const ROAD_MAX_Y := 5.5
const ROAD_MAX_GRADE := .18
# Usable foreground around the roads, not a second gameplay surface.
const TERRACE_INNER := 4.8
const TERRACE_OUTER := 10.8
const SCATTER_CLEARANCE := 6.7
const TALL_SCATTER_CLEARANCE := 9.0
const PADS := [0.28, 0.57, 0.88]
const PATH_COLOURS := [Color("c4bb9b"), Color("dbe0de"), Color("adae8d")]
var curves: Array[Curve3D] = []
var road_mats: Array[StandardMaterial3D] = []
var pads: Array[Vector3] = []
var foundations:Array[Dictionary]=[]
var terminal_foundations:Array[Dictionary]=[]
var roadside_plans:Array[Dictionary]=[]
var road_meshes:Array[MeshInstance3D]=[]
var samples: Array[PackedVector3Array] = []
const SEGMENTS_PER_BLOCK := 6
var _road_bounds: Array[PackedVector4Array] = []
var _road_points: Array[PackedVector2Array] = []
var visual_curves: Array[Curve3D] = []
var terminal_points: Array[Vector3] = []
var shared_terminal := false
var terrain_profile := 0
var road_segments := 0
var max_route_earthwork := 0.0
var landscape:Dictionary={}
var theme_id:=3
var height_grid := PackedFloat32Array()
var seed_value := 42
var gen: LiteTerrainGen
var clumps := FastNoiseLite.new()
var detail := FastNoiseLite.new()
var phase := 0.0
var road_manager: RoadManager
var tree_count := 0
var rock_count := 0


func build(field_seed:int,theme:=3) -> void:
	seed_value=field_seed
	theme_id=clampi(theme,0,5)
	landscape=Themes.profile(theme_id)
	var rng := RandomNumberGenerator.new()
	rng.seed = field_seed
	phase = rng.randf_range(-PI, PI)
	terrain_profile = posmod(field_seed,3)
	shared_terminal = posmod(field_seed,2)==0
	clumps.seed = field_seed + 391
	clumps.frequency = 0.07
	detail.seed = field_seed + 1957
	detail.frequency = 0.12
	var biomes := Biomes.new()
	biomes.desert_on = false
	biomes.salt_on = false
	biomes.mountains_on = false
	gen = Sampler.new()
	gen.gen_seed = field_seed
	gen.apply_params({"scale": [54.0,68.0,43.0][terrain_profile], "power": 1.65, "amplitude": [16.0,12.0,21.0][terrain_profile], "mountains": 0.4, "canyon": false})
	gen.begin_sampling(biomes)
	_make_routes(rng)
	_plan_foundations()
	_index_roads()
	_plan_roadside_foundations()
	_make_terrain()
	gen.free()
	gen = null
	_make_road(visual_curves[1])
	_make_footpaths()
	preload("res://scripts/prototypes/planetary_valley_bases.gd").build(self, terminal_foundations, shared_terminal)
	_scatter(rng)
	_blend_foundation_edges()
	preload("res://scripts/prototypes/planetary_valley_geology.gd").build(self)
	print("VALLEY seed=", field_seed, " lanes=", curves.map(func(c): return snappedf(c.get_baked_length(),0.01)),
		" trees=",tree_count," rocks=",rock_count," theme=",theme_id," profile=",terrain_profile," shared=",shared_terminal," visual=",visual_curves.map(func(c):return snappedf(c.get_baked_length(),.01)))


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


func _natural(x:float,z:float) -> float:
	return _raw_height(x,z,gen.height_at(x,z))


func _curve(points:Array[Vector3]) -> Curve3D:
	var curve := Curve3D.new()
	curve.bake_interval=.32
	for i in points.size():
		var a:=points[maxi(i-1,0)]
		var b:=points[mini(i+1,points.size()-1)]
		var tangent:Vector3=(b-a)*.16
		# Keep x monotone for fast local terrain sampling.
		tangent.x=minf(tangent.x, .38*minf(points[i].x-a.x if i>0 else b.x-points[i].x,b.x-points[i].x if i<points.size()-1 else points[i].x-a.x))
		# Horizontal height handles avoid over/undershoot between graded samples.
		tangent.y=0.0
		curve.add_point(points[i],-tangent,tangent)
	return curve


func _follow_land(x:float,guide:float,prior:Vector3,low:float,high:float,has_prior:bool) -> Vector3:
	# Search locally along the natural contour before grading. Large terrain
	# cuts are penalized; paved roads, track and footpath remain independent.
	var best := Vector3(x,_natural(x,guide)+.12,guide)
	var best_cost := INF
	for shift in [-3.6,-2.4,-1.2,0.0,1.2,2.4,3.6]:
		var z:=clampf(guide+float(shift),low,high)
		var y:=_natural(x,z)+.12
		var cost:=absf(float(shift))*.56 + absf(_natural(x,z+1.3)-_natural(x,z-1.3))*.75
		cost+=absf(y-clampf(y,ROAD_MIN_Y,ROAD_MAX_Y))*.8
		if has_prior:
			cost+=absf(y-prior.y)*1.65+absf(z-prior.z)*.22
		if cost<best_cost:
			best_cost=cost
			best=Vector3(x,y,z)
	best.y=clampf(best.y,ROAD_MIN_Y,ROAD_MAX_Y)
	if has_prior:
		var dx:=absf(x-prior.x)
		best.y=clampf(best.y,prior.y-dx*ROAD_MAX_GRADE,prior.y+dx*ROAD_MAX_GRADE)
	return best


func _limit_route_grade(points: Array[Vector3]) -> void:
	# Work back from the terminal to respect a shared foundation exactly.
	# The same pass on access and combat paths keeps their overlap identical.
	if points.is_empty(): return
	points[-1].y=clampf(points[-1].y,ROAD_MIN_Y,ROAD_MAX_Y)
	for i in range(points.size()-2,-1,-1):
		var next:=points[i+1]
		var max_rise:=absf(next.x-points[i].x)*ROAD_MAX_GRADE
		points[i].y=clampf(clampf(points[i].y,ROAD_MIN_Y,ROAD_MAX_Y),next.y-max_rise,next.y+max_rise)


func _make_routes(rng: RandomNumberGenerator) -> void:
	var spacing:=rng.randf_range(11.0,16.0)
	var offset:=rng.randf_range(-2.2,2.2)
	var z_guides:=[-spacing+offset,offset,spacing+offset]
	var shared_x:=rng.randf_range(24.0,36.0)
	for lane in 3:
		var points:Array[Vector3]=[]
		var start_x:=rng.randf_range(-34.0,-20.0)
		var end_x:=rng.randf_range(17.0,40.0)
		if end_x-start_x<43.0: end_x=start_x+43.0
		if shared_terminal and lane<2: end_x=shared_x+float(lane)*1.8
		var base_z:float=z_guides[lane]
		var start_z:=base_z+rng.randf_range(-1.6,1.6)
		var end_z:=base_z+rng.randf_range(-2.8,2.8)
		if shared_terminal and lane<2:
			end_z=offset+(-9.2 if lane==0 else -.8)
		var amplitude:=rng.randf_range(1.7,3.6)
		var turns:=rng.randf_range(.62,1.40)
		var count:=maxi(9,ceili((end_x-start_x)/4.8)+1)
		var original:Array[Vector3]=[]
		for i in count:
			var t:=float(i)/float(count-1)
			var x:=lerpf(start_x,end_x,t)
			var guide:=lerpf(start_z,end_z,t)+sin(t*TAU*turns+phase+float(lane)*.8)*amplitude*sin(PI*t)
			var low:=base_z-spacing*.37
			var high:=base_z+spacing*.37
			if shared_terminal and lane<2 and t>.72:
				low=minf(low,end_z-1.1)
				high=maxf(high,end_z+1.1)
			var p:=_follow_land(x,clampf(guide,low,high),points[-1] if not points.is_empty() else Vector3.ZERO,low,high,not points.is_empty())
			if i==count-1:
				p.z=end_z
				p.y=clampf(_natural(x,end_z)+.12,ROAD_MIN_Y,ROAD_MAX_Y)
			points.append(p)
		# Smooth tiny bumps without leveling a hillside.
		for i in points.size():
			original.append(points[i])
		for i in range(1,points.size()-1):
			points[i].y=lerpf(original[i].y,(original[i-1].y+original[i+1].y)*.5,.30)
		_limit_route_grade(points)
		var curve:=_curve(points)
		curves.append(curve)
		terminal_points.append(points[-1])
		# Extend only the visual infrastructure beyond the playable landing line.
		var extended:Array[Vector3]=[]
		var entry_x:=-82.0 + float(lane)*.8
		var entry_z:=base_z+rng.randf_range(-3.2,3.2)
		var prefix_count:=maxi(7,ceili((points[0].x-entry_x)/5.5))
		for k in prefix_count:
			var t:=float(k)/float(prefix_count)
			var x:=lerpf(entry_x,points[0].x,t)
			var guide:=lerpf(entry_z,points[0].z,t)+sin(t*TAU+phase+lane)*2.1*sin(PI*t)
			var p:=_follow_land(x,guide,extended[-1] if not extended.is_empty() else Vector3.ZERO,base_z-spacing*.40,base_z+spacing*.40,not extended.is_empty())
			extended.append(p)
		extended.append_array(points)
		_limit_route_grade(extended)
		var visual:=_curve(extended)
		visual_curves.append(visual)
		samples.append(visual.get_baked_points())

func _horizontal(curve:Curve3D,d:float)->Vector3:
	var t:=curve.sample_baked(minf(curve.get_baked_length(),d+.45))-curve.sample_baked(maxf(0,d-.45))
	t.y=0
	return t.normalized()

func _foundation(at:Vector3,dim:Vector2,forward:Vector3)->Dictionary:
	var f:Dictionary={"center":at,"dim":dim,"forward":forward,"yaw":atan2(-forward.z,forward.x)}
	foundations.append(f)
	return f

func _plan_foundations()->void:
	# Solve full, oriented construction footprints before the terrain mesh exists.
	# Independent roads end at the front edge; the shared campus has two gates.
	if shared_terminal:
		var mid:=terminal_points[0].lerp(terminal_points[1],.5)
		var side:=terminal_points[1]-terminal_points[0];side.y=0;side=side.normalized()
		var direction:=Vector3(side.z,0,-side.x)
		var center:=mid+direction*5.25
		center.y=mid.y-.12
		terminal_foundations.append(_foundation(center,Vector2(10.3,12.4),direction))
	for lane in range(2 if shared_terminal else 0,3):
		var dim:=Vector2(8.7,6.6) if lane==1 else Vector2(7.5,5.1)
		var d:=_horizontal(curves[lane],curves[lane].get_baked_length())
		var center:=terminal_points[lane]+d*(dim.x*.5+.1)
		center.y=terminal_points[lane].y-.12
		terminal_foundations.append(_foundation(center,dim,d))
	# Approach planes meet the graded footprints rather than flying over a deck.
	for lane in 3:
		var target:Dictionary=terminal_foundations[0] if shared_terminal and lane<2 else terminal_foundations[1 if shared_terminal else lane]
		for curve in [curves[lane],visual_curves[lane]]:
			var pts:Array[Vector3]=[]
			var end:Vector3=curve.get_point_position(curve.point_count-1)
			for i in curve.point_count:
				var p:Vector3=curve.get_point_position(i)
				p.y=lerpf(p.y,float(target.center.y)+.12,1.0-smoothstep(0.0,11.0,end.x-p.x))
				pts.append(p)
			_limit_route_grade(pts)
			var replacement:=_curve(pts)
			if curve==curves[lane]:curves[lane]=replacement
			else:visual_curves[lane]=replacement
		terminal_points[lane]=curves[lane].sample_baked(curves[lane].get_baked_length())
		samples[lane]=visual_curves[lane].get_baked_points()
		var route:=curves[lane]
		for fraction in PADS:
			var d:float=route.get_baked_length()*fraction
			var at:=route.sample_baked(d)
			var forward:=_horizontal(route,d)
			var center:=at+forward.cross(Vector3.UP)*(-5.0 if lane<2 else 5.0)
			center.y=at.y-.12
			pads.append(center)
			_foundation(center,Vector2(6.7,4.6),forward)


# Use the actual imported footprint for each incidental road installation,
# before sampling the terrain. The battlefield later uses these same plans.
func _plan_roadside_foundations()->void:
	for lane in 3:
		var route:=curves[lane]
		for fraction in [.18,.47,.77]:
			var d:float=route.get_baked_length()*fraction
			var point:=route.sample_baked(d)
			var forward:=_horizontal(route,d)
			var side:=forward.cross(Vector3.UP)
			var grade:=point.y-.12
			if lane==1 and fraction==.47:
				var arch:=Copper.ARCH.instantiate() as Node3D
				arch.scale=Vector3(1.35,.72,1.05)
				var width:=Grounding.bounds(arch).size.x
				arch.free()
				var yaw:=atan2(forward.x,forward.z)
				var across:=Basis(Vector3.UP,yaw).x
				var feet:Array[Vector3]=[]
				for sign_value in [-1,1]:
					var foot:=point+across*(width*.43*float(sign_value))
					foot.y=grade
					feet.append(foot)
					_foundation(foot,Vector2(.65,.85),across)
				roadside_plans.append({"arch":true,"position":point,"yaw":yaw,"feet":feet})
			else:
				var source:PackedScene=Copper.PIPES if lane==0 else Copper.WALL
				var asset:=source.instantiate() as Node3D
				asset.scale=Vector3(.75,.65,.85)
				var bounds:=Grounding.bounds(asset)
				asset.free()
				var extent:=Vector2(bounds.size.x+.22,bounds.size.z+.22)
				var plan:=_roadside_site(route,d,lane,extent,bounds.get_center())
				if not plan.is_empty():_foundation(plan.center,extent,plan.forward)
				roadside_plans.append(plan if not plan.is_empty() else {"skip":true,"arch":false})

# Search a small deterministic vicinity for a real supportable footprint.
# Decoration has no gameplay bearing: an unsuitable prop may be omitted,
# never forced onto a road or another structure's differently graded pad.
func _roadside_site(route:Curve3D,d:float,lane:int,extent:Vector2,offset:Vector3)->Dictionary:
	var preferred:=1.0 if lane==2 else -1.0
	var clearance:=maxf(3.1,ROAD_WIDTH*.5+.7+extent.y*.5)
	for shift in [0.0,-2.0,2.0,-4.0,4.0]:
		var at_d:=clampf(d+shift,2.0,route.get_baked_length()-2.0)
		var at:=route.sample_baked(at_d)
		var forward:=_horizontal(route,at_d)
		var side:=forward.cross(Vector3.UP)
		var yaw:=atan2(-forward.z,forward.x)
		for sign_value in [preferred,-preferred]:
			for extra in [0.0,1.3,2.6,3.9]:
				var base:=at+side*(clearance+float(extra))*float(sign_value)
				base.y=at.y-.12
				var center:=base+Basis(Vector3.UP,yaw)*Vector3(offset.x,0,offset.z)
				if _foundation_fits(center,extent,forward):
					return {"arch":false,"position":base,"yaw":yaw,"center":center,"extent":extent,"forward":forward}
	return {}

func _foundation_fits(center:Vector3,extent:Vector2,forward:Vector3)->bool:
	var side:=forward.cross(Vector3.UP)
	# Check the actual footprint and one cell of margin so interpolation at
	# rotated corners cannot drag its grade into the roadway.
	for x in [-.5,0.0,.5]:
		for z in [-.5,0.0,.5]:
			var p:=center+forward*float(x)*(extent.x+.9)+side*float(z)*(extent.y+.9)
			if _road_gap(p.x,p.z)<2.7:return false
	for pad in foundations:
		var other_forward:Vector3=pad.forward
		var other_side:=other_forward.cross(Vector3.UP)
		var delta:=center-Vector3(pad.center)
		var separated:=false
		for axis in [forward,side,other_forward,other_side]:
			var limit:float=(absf(axis.dot(forward))*extent.x+absf(axis.dot(side))*extent.y+absf(axis.dot(other_forward))*float(pad.dim.x)+absf(axis.dot(other_side))*float(pad.dim.y))*.5+1.25
			if absf(axis.dot(delta))>limit:separated=true;break
		if not separated:return false
	return true


# Index the final graded polylines once. Even a steep bend is contained by
# its block's endpoint bounds. Keep the original search window and tie order.
func _index_roads() -> void:
	_road_bounds.clear()
	_road_points.clear()
	for lane in samples:
		var points := PackedVector2Array()
		for p in lane:
			points.append(Vector2(p.x, p.z))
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


func _road_gap(x:float,z:float) -> float:
	var gap := INF
	for lane in 3: gap = minf(gap,_route_nearest(x,z,lane,gap).x)
	return gap


func _sculpt(x:float,z:float,h:float) -> Vector2:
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
		var nearest := _route_nearest(x, z, lane, TERRACE_OUTER)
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
	for pad in foundations:
		var delta:=Vector3(x-pad.center.x,0,z-pad.center.z)
		var forward:Vector3=pad.forward
		var side:=forward.cross(Vector3.UP)
		var q:=Vector2(absf(delta.dot(forward)),absf(delta.dot(side)))-Vector2(pad.dim)*.5
		var gap:=q.max(Vector2.ZERO).length()+minf(maxf(q.x,q.y),0.0)
		var w:=1.0-smoothstep(1.25,4.25,gap)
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


func _make_terrain() -> void:
	var source := gen.sample_grid(-HALF,-HALF,SIDE,STEP)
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
		for x in SIDE:
			var i := z*SIDE+x
			var wx := float(x)*STEP-HALF
			var wz := float(z)*STEP-HALF
			var h := _raw_height(wx,wz,source[i])
			var land := Vector2(h,0)
			if absf(wz)<35: land = _sculpt(wx,wz,h)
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

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var surface := ArrayMesh.new()
	surface.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var node := MeshInstance3D.new()
	node.name = "SculptedLiteTerrain"
	node.mesh = surface
	var mat := ShaderMaterial.new()
	mat.shader = TerrainShader
	mat.set_shader_parameter("grass_texture",Themes.texture_for(landscape,"ground"))
	mat.set_shader_parameter("rock_texture",Themes.texture_for(landscape,"rock"))
	mat.set_shader_parameter("rock_original_color",.86 if theme_id==1 else .10)
	mat.set_shader_parameter("trail_texture",Themes.texture_for(landscape,"trail"))
	for pair in [["grass_normal","ground"],["rock_normal","rock"],["trail_normal","trail"]]:
		mat.set_shader_parameter(pair[0],Themes.normal_for(landscape,pair[1]))
	for key in ["ground_low","ground_high","rock_low","rock_high","trail_tint","normal_strength","ground_roughness","rock_roughness","trail_roughness","surface_scale","frost_specular"]:
		mat.set_shader_parameter(key,landscape[key])
	node.material_override = mat
	add_child(node)


func height_at(x:float,z:float) -> float:
	var p := Vector2((x+HALF)/STEP,(z+HALF)/STEP).clamp(Vector2.ZERO,Vector2.ONE*float(SIDE-1)-Vector2.ONE*.001)
	var a := Vector2i(p.floor())
	var t := p-Vector2(a)
	var idx := a.y*SIDE+a.x
	# The rendered mesh is triangulated, not bilinear. Match its two planes.
	if t.x+t.y<=1.0:
		return height_grid[idx]+t.x*(height_grid[idx+1]-height_grid[idx])+t.y*(height_grid[idx+SIDE]-height_grid[idx])
	return height_grid[idx+SIDE+1]+(1.0-t.x)*(height_grid[idx+SIDE]-height_grid[idx+SIDE+1])+(1.0-t.y)*(height_grid[idx+1]-height_grid[idx+SIDE+1])


func _make_road(curve: Curve3D) -> void:
	# TheDuckCow Road Generator, runtime RoadPoints and RoadContainer.
	road_manager = RoadManager.new()
	road_manager.name = "RoadGenerator"
	road_manager.auto_refresh = false
	add_child(road_manager)
	var container := RoadContainer.new()
	container.name = "ValleyRoad"
	container.generate_ai_lanes = false
	container.density = .45
	var asphalt := (load("res://addons/road-generator/resources/road_texture.material") as StandardMaterial3D).duplicate() as StandardMaterial3D
	asphalt.albedo_texture = load("res://addons/road-generator/resources/road_texture@4x.png")
	asphalt.albedo_color = PATH_COLOURS[1]
	asphalt.roughness = .88
	asphalt.normal_enabled=true
	asphalt.normal_texture=Themes.normal_for(landscape,"trail")
	asphalt.normal_scale=.14
	container.material_resource = asphalt
	add_child_to_road(container)
	var nodes: Array[RoadPoint] = []
	var length := curve.get_baked_length()
	var segments:=ceili(length/4.0)
	for i in range(segments+1):
		var d := length*float(i)/float(segments)
		var point := curve.sample_baked(d)
		var tangent := (curve.sample_baked(minf(length,d+.25))-curve.sample_baked(maxf(0,d-.25))).normalized()
		var rp := RoadPoint.new()
		rp.name = "Road_%02d" % i
		rp.traffic_dir = [RoadPoint.LaneDir.REVERSE,RoadPoint.LaneDir.FORWARD]
		rp.lane_width = 1.70
		rp.shoulder_width_l = .45
		rp.shoulder_width_r = .45
		rp.gutter_profile = Vector2(.08,-.06)
		rp.prior_mag = length/float(segments)*.32
		rp.next_mag = rp.prior_mag
		rp.transform = Transform3D(Basis.looking_at(-tangent,Vector3.UP),point+Vector3.UP*.055)
		container.add_child(rp)
		nodes.append(rp)
		if i>0: nodes[i-1].connect_roadpoint(RoadPoint.PointInit.NEXT,rp,RoadPoint.PointInit.PRIOR)
	container.rebuild_segments(true)
	road_segments=container.get_segments().size()
	for segment in container.get_segments():
		if is_instance_valid(segment.road_mesh):
			SurfaceFit.conform(self,segment.road_mesh)
			road_meshes.append(segment.road_mesh)
	print("ROAD points ",nodes.size()," segments ",road_segments)
	road_mats.resize(3)
	road_mats[1] = asphalt


func add_child_to_road(container: RoadContainer) -> void:
	road_manager.add_child(container)
	container._auto_refresh = false


func _make_footpaths() -> void:
	# Dirt paths are painted into the sculpted terrain, not separate flat slabs.
	# Two subtle track ruts give them a constructed route identity.
	for lane in [0,2]:
		var mat:=StandardMaterial3D.new()
		mat.albedo_texture=Themes.texture_for(landscape,"trail")
		mat.albedo_color=Color(.34,.32,.25,.42)
		mat.roughness=.97
		mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.cull_mode=BaseMaterial3D.CULL_DISABLED
		road_mats[lane]=mat
		var points:=visual_curves[lane].get_baked_points()
		var surface:=SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		for rut in [-.73,.73]:
			var prev:=PackedVector3Array()
			var last_u:=0.0
			var accum:=0.0
			for i in points.size():
				if i>0: accum+=points[i].distance_to(points[i-1])
				var tangent:Vector3=(points[mini(i+1,points.size()-1)]-points[maxi(i-1,0)]).normalized()
				var side:=tangent.cross(Vector3.UP).normalized()
				var left:=points[i]+side*(float(rut)-.17)
				var right:=points[i]+side*(float(rut)+.17)
				left.y=height_at(left.x,left.z)+.035
				right.y=height_at(right.x,right.z)+.035
				var pair:=PackedVector3Array([left,right])
				var u:=accum*.57
				if not prev.is_empty():
					var vs:=[prev[0],pair[0],prev[1],prev[1],pair[0],pair[1]]
					var uv:=[Vector2(0,last_u),Vector2(0,u),Vector2(1,last_u),Vector2(1,last_u),Vector2(0,u),Vector2(1,u)]
					for v in 6:
						surface.set_uv(uv[v]);surface.add_vertex(vs[v])
				prev=pair;last_u=u
		surface.generate_normals()
		var node:=MeshInstance3D.new()
		node.name="RidgeRuts" if lane==0 else "ForestRuts"
		node.mesh=surface.commit()
		node.material_override=mat
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		SurfaceFit.conform(self,node,.045)
		road_meshes.append(node)


func _scatter(rng:RandomNumberGenerator) -> void:
	# Use the actual ProtonScatter domain and seeded random modifier to create candidates.
	# Project onto the same sculpted heightfield and reject slopes, route corridors, and pads.
	var scatter := ProtonScatter.new()
	scatter.name = "ProtonScatterCandidates"
	scatter.enabled = false
	add_child(scatter)
	var box := ProtonScatterBoxShape.new()
	box.size=Vector3(128,2,122)
	var shape := ProtonScatterShape.new()
	shape.shape=box
	scatter.add_child(shape)
	var domain := ScatterDomain.new()
	domain.discover_shapes(scatter)
	var transforms := ScatterList.new()
	var modifier := ScatterRandom.new()
	modifier.amount=2100
	modifier._process_transforms(transforms,domain,seed_value+572)
	var trees:Array[Transform3D]=[]
	var rocks:Array[Transform3D]=[]
	var shrubs:Array[Transform3D]=[]
	for t in transforms.list:
		var at:=t.origin
		var x:=at.x;var z:=at.z
		var h:=height_at(x,z)
		var slope:=maxf(absf(height_at(x+.6,z)-height_at(x-.6,z)),absf(height_at(x,z+.6)-height_at(x,z-.6)))/1.2
		var gap:=_road_gap(x,z)
		if gap<SCATTER_CLEARANCE: continue
		var near_pad:=false
		for pad in foundations:
			var delta:=Vector3(x-pad.center.x,0,z-pad.center.z)
			var forward:Vector3=pad.forward
			var side:=forward.cross(Vector3.UP)
			if absf(delta.dot(forward))<pad.dim.x*.5+2.3 and absf(delta.dot(side))<pad.dim.y*.5+2.3:
				near_pad=true;break
		if near_pad: continue
		var patch:=clumps.get_noise_2d(x,z)
		var sc:=rng.randf_range(.60,1.35)
		if gap>=TALL_SCATTER_CLEARANCE and slope<.70 and patch>-.10 and trees.size()<int(landscape.forest):
			sc*=lerpf(.65,1.10,smoothstep(TALL_SCATTER_CLEARANCE,20.0,gap))
			var basis:=Basis(Vector3.UP,rng.randf_range(0,TAU)).scaled(Vector3(sc,sc*rng.randf_range(.88,1.14),sc))
			trees.append(Transform3D(basis,Vector3(x,h-.04,z)))
		elif rocks.size()<int(landscape.rocks) and rng.randf()<.53:
			sc*=lerpf(.72,1.0,smoothstep(SCATTER_CLEARANCE,12.0,gap))
			var basis:=Basis(Vector3.UP,rng.randf_range(0,TAU)).scaled(Vector3(sc*rng.randf_range(.35,.8),sc*rng.randf_range(.25,.55),sc*rng.randf_range(.4,.9)))
			rocks.append(Transform3D(basis,Vector3(x,h-.04,z)))
		elif theme_id in [3,5] and shrubs.size()<110 and slope<.65:
			var basis:=Basis(Vector3.UP,rng.randf_range(0,TAU)).scaled(Vector3.ONE*rng.randf_range(.40,.80))
			shrubs.append(Transform3D(basis,Vector3(x,h-.03,z)))
	tree_count=trees.size()
	rock_count=rocks.size()
	var groups:Array[Array]=[[],[],[]]
	for i in rocks.size(): groups[i%3].append(rocks[i])
	for i in 3:
		var list:Array[Transform3D]=[];list.assign(groups[i])
		var tint:Color=landscape.rock_prop.lightened(.20)
		AssetScatter.batch(self,"TerrainRocks","Rock_Medium_%d"%(i+1),list,2.1,false,tint,false)
	if theme_id in [0,3]:
		var low:Array[Transform3D]=[]
		var detail_trees:Array[Transform3D]=[]
		for i in trees.size():
			if i%12==0: detail_trees.append(trees[i])
			else: low.append(trees[i])
		var tint:=Color("c4d6e5") if theme_id==0 else Color("afc4a4")
		AssetScatter.batch(self,"ConiferForest","Pine_5",low,3.8,true,tint,true)
		AssetScatter.batch(self,"TallConifers","Pine_1",detail_trees,4.2,true,tint,true)
	elif theme_id in [1,2]:
		var tint:=Color("b49a7d") if theme_id==1 else Color("805f5b")
		AssetScatter.batch(self,"DeadWood","DeadTree_4",trees,2.8,true,tint,false)
	elif theme_id==5:
		var unusual:Array[Transform3D]=[]
		var fungus:Array[Transform3D]=[]
		for i in trees.size():
			if i%9==0: unusual.append(trees[i])
			else: fungus.append(trees[i])
		AssetScatter.batch(self,"AlienFungus","Mushroom_Common",fungus,2.2,true,Color("79b7d0"),true,true)
		AssetScatter.batch(self,"AlienTrees","TwistedTree_1",unusual,4.0,true,Color("a7a5ed"),true)
	if theme_id==3:
		AssetScatter.batch(self,"Understory","Bush_Common",shrubs,1.05,true,Color("a8bd87"),false)
	elif theme_id==5:
		AssetScatter.batch(self,"AlienUnderstory","Plant_7_Big",shrubs,1.45,true,Color("88b9ea"),false,true)
	scatter.queue_free()

# Existing low-poly natural rock assets soften the otherwise perfectly
# rectangular pad edges. Dedicated cosmetic RNG leaves the main scatter and
# routes deterministic. Skip road-facing edges and other footprints.
func _blend_foundation_edges()->void:
	var rng:=RandomNumberGenerator.new()
	rng.seed=seed_value ^ 0x464f4f54
	var clusters:Array[Transform3D]=[]
	for pad in foundations:
		if pad.dim.x<2.1 or pad.dim.y<1.6:continue
		var center:Vector3=pad.center
		var forward:Vector3=pad.forward
		var side:=forward.cross(Vector3.UP)
		# Three irregular small clusters per larger platform, biased toward
		# the rear and outer corners rather than the road-facing edge.
		var sign_value:=1.0 if _road_gap(center.x+side.x*2,center.z+side.z*2)>_road_gap(center.x-side.x*2,center.z-side.z*2) else -1.0
		for k in 3:
			var across:float=float(pad.dim.y)*.5+rng.randf_range(.15,.55)
			var along:float=float(pad.dim.x)*lerpf(-.40,.40,float(k)*.5)+rng.randf_range(-.24,.24)
			var at:=center+forward*along+side*across*sign_value
			if _road_gap(at.x,at.z)<SCATTER_CLEARANCE:continue
			var obstructed:=false
			for other in foundations:
				if other==pad:continue
				var delta:=at-Vector3(other.center)
				var f:Vector3=other.forward
				if absf(delta.dot(f))<float(other.dim.x)*.5+.45 and absf(delta.dot(f.cross(Vector3.UP)))<float(other.dim.y)*.5+.45:
					obstructed=true;break
			if obstructed:continue
			at.y=height_at(at.x,at.z)
			var size:=rng.randf_range(.30,.58)
			var basis:=Basis(Vector3.UP,rng.randf_range(0,TAU)).scaled(Vector3(size,rng.randf_range(.24,.48),size*rng.randf_range(.7,1.0)))
			clusters.append(Transform3D(basis,at))
	AssetScatter.batch(self,"FoundationRocks","Rock_Medium_2",clusters,1.35,false,Color(landscape.rock_prop).lightened(.20),false)

# The candidate list, grounding and lane geometry are complete before quality
# is applied. Limit rendered instances without resampling any seeded positions.
func apply_quality(quality: ValleyQuality) -> void:
	var ground: MeshInstance3D = get_node("SculptedLiteTerrain")
	ground.material_override.set_shader_parameter("efficient_sampling", quality.efficient_terrain_sampling)
	for child in get_children():
		if child is MultiMeshInstance3D:
			var batch: MultiMesh = child.multimesh
			batch.visible_instance_count = maxi(1, roundi(batch.instance_count * quality.scatter_density))
	# Conforming road surfaces lie millimetres above the terrain and cannot
	# cast meaningful shadows onto it. Preserve all road surfaces and picking.
	for road in road_meshes:
		road.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for base in get_node("TerminalBases").get_children():
		AssetScatter.batch_fortifications(base.get_node("ModularFortifications"))
