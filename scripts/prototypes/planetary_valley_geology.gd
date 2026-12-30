extends RefCounted
## Low-cost cliff outcrops using decimated CC0 Poly Haven faces and existing stone.
## Shape bands follow the seeded terrain contours, with buried/intersecting
## pieces rather than flat slope texture alone. No path, heightfield or RNG edits.
const Assets = preload("res://scripts/prototypes/planetary_valley_asset_scatter.gd")
const Themes = preload("res://scripts/prototypes/planetary_valley_themes.gd")
const CliffShader = preload("res://scripts/prototypes/planetary_valley_geology.gdshader")
const MAX_GROUPS := 22
const MAX_PIECES := MAX_GROUPS * 4
const MAX_SCANS := 18
const SCANS := ["res://third_party/polyhaven_geology/rock_face_01.obj","res://third_party/polyhaven_geology/rock_face_02.obj"]
const NORMAL_SIZE := 1.0
const CLEARANCE := 4.8

static func _biome_shape(theme: int, width: float, height: float, depth: float, near: bool) -> Vector3:
	# Preserve the instanced source meshes, but vary their geological proportions
	# as well as their material. Restrict height changes near combat shelves.
	var factors: Vector3 = [Vector3(.92,1.12,.96), Vector3(1.22,.72,1.0),
		Vector3(.82,1.20,.90), Vector3(1.08,.88,1.05),
		Vector3(1.12,.76,1.08), Vector3(.90,1.12,.92)][clampi(theme,0,5)]
	if near: factors.y = minf(factors.y, 1.05)
	return Vector3(width,height,depth) * factors

static func _gradient(field: Node3D, at: Vector2) -> Vector2:
	return Vector2(field.height_at(at.x+1.0,at.y)-field.height_at(at.x-1.0,at.y),
		field.height_at(at.x,at.y+1.0)-field.height_at(at.x,at.y-1.0)) * 0.5

static func _clear(field: Node3D, at: Vector2, radius: float) -> bool:
	if field._road_gap(at.x, at.y) < CLEARANCE + radius: return false
	for pad in field.foundations:
		var delta := Vector3(at.x-pad.center.x,0,at.y-pad.center.z)
		var forward: Vector3 = pad.forward
		var side := forward.cross(Vector3.UP)
		if absf(delta.dot(forward)) < pad.dim.x*.5+radius+1.2 and absf(delta.dot(side)) < pad.dim.y*.5+radius+1.2:
			return false
	return true

# A long thin cliff runs along the contour, not a circle. Check its
# oriented rectangle so the wide face can sit near a bank without crossing
# a lane. Conservative padded corners and midpoints cover the true mesh.
static func _scan_clear(field: Node3D, at: Vector2, axis: Vector2, cross: Vector2, width: float, depth: float) -> bool:
	for x in [-1.0,0.0,1.0]:
		for z in [-1.0,0.0,1.0]:
			var p := at+axis*width*.5*float(x)+cross*depth*.5*float(z)
			if not _clear(field,p,.65): return false
	return true


static func _material(field: Node3D) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = CliffShader
	var cliff := {"cliff":"cliff_side"}
	mat.set_shader_parameter("cliff_albedo",Themes.texture_for(cliff,"cliff"))
	mat.set_shader_parameter("cliff_normal",Themes.normal_for(cliff,"cliff"))
	var tint: Vector3 = field.landscape.rock_low.lerp(field.landscape.rock_high,.53)
	mat.set_shader_parameter("rock_tint",tint)
	mat.set_shader_parameter("texture_scale",.26*float(field.landscape.surface_scale))
	mat.set_shader_parameter("original_color",0.86 if field.theme_id==1 else 0.10)
	return mat

static func build(field: Node3D, budget = null) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = field.seed_value ^ 0x47454f4c
	var candidates: Array[Dictionary] = []
	# Sample the true sculpted field, including cut banks, not the pre-road terrain.
	for x in range(-58,59,4):
		if budget and not await budget.step(): return
		for z in range(-54,55,4):
			var at := Vector2(x+rng.randf_range(-1.6,1.6),z+rng.randf_range(-1.6,1.6))
			var grad := _gradient(field,at)
			var slope := grad.length()
			if slope < .38 or not _clear(field,at,1.8): continue
			# Prefer dramatic banks that are still visible from combat lanes.
			var gap: float = field._road_gap(at.x,at.y)
			var score := minf(slope,1.7)*1.25-maxf(0.0,gap-11.0)*.065+rng.randf_range(0.0,.48)
			candidates.append({"at":at,"grad":grad,"score":score,"gap":gap})
	candidates.sort_custom(func(a,b):return a.score>b.score)
	var centers: Array[Vector2] = []
	var groups: Array[Array] = [[],[],[]]
	var scans: Array[Array] = [[],[]]
	var scanned := 0
	var total := 0
	var near_groups := 0
	var outer_groups := 0
	for candidate in candidates:
		if budget and not await budget.step(): return
		if centers.size() >= MAX_GROUPS: break
		var at: Vector2 = candidate.at
		var near: bool = candidate.gap<15.0
		if (near and near_groups>=16) or (not near and outer_groups>=10): continue
		if centers.any(func(other):return at.distance_to(other)<(5.4 if near else 8.1)): continue
		var uphill: Vector2 = candidate.grad.normalized()
		var tangent := Vector2(-uphill.y,uphill.x)
		var pieces := 0
		# Broad real scanned face: orient its exposed +Z toward the valley,
		# push the backside and base into the hill. Narrower if near a lane.
		if scanned<MAX_SCANS and candidate.grad.length()>.58:
			var width := rng.randf_range(8.5,11.5) if near else rng.randf_range(10.0,13.8)
			var depth := rng.randf_range(2.6,3.8) if near else rng.randf_range(4.5,6.2)
			var height := rng.randf_range(6.5,8.5) if near else rng.randf_range(7.5,10.3)
			var dimensions := _biome_shape(field.theme_id,width,height,depth,near)
			width=dimensions.x;height=dimensions.y;depth=dimensions.z
			var loc := at-uphill*.25
			var downhill := -uphill
			var yaw := atan2(downhill.x,downhill.y)+rng.randf_range(-.12,.12)
			var axis := Vector2(cos(yaw),-sin(yaw))
			var across := Vector2(sin(yaw),cos(yaw))
			if _scan_clear(field,loc,axis,across,width,depth):
				var basis := Basis(Vector3.UP,yaw).scaled_local(Vector3(width,height,depth))
				var h: float = field.height_at(loc.x,loc.y)
				scans[scanned%2].append(Transform3D(basis,Vector3(loc.x,h-height*.23,loc.y)))
				scanned+=1
				pieces+=1
				total+=1
		# Smaller overlapping cap and talus flank the broad face without
		# overspending triangles. Unscanned shoulders retain three-piece strata.
		for k in range(1,4) if pieces>0 else range(4):
			var along: float = [-1.6,1.3,-.25,.8][k]+rng.randf_range(-.45,.45)
			var across: float = [0.0,.3,1.15,-1.7][k]+rng.randf_range(-.20,.20)
			var loc := at+tangent*along*(.78 if near else 1.0)+uphill*across*(.75 if near else 1.0)
			var width := rng.randf_range(4.0,5.9) if k<2 else rng.randf_range(2.5,4.0)
			var depth := rng.randf_range(2.1,3.8) if k<3 else rng.randf_range(1.7,2.7)
			var height := rng.randf_range(3.0,4.8) if k<2 else rng.randf_range(1.6,2.9)
			if near:
				# Smaller ledges bridge the actual road cut banks and keep
				# the high silhouette out of the engagement shelf.
				width*=.76;depth*=.67;height*=.67
			var dimensions := _biome_shape(field.theme_id,width,height,depth,near)
			width=dimensions.x;height=dimensions.y;depth=dimensions.z
			var radius := Vector2(width,depth).length()*.65
			if not _clear(field,loc,radius): continue
			var yaw := atan2(-tangent.y,tangent.x)+rng.randf_range(-.20,.20)
			# Build an upright anisotropic chunk, then bury its base on the incline.
			var basis := Basis(Vector3.UP,yaw).scaled_local(Vector3(width,height,depth))
			var h: float = field.height_at(loc.x,loc.y)
			# The mesh contact pass still embeds the lowest points below the
			# heightfield. Avoid burying the entire smaller ledge on steep banks.
			var t := Transform3D(basis,Vector3(loc.x,h-rng.randf_range(.35,.65),loc.y))
			groups[rng.randi_range(0,2)].append(t)
			pieces+=1
			total+=1
		if pieces>0:
			centers.append(at)
			if near: near_groups+=1
			else: outer_groups+=1
	var mat := _material(field)
	for i in 3:
		var list: Array[Transform3D] = []
		list.assign(groups[i])
		Assets.batch(field,"GeologyOutcrop","Rock_Medium_%d"%(i+1),list,NORMAL_SIZE,false,Color.WHITE,false,false,mat)
	for i in 2:
		var list: Array[Transform3D] = []
		list.assign(scans[i])
		Assets.batch(field,"GeologyOutcrop",SCANS[i],list,NORMAL_SIZE,false,Color.WHITE,false,false,mat)
	field.set_meta("geology_scan_count",scanned)
	field.set_meta("geology_near_clusters",near_groups)
	field.set_meta("geology_clusters",centers.size())
	field.set_meta("geology_pieces",total)
