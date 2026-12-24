extends RefCounted
## Low-cost cliff outcrops using the three existing CC0 natural rock meshes.
## Shape bands follow the seeded terrain contours, with buried/intersecting
## pieces rather than flat slope texture alone. No path, heightfield or RNG edits.
const Assets = preload("res://scripts/prototypes/planetary_valley_asset_scatter.gd")
const Themes = preload("res://scripts/prototypes/planetary_valley_themes.gd")
const CliffShader = preload("res://scripts/prototypes/planetary_valley_geology.gdshader")
const MAX_GROUPS := 22
const MAX_PIECES := MAX_GROUPS * 4
const NORMAL_SIZE := 1.0
const CLEARANCE := 4.8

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

static func _material(field: Node3D) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = CliffShader
	var cliff := {"cliff":"cliff_side"}
	mat.set_shader_parameter("cliff_albedo",Themes.texture_for(cliff,"cliff"))
	mat.set_shader_parameter("cliff_normal",Themes.normal_for(cliff,"cliff"))
	var tint: Vector3 = field.landscape.rock_high
	mat.set_shader_parameter("rock_tint",tint*1.12)
	mat.set_shader_parameter("original_color",0.86 if field.theme_id==1 else 0.10)
	return mat

static func build(field: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = field.seed_value ^ 0x47454f4c
	var candidates: Array[Dictionary] = []
	# Sample the true sculpted field, including cut banks, not the pre-road terrain.
	for x in range(-58,59,4):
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
	var total := 0
	var near_groups := 0
	var outer_groups := 0
	for candidate in candidates:
		if centers.size() >= MAX_GROUPS: break
		var at: Vector2 = candidate.at
		var near: bool = candidate.gap<15.0
		if (near and near_groups>=16) or (not near and outer_groups>=10): continue
		if centers.any(func(other):return at.distance_to(other)<(5.4 if near else 8.1)): continue
		var uphill: Vector2 = candidate.grad.normalized()
		var tangent := Vector2(-uphill.y,uphill.x)
		var pieces := 0
		# Two interlocking strata, a cap and a smaller exposed talus at the foot.
		for k in 4:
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
			var radius := Vector2(width,depth).length()*.54
			if not _clear(field,loc,radius): continue
			var yaw := atan2(-tangent.y,tangent.x)+rng.randf_range(-.20,.20)
			# Build an upright anisotropic chunk, then bury its base on the incline.
			var basis := Basis(Vector3.UP,yaw).scaled_local(Vector3(width,height,depth))
			var h: float = field.height_at(loc.x,loc.y)
			var t := Transform3D(basis,Vector3(loc.x,h-rng.randf_range(.45,.95),loc.y))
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
	field.set_meta("geology_near_clusters",near_groups)
	field.set_meta("geology_clusters",centers.size())
	field.set_meta("geology_pieces",total)
