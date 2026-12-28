extends RefCounted
## Presentation profiles for the same seeded terrain/route generator.
const ROOT := "res://third_party/valley_polyhaven/"
const ENVS = preload("res://scripts/prototypes/planetary_environments.gd")
const NAMES := ["Frozen uplands","Copper desert","Volcanic wastes","Temperate valley","Barren moon","Alien badlands"]

static func profile(theme:int) -> Dictionary:
	var p:=ENVS.palette(theme)
	var data:Dictionary={
		"ground":"aerial_grass_rock","rock":"cliff_side","trail":"rocky_trail",
		"ground_low":Vector3(.40,.56,.27),"ground_high":Vector3(.72,.83,.47),
		"rock_low":Vector3(.52,.61,.58),"rock_high":Vector3(.87,.90,.80),
		"trail_tint":Vector3(.64,.61,.52),"rock_prop":Color("98978a"),
		"sky_top":Color("7196bd"),"horizon":Color("b8ced2"),"ambient":Color("a5bacd"),"sun":Color("fff1d9"),
		"fog":.0010,"ambient_energy":.30,"sun_energy":1.0,"sun_pitch":-37.0,
		"relief":1.0,"rough":1.0,"forest":265,"rocks":240,
		"normal_strength":.43,"ground_roughness":.91,"rock_roughness":.82,"trail_roughness":.94,"surface_scale":1.0,"frost_specular":.0
	}
	match theme:
		0:
			data.merge({"ground":"snow_02","rock":"cliff_side","trail":"snow_03",
				"ground_low":Vector3(.64,.80,.95),"ground_high":Vector3(.91,.97,1.0),
				"rock_low":Vector3(.51,.62,.75),"rock_high":Vector3(.78,.89,.98),"trail_tint":Vector3(.73,.82,.91),
				"rock_prop":Color("c4d2de"),"sky_top":Color("7295b9"),"horizon":Color("d4e4ed"),
				"ambient":Color("a7c7e9"),"sun":Color("e6f4ff"),"fog":.0018,"ambient_energy":.36,"sun_energy":.92,
				"relief":1.10,"rough":1.05,"forest":100,"rocks":250,"normal_strength":.29,"ground_roughness":.74,"rock_roughness":.82,"frost_specular":.18},true)
		1:
			data.merge({"ground":"red_sand","rock":"cliff_side","trail":"dry_ground_01",
				"ground_low":Vector3(.85,.70,.53),"ground_high":Vector3(1.0,.90,.67),
				"rock_low":Vector3(.78,.65,.56),"rock_high":Vector3(1.0,.86,.70),"trail_tint":Vector3(.82,.74,.57),
				"rock_prop":Color("b88d69"),"sky_top":Color("87aab7"),"horizon":Color("e4c4a0"),
				"ambient":Color("c7baa5"),"sun":Color("ffe0ad"),"fog":.0024,"ambient_energy":.31,"sun_energy":1.08,
				"relief":.82,"rough":.68,"forest":18,"rocks":300,"normal_strength":.46,"surface_scale":.88},true)
		2:
			data.merge({"ground":"rocks_ground_01","rock":"cliff_side","trail":"dry_ground_01",
				"ground_low":Vector3(.21,.17,.15),"ground_high":Vector3(.43,.31,.25),
				"rock_low":Vector3(.28,.25,.27),"rock_high":Vector3(.46,.35,.30),"trail_tint":Vector3(.32,.23,.19),
				"rock_prop":Color("4a3b3e"),"sky_top":Color("47383f"),"horizon":Color("cc8b6a"),
				"ambient":Color("ab8591"),"sun":Color("ffd1a0"),"fog":.0034,"ambient_energy":.34,"sun_energy":1.25,
				"relief":1.13,"rough":1.5,"forest":14,"rocks":330,"normal_strength":.56,"ground_roughness":.87,"rock_roughness":.73},true)
		4:
			data.merge({"ground":"rocks_ground_01","rock":"cliff_side","trail":"rocky_trail",
				"ground_low":Vector3(.35,.38,.43),"ground_high":Vector3(.68,.70,.72),
				"rock_low":Vector3(.39,.42,.49),"rock_high":Vector3(.68,.68,.72),"trail_tint":Vector3(.44,.45,.48),
				"rock_prop":Color("7c7e8d"),"sky_top":Color("111926"),"horizon":Color("202733"),
				"ambient":Color("8491c0"),"sun":Color("edf1ff"),"fog":0.0,"ambient_energy":.18,"sun_energy":1.15,
				"relief":.78,"rough":.95,"forest":0,"rocks":390,"normal_strength":.50,"ground_roughness":.95},true)
		5:
			data.merge({"ground":"rocky_terrain_03","rock":"cliff_side","trail":"rocky_trail",
				"ground_low":Vector3(.31,.38,.55),"ground_high":Vector3(.62,.44,.77),
				"rock_low":Vector3(.43,.38,.62),"rock_high":Vector3(.81,.63,.89),"trail_tint":Vector3(.48,.43,.65),
				"rock_prop":Color("817aaf"),"sky_top":Color("413575"),"horizon":Color("92b8c5"),
				"ambient":Color("90a5d9"),"sun":Color("e9c9ff"),"fog":.0020,"ambient_energy":.37,"sun_energy":1.10,
				"relief":1.24,"rough":1.12,"forest":105,"rocks":340,"normal_strength":.45,"rock_roughness":.76},true)
	return data

static func texture_for(data:Dictionary, key:String)->Texture2D:
	return load(ROOT+str(data[key])+"_diff.jpg") as Texture2D

static func normal_for(data:Dictionary,key:String)->Texture2D:
	return load(normal_path(data,key)) as Texture2D

static func normal_path(data: Dictionary, key: String) -> String:
	var path := ROOT + str(data[key]) + "_normal.jpg"
	return path if ResourceLoader.exists(path) else ROOT + "rocky_trail_normal.jpg"
