extends RefCounted
## Pure scenery: terminal outposts are built above the existing ground, on short supports.
## Checkpoints belong to the three independent gameplay routes; the campus never merges them.
const SurfaceMaterials=preload("res://scripts/prototypes/planetary_valley_materials.gd")
const Grounding = preload("res://scripts/prototypes/planetary_valley_grounding.gd")
const Copper = preload("res://scripts/prototypes/planetary_canyon_routes.gd")
const ContainerAsset = preload("res://third_party/kenney_station_details/container-wide.glb")
const PanelAsset = preload("res://third_party/kenney_station_details/structure-panel.glb")
const PipeAsset = preload("res://third_party/kenney_station_details/pipe-bend.glb")
const DECK := Color("555d60")
const DARK := Color("2c3940")
const LIGHT := Color("b0b6ac")
const SIGNAL := Color("ec7862")


static func build(field:Node3D,plans:Array[Dictionary],shared:bool)->void:
	var scenery:=Node3D.new()
	scenery.name="TerminalBases"
	field.add_child(scenery)
	if shared:
		_compound(field,scenery,plans[0])
		_outpost(field,scenery,plans[1],2,"Refinery logistics")
	else:
		var names:=["Upland relay","Forward operations","Field refinery"]
		for lane in 3:_outpost(field,scenery,plans[lane],lane,names[lane])


static func _metal(color:Color, glowing:=false) -> Material:
	if not glowing:return SurfaceMaterials.material(color,null,.33,.79,false)
	var m:=StandardMaterial3D.new()
	m.albedo_color=color
	m.roughness=.84
	if glowing:
		m.emission_enabled=true
		m.emission=color
		m.emission_energy_multiplier=.72
	return m


static func _box(parent:Node3D,at:Vector3,size:Vector3,color:Color,glow:=false)->MeshInstance3D:
	var n:=MeshInstance3D.new()
	var shape:=BoxMesh.new();shape.size=size
	n.mesh=shape;n.material_override=_metal(color,glow);n.position=at
	parent.add_child(n)
	return n


static func _cylinder(parent:Node3D,at:Vector3,radius:float,height:float,color:Color,top:float=-1.0)->MeshInstance3D:
	var n:=MeshInstance3D.new()
	var shape:=CylinderMesh.new()
	shape.bottom_radius=radius;shape.top_radius=radius if top<0 else top
	shape.height=height;shape.radial_segments=12
	n.mesh=shape;n.material_override=_metal(color);n.position=at
	parent.add_child(n)
	return n


static func _place(parent:Node3D,scene:PackedScene,at:Vector3,sc:Vector3,yaw:=0.0,materials:Dictionary={})->Node3D:
	var n:=scene.instantiate() as Node3D
	n.position=at;n.scale=sc;n.rotation.y=yaw
	Grounding.normalize_bottom(n,at.y)
	SurfaceMaterials.restyle(n,materials)
	parent.add_child(n,true)
	return n


static func _deck(field:Node3D,parent:Node3D,plan:Dictionary,label:String)->Node3D:
	var root:=Node3D.new()
	root.name=label.replace(" ","")
	var at:Vector3=plan.center
	var dimensions:Vector2=plan.dim
	var top:=Grounding.footing_top(field,at,dimensions,plan.yaw)
	root.position=Vector3(at.x,top+.12,at.z)
	root.rotation.y=plan.yaw
	parent.add_child(root)
	# The platform is an installation sitting on a shallow cut-and-fill shelf,
	# not a slab balancing on four points sampled at arbitrary heights.
	Grounding.foot(parent,field,at,dimensions,plan.yaw,top)
	parent.get_child(-1).reparent(root,true)
	_box(root,Vector3(0,-.12,0),Vector3(dimensions.x,.28,dimensions.y),DECK)
	for x in [-.40,.40]:
		for z in [-.40,.40]:
			var px:float=dimensions.x*x
			var pz:float=dimensions.y*z
			var world:=root.transform*Vector3(px,0,pz)
			var foot:float=field.height_at(world.x,world.z)-root.position.y
			var length:=maxf(.32,-foot)
			_box(root,Vector3(px,-length*.5,pz),Vector3(.34,length,.34),DARK)
			_box(root,Vector3(px,foot+.08,pz),Vector3(.84,.16,.84),DECK)
	for side in [-1,1]:
		_box(root,Vector3(0,.15,float(side)*(dimensions.y*.5-.14)),Vector3(dimensions.x,.18,.18),LIGHT)
		for p in [-.32,.32]:
			_box(root,Vector3(dimensions.x*p,.25,float(side)*(dimensions.y*.5-.20)),Vector3(.22,.18,.22),SIGNAL,true)
	# Thin construction modules/panels add real textured geometry to the platform.
	_place(root,Copper.PLATE,Vector3(0,.05,0),Vector3(dimensions.x*.42,.23,dimensions.y*.40))
	var text:=Label3D.new()
	text.text=label.to_upper()
	text.font_size=28;text.pixel_size=.022;text.outline_size=5
	text.modulate=Color("f1ac9c")
	text.position=Vector3(0,3.8,0)
	text.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	root.add_child(text)
	return root


static func _outpost(field:Node3D,parent:Node3D,plan:Dictionary,kind:int,label:String)->void:
	var dim:=Vector2(7.5,5.1) if kind!=1 else Vector2(8.7,6.6)
	var root:=_deck(field,parent,plan,label)
	_defend(root,dim,false)
	match kind:
		0: # Tall communications/observation platform.
			_box(root,Vector3(.3,.74,0),Vector3(3.1,1.48,2.4),DARK)
			_box(root,Vector3(.3,1.50,0),Vector3(3.36,.18,2.65),LIGHT)
			_place(root,Copper.PIPES,Vector3(1.7,.1,-1.13),Vector3(1.1,1.08,1.1))
			_cylinder(root,Vector3(.2,2.62,.2),.12,2.1,LIGHT)
			var dish:=_cylinder(root,Vector3(.2,3.63,.2),.78,.24,DARK,.58)
			dish.rotation.z=.45
			_place(root,ContainerAsset,Vector3(-2.2,.15,1.25),Vector3(.8,.8,.8),PI*.5)
		1: # Low command module, sensor gantry and small prefabricated hangars.
			_box(root,Vector3(1.0,.90,0),Vector3(4.4,1.8,3.2),DARK)
			_box(root,Vector3(1.0,1.85,0),Vector3(4.7,.16,3.4),LIGHT)
			for k in [-1.0,1.0]:
				_place(root,PanelAsset,Vector3(.1,.45,k*1.65),Vector3(1.25,.78,.85))
			_place(root,Copper.ARCH,Vector3(-2.2,.12,0),Vector3(1.05,.84,1.0),PI*.5)
			_box(root,Vector3(1.5,1.5,-1.65),Vector3(2.4,.15,.12),SIGNAL,true)
		2: # Tank farm and cargo stacks on an independently supported shelf.
			for k in range(3):
				var t:=_cylinder(root,Vector3(-.9+float(k)*1.62,1.02,-.35),.66,1.95,LIGHT)
				_cylinder(root,t.position+Vector3.UP*.94,.60,.24,DECK,.34)
			_place(root,PipeAsset,Vector3(.2,.8,1.1),Vector3(1.45,1.45,1.45),PI*.5)
			_place(root,Copper.PIPES,Vector3(2.2,.10,-1.15),Vector3(.92,.9,.92))
			_place(root,ContainerAsset,Vector3(-2.45,.12,1.42),Vector3(.85,.85,.85))
			_place(root,ContainerAsset,Vector3(-1.6,.12,1.42),Vector3(.65,.65,.65))


static func _compound(field:Node3D,parent:Node3D,plan:Dictionary)->void:
	var dim:=Vector2(10.3,12.4)
	var root:=_deck(field,parent,plan,"Joint command installation")
	_defend(root,dim,true)
	# Separate north and central approach gates, one shared prefabricated campus.
	for z in [-4.1,4.1]:
		_place(root,Copper.ARCH,Vector3(-3.9,.05,z),Vector3(1.1,.85,1.1),PI*.5)
		_box(root,Vector3(-2.8,.40,z),Vector3(1.80,.8,2.2),DARK)
		_box(root,Vector3(-2.8,.85,z),Vector3(1.95,.16,2.4),LIGHT)
		_box(root,Vector3(-3.7,.73,z),Vector3(.14,.14,1.35),SIGNAL,true)
	_box(root,Vector3(1.4,1.0,0),Vector3(5.7,2.0,5.1),DARK)
	_box(root,Vector3(1.4,2.03,0),Vector3(5.95,.20,5.32),LIGHT)
	_box(root,Vector3(1.4,2.6,.1),Vector3(3.4,1.05,2.7),DECK)
	_cylinder(root,Vector3(2.0,3.75,.4),.15,1.15,LIGHT)
	_cylinder(root,Vector3(2.0,4.26,.4),.55,.18,DARK)
	for z in [-4.5,4.5]:
		_place(root,ContainerAsset,Vector3(2.55,.10,z),Vector3(1.2,1.2,1.2),PI*.5)
		_place(root,Copper.PIPES,Vector3(.45,.1,z),Vector3(.85,1.0,.85))
		_place(root,PanelAsset,Vector3(4.35,.35,z),Vector3(.9,.95,1.1),PI*.5)
		_box(root,Vector3(1.3,1.05,z*.54),Vector3(2.2,.14,.12),SIGNAL,true)


static func _defend(base:Node3D,dim:Vector2,shared:bool)->void:
	# Presentation-only prefab barricades, observation posts and gate lights.
	var walls:=Node3D.new()
	walls.name="ModularFortifications"
	base.add_child(walls)
	var wall_materials:Dictionary={}
	# Opposite side and both lateral sides are made of the existing textured
	# MegaKit wall panels. Leave visual access to the actual route entrances.
	for side in [-1,1]:
		var n:=ceili(dim.x/2.5)
		for i in n:
			var x:=lerpf(-dim.x*.5+.9,dim.x*.5-.8,float(i)/float(maxi(1,n-1)))
			_place(walls,Copper.WALL,Vector3(x,.02,float(side)*(dim.y*.5-.38)),Vector3(.88,.82,.92),0.0,wall_materials)
	for i in ceili(dim.y/2.5):
		var z:=lerpf(-dim.y*.5+.85,dim.y*.5-.85,float(i)/maxf(1,ceilf(dim.y/2.5)-1))
		_place(walls,Copper.WALL,Vector3(dim.x*.5-.55,.02,z),Vector3(.88,.82,.92),PI*.5,wall_materials)
	var front_slots:=[-dim.y*.34,dim.y*.34] if not shared else [-dim.y*.45,0.0,dim.y*.45]
	for z in front_slots:
		_place(walls,PanelAsset,Vector3(-dim.x*.5+.32,.1,float(z)),Vector3(.95,.90,.72),PI*.5,wall_materials)
	for side in [-1,1]:
		var pos:=Vector3(dim.x*.5-.95,.12,float(side)*(dim.y*.5-.8))
		_place(walls,Copper.PIPES,pos,Vector3(.90,1.28,.90),0.0,wall_materials)
		_box(walls,pos+Vector3.UP*2.7,Vector3(.26,.26,.26),SIGNAL,true)
