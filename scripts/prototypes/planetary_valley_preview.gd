extends Node3D
## Presentation-only seeded terrain experiment. Never reads or mutates a combat model.
const Geology = preload("res://scripts/prototypes/planetary_valley_geology.gd")
const Heightfield = preload("res://scripts/prototypes/valley_heightfield.gd")
const Budget = preload("res://scripts/presentation/opening/build_budget.gd")
var field := Heightfield.new()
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
const HALF := Heightfield.HALF
const SIDE := Heightfield.SIDE
const STEP := Heightfield.STEP
const ROAD_WIDTH := 4.4
# Combat approaches stay low and gently graded; surrounding relief is unrestricted.
const ROAD_MIN_Y := -2.0
const ROAD_MAX_Y := 5.5
const ROAD_MAX_GRADE := .18
const TERRACE_INNER := Heightfield.TERRACE_INNER
const TERRACE_OUTER := Heightfield.TERRACE_OUTER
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
var checkpoint_pad_fallbacks := 0
var checkpoint_pad_attempts := 0
var checkpoint_pad_valid: Array[bool] = []
var checkpoint_pad_extents: Array[Vector2] = []
var road_meshes:Array[MeshInstance3D]=[]
var samples: Array[PackedVector3Array] = []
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
var phase := 0.0
var road_manager: RoadManager
var tree_count := 0
var rock_count := 0


func build(field_seed:int,theme:=3, budget: Budget = null) -> void:
	seed_value=field_seed
	theme_id=clampi(theme,0,5)
	landscape=Themes.profile(theme_id)
	var rng := RandomNumberGenerator.new()
	rng.seed = field_seed
	phase = rng.randf_range(-PI, PI)
	terrain_profile = posmod(field_seed,3)
	shared_terminal = posmod(field_seed,2)==0
	field.phase = phase
	field.terrain_profile = terrain_profile
	field.theme_id = theme_id
	field.landscape = landscape
	field.clumps.seed = field_seed + 391
	field.clumps.frequency = 0.07
	field.detail.seed = field_seed + 1957
	field.detail.frequency = 0.12
	if budget: budget.prefetch(_assets())
	gen = field.sampler(field_seed)
	_make_routes(rng)
	# Index the horizontal visual routes before planning checkpoint pads.
	# The foundation pass may adjust grades, but not their X/Z paths.
	field.samples = samples
	field._index_roads()
	_plan_foundations()
	field.samples = samples
	field._index_roads()
	_plan_roadside_foundations()
	gen.free()
	gen = null
	field.foundations = foundations
	if budget:
		if not await budget.compute(field.generate.bind(field_seed)): return
		if not await budget.assets_ready(): return
	else:
		field.generate(field_seed)
	height_grid = field.height_grid
	_make_terrain()
	field.arrays.clear()
	if budget and not await budget.step(): return
	await _make_road(visual_curves[1], budget)
	if budget and not await budget.step(): return
	await _make_footpaths(budget)
	if budget and not await budget.step(): return
	preload("res://scripts/prototypes/planetary_valley_bases.gd").build(self, terminal_foundations, shared_terminal)
	if budget and not await budget.step(): return
	await _scatter(rng, budget)
	if budget and not await budget.step(): return
	_blend_foundation_edges()
	await Geology.build(self, budget)
	if budget and not budget.current(): return
	print("VALLEY seed=", field_seed, " lanes=", curves.map(func(c): return snappedf(c.get_baked_length(),0.01)),
		" trees=",tree_count," rocks=",rock_count," theme=",theme_id," profile=",terrain_profile," shared=",shared_terminal," pad_attempts=",checkpoint_pad_attempts," visual=",visual_curves.map(func(c):return snappedf(c.get_baked_length(),.01)))


func _assets() -> Array:
	var paths := ["res://addons/road-generator/resources/road_texture.material",
		"res://addons/road-generator/resources/road_texture@4x.png"]
	paths.append_array(Geology.SCANS)
	paths.append_array([Themes.ROOT + "cliff_side_diff.jpg", Themes.ROOT + "cliff_side_normal.jpg"])
	for key in ["ground", "rock", "trail"]:
		paths.append(Themes.ROOT + str(landscape[key]) + "_diff.jpg")
		paths.append(Themes.normal_path(landscape, key))
	var models := ["Rock_Medium_1", "Rock_Medium_2", "Rock_Medium_3"]
	if theme_id in [0, 3]: models.append_array(["Pine_5", "Pine_1"])
	if theme_id in [1, 2]: models.append("DeadTree_4")
	if theme_id == 3: models.append("Bush_Common")
	if theme_id == 5: models.append_array(["Mushroom_Common", "TwistedTree_1", "Plant_7_Big"])
	for model in models: paths.append(AssetScatter.ROOT + model + ".gltf")
	return paths


func _natural(x:float,z:float) -> float:
	return field._raw_height(x,z,gen.height_at(x,z))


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

func _foundation(at:Vector3,dim:Vector2,forward:Vector3,protect_shelf:=false)->Dictionary:
	var f:Dictionary={"center":at,"dim":dim,"forward":forward,"yaw":atan2(-forward.z,forward.x),"protect_shelf":protect_shelf}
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
	# Grade adjustment changes baked point counts. Rebuild the index once.
	# Reserve the narrower central corridor first; the outer lanes have
	# more room on their outside shoulders.
	field.samples=samples
	field._index_roads()
	var sites: Array[Dictionary] = []
	pads.resize(9)
	checkpoint_pad_valid.resize(9)
	checkpoint_pad_extents.resize(9)
	for lane in 3:
		var route:=curves[lane]
		for checkpoint in PADS.size():
			var fraction: float = PADS[checkpoint]
			var d:float=route.get_baked_length()*fraction
			var at:=route.sample_baked(d)
			var forward:=_horizontal(route,d)
			sites.append({"index":lane*PADS.size()+checkpoint,"lane":lane,"at":at,"forward":forward})
	sites.sort_custom(func(a,b):
		var ap := 0 if a.lane == 1 else 1
		var bp := 0 if b.lane == 1 else 1
		if ap != bp: return ap < bp
		return a.at.x < b.at.x if a.at.x != b.at.x else a.index < b.index)
	for site in sites:
		var result:=_checkpoint_pad_site(site.at,site.forward,site.lane)
		var index:int=site.index
		pads[index]=result.center
		checkpoint_pad_valid[index]=result.valid
		checkpoint_pad_extents[index]=result.extent
		if result.valid: _foundation(result.center,result.extent,site.forward,true)


func _checkpoint_pad_site(at: Vector3, forward: Vector3, lane: int) -> Dictionary:
	# A checkpoint remains at its original route distance. Only its scenery
	# moves: search both shoulders for a complete pad that clears all routes
	# and previously planned pads, including in converging-lane layouts.
	var side := forward.cross(Vector3.UP)
	var preferred := -1.0 if lane < 2 else 1.0
	var choices: Array[Dictionary] = []
	for distance in [5.0, 6.0, 7.0, 8.0, 9.0, 10.0, 12.0, 14.0, 16.0, 18.0, 21.0, 24.0]:
		for extent in [Vector2(6.7, 4.6), Vector2(5.4, 3.8), Vector2(4.6, 3.4), Vector2(3.8, 2.8), Vector2(3.0, 2.2), Vector2(2.2, 1.4)]:
			choices.append({"distance":distance,"extent":extent,"score":float(distance)+(6.7-extent.x)})
	choices.sort_custom(func(a,b):
		if a.score != b.score: return a.score < b.score
		return a.extent.x > b.extent.x)
	for choice in choices:
		var extent:Vector2=choice.extent
		for sign_value in [preferred, -preferred]:
			for along in [0.0, -2.0, 2.0, -4.0, 4.0]:
				checkpoint_pad_attempts += 1
				var center := at + side * float(sign_value) * float(choice.distance) + forward * float(along)
				center.y = at.y - .12
				if _foundation_fits(center, extent, forward, 3.4) and _checkpoint_shelf_compatible(center, extent, forward) and _checkpoint_preview_support(center, extent, forward):
					return {"center":center,"extent":extent,"valid":true}
	# Preserve the gameplay checkpoint and its road markers, but do not place
	# an unsupported decorative building if no safe pad can be found.
	checkpoint_pad_fallbacks += 1
	var fallback := at + side * preferred * 5.0
	fallback.y = at.y - .12
	return {"center":fallback,"extent":Vector2.ZERO,"valid":false}


func _checkpoint_shelf_compatible(center: Vector3, extent: Vector2, forward: Vector3) -> bool:
	# A pad near a protected road shelf may only share it when their grades
	# are close. Otherwise the transition produces a tall exposed plinth.
	var side := forward.cross(Vector3.UP)
	for x in [-.5, 0.0, .5]:
		for z in [-.5, 0.0, .5]:
			var p := center + forward * float(x) * (extent.x + .9) + side * float(z) * (extent.y + .9)
			for lane in 3:
				var nearest := _route_nearest(p.x, p.z, lane, 5.5)
				if nearest.x < 5.5 and absf(nearest.y - center.y) > .70:
					return false
	return true


func _checkpoint_preview_support(center: Vector3, extent: Vector2, forward: Vector3) -> bool:
	# Evaluate the same grid planes used by the final field before committing
	# a pad. This rejects sites where shelf protection would leave a tall
	# footing, including intermediate high-relief cases missed by road grade.
	var row: Array[Dictionary] = []
	row.assign(foundations)
	row.append({"center":center,"dim":extent,"forward":forward,"protect_shelf":true})
	var cache := {}
	var low := INF
	var high := -INF
	var side := forward.cross(Vector3.UP)
	for x in 7:
		for z in 7:
			var p := center + forward * (float(x)/6.0-.5)*extent.x + side * (float(z)/6.0-.5)*extent.y
			var h := _checkpoint_preview_height(p.x,p.z,row,cache)
			low=minf(low,h);high=maxf(high,h)
			if high-low>.80: return false
	return true


func _checkpoint_preview_height(x: float,z: float,row: Array[Dictionary],cache: Dictionary) -> float:
	var cell:=Vector2i(floori(x),floori(z))
	var t:=Vector2(x-float(cell.x),z-float(cell.y))
	var heights:=PackedFloat32Array()
	for offset in [Vector2i.ZERO,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.ONE]:
		var at:Vector2i=cell+offset
		if not cache.has(at):
			var nearest:Array[Vector2]=field._nearby_roads(at.x,at.y)
			var h:float=field._raw_height(at.x,at.y,gen.height_at(at.x,at.y))
			var weight:float=field._landform_weight_from_roads(nearest)
			if weight>0.0: h+=field._outer_geology(at.x,at.y)*weight
			h=field._sculpt(at.x,at.y,h,row,nearest).x
			cache[at]=h
		heights.append(cache[at])
	if t.x+t.y<=1.0:
		return heights[0]+t.x*(heights[1]-heights[0])+t.y*(heights[2]-heights[0])
	return heights[3]+(1.0-t.x)*(heights[2]-heights[3])+(1.0-t.y)*(heights[1]-heights[3])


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
				if feet.any(func(foot): return _foundation_overlaps(foot,Vector2(.65,.85),across)):
					roadside_plans.append({"skip":true,"arch":true})
				else:
					for foot in feet: _foundation(foot,Vector2(.65,.85),across)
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

func _foundation_fits(center:Vector3,extent:Vector2,forward:Vector3,road_clearance:=2.7)->bool:
	var side:=forward.cross(Vector3.UP)
	if _foundation_overlaps(center,extent,forward): return false
	# Check the actual footprint and one cell of margin so interpolation at
	# rotated corners cannot drag its grade into the roadway.
	for x in [-.5,0.0,.5]:
		for z in [-.5,0.0,.5]:
			var p:=center+forward*float(x)*(extent.x+.9)+side*float(z)*(extent.y+.9)
			if _road_gap(p.x,p.z)<road_clearance:return false
	return true


func _foundation_overlaps(center:Vector3,extent:Vector2,forward:Vector3)->bool:
	var side:=forward.cross(Vector3.UP)
	for pad in foundations:
		var other_forward:Vector3=pad.forward
		var other_side:=other_forward.cross(Vector3.UP)
		var delta:=center-Vector3(pad.center)
		var separated:=false
		for axis in [forward,side,other_forward,other_side]:
			# Both pads have a 1.25-unit level core outside their rectangles.
			# Separate those cores plus one grid cell so interpolation cannot
			# mix incompatible heights underneath either footprint.
			var spacing := 1.25 if absf(center.y-float(pad.center.y)) < .20 else 3.25
			var limit:float=(absf(axis.dot(forward))*extent.x+absf(axis.dot(side))*extent.y+absf(axis.dot(other_forward))*float(pad.dim.x)+absf(axis.dot(other_side))*float(pad.dim.y))*.5+spacing
			if absf(axis.dot(delta))>limit:separated=true;break
		if not separated:return true
	return false


func _route_nearest(x: float, z: float, lane: int, limit := INF) -> Vector2:
	return field._route_nearest(x, z, lane, limit)


func _road_gap(x:float,z:float) -> float:
	var gap := INF
	for lane in 3: gap = minf(gap,_route_nearest(x,z,lane,gap).x)
	return gap


func _make_terrain() -> void:
	var arrays := field.arrays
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
	return field.height_at(x,z)


func _make_road(curve: Curve3D, budget: Budget) -> void:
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
		if budget and not await budget.step(): return
		if is_instance_valid(segment.road_mesh):
			SurfaceFit.conform(self,segment.road_mesh)
			road_meshes.append(segment.road_mesh)
	print("ROAD points ",nodes.size()," segments ",road_segments)
	road_mats.resize(3)
	road_mats[1] = asphalt


func add_child_to_road(container: RoadContainer) -> void:
	road_manager.add_child(container)
	container._auto_refresh = false


func _make_footpaths(budget: Budget) -> void:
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
		await SurfaceFit.conform(self,node,.045,budget)
		if budget and not budget.current(): return
		road_meshes.append(node)


func _scatter(rng:RandomNumberGenerator, budget: Budget) -> void:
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
	var candidate := 0
	for t in transforms.list:
		candidate += 1
		if budget and candidate % 32 == 0 and not await budget.step(): return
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
		var patch:=field.clumps.get_noise_2d(x,z)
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
		if budget and not await budget.step(): return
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
