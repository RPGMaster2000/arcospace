extends Node3D
## Cosmetic local lighting and atmosphere, never uses the combat RNG.
## One directional light, cheap depth fog, a few soft sheets and bounded
## weather particles derived from the existing CC0 QZForge assets.
const MistShader=preload("res://scripts/prototypes/planetary_valley_mist.gdshader")
const FlakeShader=preload("res://third_party/combat_vfx/qzforge/weather_flake.gdshader")
const NOISE_TEX=preload("res://third_party/combat_vfx/qzforge/noise.png")
const Prefs=preload("res://scripts/ui/menu_preferences.gd")
const ValleyQuality=preload("res://scripts/prototypes/planetary_valley_quality.gd")
const Baked=preload("res://scripts/prototypes/planetary_valley_baked_shadows.gd")
const LaunchOptions=preload("res://scripts/prototypes/planetary_valley_launch_options.gd")
const NAMES:=["Morning","Midday","Dusk"]
# Procedural valley tactical view opens at yaw -12°. Dawn/dusk sit on its left/right horizon,
# independent of later camera gestures; seeded jitter stays within 6°.
const INITIAL_VIEW_YAW := -12.0
const DEPTH_BEGIN := 33.0
const DEPTH_END := 120.0
var lens_haze_offset := 0.0
var phase:=0
var seed_value:=42
var biome:=3
var landscape:Dictionary={}
var field:Node3D
var environment:Environment
var sun:DirectionalLight3D
var atmosphere:ProceduralSkyMaterial
var mist_materials:Array[ShaderMaterial]=[]
var weather_materials:Array[ShaderMaterial]=[]
var emitters:Array[CPUParticles3D]=[]
var current_recipe:Dictionary={}
var mist_tint:=Color.WHITE
var wind:=Vector2(.014,.006)
var quality: ValleyQuality
var weather_notifiers: Array[VisibleOnScreenNotifier3D] = []
var shadow_mode: int = LaunchOptions.Shadows.REALTIME
var phase_locked := false
var baked_result: Dictionary = {}

static func seeded_phase(seed_id:int)->int:
	var rng:=RandomNumberGenerator.new()
	rng.seed=seed_id ^ 0x56414c4c4559
	return rng.randi_range(0,2)

static func recipe(seed_id:int,theme:int,base:Dictionary,override:int=-1)->Dictionary:
	var time:=seeded_phase(seed_id) if override<0 else clampi(override,0,2)
	var rng:=RandomNumberGenerator.new()
	rng.seed=seed_id ^ 0x4c49474854
	var jitter:=rng.randf_range(-6.0,6.0)
	var sky:Color=base.sky_top
	var horizon:Color=base.horizon
	var ambient:Color=base.ambient
	var light:Color=base.sun
	var result:Dictionary={"phase":time,"name":NAMES[time],"pitch":-64.0+jitter*.12,"yaw":-36.0+jitter,
		"sky":sky,"horizon":horizon,"ambient":ambient,"sun":light,
		"sun_energy":float(base.sun_energy)*.93,"ambient_energy":float(base.ambient_energy)+.015,
		"fog_strength":.085,"scatter":.08,"mist":.10,"exposure":.94}
	match time:
		0:
			result.merge({"pitch":-31.0+jitter*.25,"yaw":INITIAL_VIEW_YAW-90.0+jitter,
				"sky":sky.lerp(Color("729cbd"),.32),"horizon":horizon.lerp(Color("e5c4a0"),.40),
				"ambient":ambient.lerp(Color("abc8e8"),.32),"sun":light.lerp(Color("ffe1b3"),.60),
				"sun_energy":float(base.sun_energy)*1.13,"ambient_energy":float(base.ambient_energy)+.14,
				"fog_strength":.15,"scatter":.32,"mist":.25,"exposure":.96},true)
		2:
			result.merge({"pitch":-21.0+jitter*.20,"yaw":INITIAL_VIEW_YAW+90.0+jitter,
				"sky":sky.lerp(Color("5b698e"),.33),"horizon":horizon.lerp(Color("dca481"),.54),
				"ambient":ambient.lerp(Color("90a2ce"),.46),"sun":light.lerp(Color("ffb36b"),.63),
				"sun_energy":float(base.sun_energy)*1.20,"ambient_energy":float(base.ambient_energy)+.125,
				"fog_strength":.13,"scatter":.36,"mist":.21,"exposure":1.0},true)
	if theme==0:
		result.fog_strength*=1.14
		result.mist*=1.15
	elif theme==1:
		result.fog_strength*=1.05
		result.mist*=1.12
	elif theme==2:
		result.fog_strength*=1.25
		result.mist*=1.3
	elif theme==4:
		result.fog_strength=0.0
		result.mist=0.0
		result.scatter=0.0
		result.sky=sky
		result.horizon=horizon
		result.sun=light
	elif theme==5:
		result.mist*=1.15
	# A brighter key and slightly cooler, restrained fill bring out the
	# local shadow shape rather than applying a global black crush.
	result.sun_energy*=1.14
	result.ambient_energy*=.86
	result.ambient=Color(result.ambient).lerp(Color("a6bdd8"),.12)
	return result

func setup(env:Environment,key:DirectionalLight3D,terrain:Node3D,base:Dictionary,seed_id:int,theme:int,override:int=-1,render_quality:ValleyQuality=null,selected_shadows:int=LaunchOptions.Shadows.REALTIME, budget = null)->void:
	shadow_mode=selected_shadows
	quality=render_quality
	environment=env
	sun=key
	sun.shadow_enabled=shadow_mode==LaunchOptions.Shadows.REALTIME
	field=terrain
	landscape=base
	seed_value=seed_id
	biome=theme
	name="ValleyAtmosphere"
	var sky:=Sky.new()
	atmosphere=ProceduralSkyMaterial.new()
	atmosphere.sun_angle_max=16.0
	sky.sky_material=atmosphere
	environment.sky=sky
	environment.background_mode=Environment.BG_SKY
	environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	environment.volumetric_fog_enabled=false
	environment.tonemap_mode=Environment.TONE_MAPPER_FILMIC
	environment.adjustment_enabled=true
	environment.adjustment_contrast=1.12
	environment.adjustment_saturation=1.03
	var rng:=RandomNumberGenerator.new()
	rng.seed=seed_id ^ 0x4d495354
	wind=Vector2(.012,rng.randf_range(-.008,.008))
	if theme!=4:
		_make_mist(rng)
		_make_weather(rng)
	set_phase(seeded_phase(seed_id) if override<0 else override)
	if shadow_mode==LaunchOptions.Shadows.BAKED:
		if budget:
			baked_result = await Baked.bake_covered(field, sun, field.get_parent(), budget)
			if not budget.current(): return
		else:
			baked_result = Baked.bake(field, sun, field.get_parent())
		phase_locked=true
	Prefs.events.ui_motion_changed.connect(_motion_changed)
	Prefs.events.battle_vfx_changed.connect(_effects_changed)
	_refresh_effects()

func set_phase(index:int)->void:
	if phase_locked:return
	phase=clampi(index,0,2)
	current_recipe=recipe(seed_value,biome,landscape,phase)
	var r:=current_recipe
	sun.rotation_degrees=Vector3(r.pitch,r.yaw,0)
	sun.light_color=r.sun
	var mobile:=RenderingServer.get_current_rendering_method()!="gl_compatibility"
	# Paired desert captures showed that Mobile's top luminance decile was
	# ~19% lower, while its shadow decile was already ~12% brighter. Lift the
	# direct sun and maintain shadow depth rather than applying a grey wash.
	sun.light_energy=float(r.sun_energy)*(1.66 if mobile else 1.0)
	sun.directional_shadow_max_distance=110.0 if quality==null else quality.shadow_distance
	if quality!=null:
		sun.directional_shadow_mode=DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		sun.directional_shadow_split_1=.28
	sun.shadow_bias=.075
	sun.shadow_normal_bias=.68
	atmosphere.sky_top_color=r.sky
	atmosphere.sky_horizon_color=r.horizon
	atmosphere.ground_bottom_color=Color(r.horizon).darkened(.68)
	atmosphere.ground_horizon_color=r.horizon
	environment.ambient_light_color=r.ambient
	# Compatibility roughly matches the original visual preview; Mobile's
	# physically shaded material pipeline needed a modest fill/exposure lift.
	# Barren moon midday has no atmosphere and needs a small readability floor.
	environment.ambient_light_energy=maxf(.215,float(r.ambient_energy)+(-.01 if mobile else 0.0))
	environment.tonemap_exposure=float(r.exposure)+(.18 if mobile else 0.0)
	environment.adjustment_saturation=1.12 if mobile else 1.03
	environment.fog_enabled=float(r.fog_strength)>0
	environment.fog_mode=Environment.FOG_MODE_DEPTH
	environment.fog_depth_begin=DEPTH_BEGIN+lens_haze_offset
	environment.fog_depth_end=DEPTH_END+lens_haze_offset
	environment.fog_depth_curve=1.25
	environment.fog_density=float(r.fog_strength)
	environment.fog_light_color=Color(r.ambient).lerp(Color(r.horizon),.28)
	environment.fog_light_energy=.77
	environment.fog_sun_scatter=float(r.scatter)
	environment.fog_aerial_perspective=.06
	environment.fog_sky_affect=.25
	environment.fog_height_density=0.0
	var tint:=Color(r.ambient).lerp(Color(r.horizon),.50)
	match biome:
		0:tint=tint.lerp(Color("d5e8f1"),.52)
		1:tint=tint.lerp(Color("cba477"),.48)
		2:tint=tint.lerp(Color("a28478"),.36)
		5:tint=tint.lerp(Color("9bb5be"),.32)
	mist_tint=tint
	for m in mist_materials:
		m.set_shader_parameter("mist_color",tint)
		m.set_shader_parameter("sun_color",r.sun)
		m.set_shader_parameter("density",r.mist)
		m.set_shader_parameter("light_direction",Vector2(cos(deg_to_rad(r.yaw)),sin(deg_to_rad(r.yaw))))
	for m in weather_materials:
		var color:=_weather_color()
		m.set_shader_parameter("col_core",color.lightened(.20))
		m.set_shader_parameter("col_yellow",color.lerp(Color(r.sun),.18))

# A long lens moves the eye backwards without moving the battlefield.
# Shift both bounds together so atmospheric depth reflects the scene,
# not the artificial dolly used to emulate an isometric projection.
func set_view_lens(fov:float, reference_fov:float, focus_distance:float)->void:
	var ratio:=tan(deg_to_rad(fov*.5))/maxf(.001,tan(deg_to_rad(reference_fov*.5)))
	var offset:=maxf(0.0,focus_distance*(1.0-minf(1.0,ratio)))
	if absf(offset-lens_haze_offset)<.05 and not is_zero_approx(offset):return
	if is_equal_approx(offset,lens_haze_offset):return
	lens_haze_offset=offset
	environment.fog_depth_begin=DEPTH_BEGIN+offset
	environment.fog_depth_end=DEPTH_END+offset


func _motion_changed(_index:int)->void:
	_refresh_effects()

func _effects_changed(_enabled:bool)->void:
	_refresh_effects()

func _refresh_effects()->void:
	var enabled:=Prefs.battle_vfx()
	var moving:=Prefs.ui_motion()>0
	for m in mist_materials:m.set_shader_parameter("motion",1.0 if moving else 0.0)
	for child in get_children():
		if child is MeshInstance3D:child.visible=enabled
	for i in emitters.size():
		var emitter:=emitters[i]
		var on_screen:=weather_notifiers.is_empty() or weather_notifiers[i].is_on_screen()
		emitter.emitting=enabled and moving and on_screen
		emitter.visible=enabled and moving and on_screen

func _weather_color()->Color:
	return [Color("e2f5ff"),Color("e4b779"),Color("ff9856"),Color("dceab4"),Color.TRANSPARENT,Color("9ceee4")][biome]

func _make_mist(rng:RandomNumberGenerator)->void:
	# Two strips on either side of the active approaches, independent of
	# camera orbit. Keep centres outside roads and cabin footprints.
	var budget:=6 if quality==null else roundi(6*quality.atmosphere_density)
	# Keep symmetric pairs, retaining the volcanic ash curtains as budget allows.
	var order:=[1,4,0,3,2,5] if biome==2 else [0,3,2,5,1,4]
	for i in 6:
		var x:float=-47.0+float(i%3)*36.0+rng.randf_range(-5,5)
		var z:float=(-1.0 if i<3 else 1.0)*rng.randf_range(24.0,37.0)
		var h:float=field.height_at(x,z)
		var m:=ShaderMaterial.new()
		m.shader=MistShader
		m.set_shader_parameter("noise_tex",NOISE_TEX)
		m.set_shader_parameter("phase_offset",rng.randf())
		m.set_shader_parameter("wind",wind)
		m.set_shader_parameter("motion",0.0 if Prefs.ui_motion()==0 else 1.0)
		var quad:=QuadMesh.new()
		quad.size=Vector2(rng.randf_range(20.0,31.0),rng.randf_range(7.5,13.0))
		var sheet:=MeshInstance3D.new()
		sheet.name="LocalMist%d"%i
		sheet.mesh=quad
		sheet.material_override=m
		sheet.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sheet.rotation_degrees=Vector3(-90.0,rng.randf_range(-12,12),rng.randf_range(-13,13))
		sheet.position=Vector3(x,h+1.9,z)
		if biome==2 and i%3==1:
			# Two taller ash curtains rise away from playable lanes; no lights,
			# screen texture, depth copy or volumetric raymarch.
			quad.size=Vector2(12.0,13.0)
			sheet.rotation_degrees=Vector3(0.0,30.0+rng.randf_range(-18,18),-13.0)
			sheet.position.y=h+5.0
		if order.find(i)>=budget:
			sheet.free()
			continue
		if quality!=null:
			sheet.visibility_range_end=105.0
			sheet.visibility_range_end_margin=8.0
		add_child(sheet)
		mist_materials.append(m)

func _make_weather(rng:RandomNumberGenerator)->void:
	var counts:=[55,45,38,28,0,35]
	var count:=int(counts[biome]) if quality==null else roundi(counts[biome]*quality.atmosphere_density)
	if count<=0:return
	var drift:Vector3=[Vector3(.68,-1,.29),Vector3(1,-.12,.32),Vector3(.32,1,.20),Vector3(.9,-.35,.17),Vector3.ZERO,Vector3(.7,.5,.20)][biome]
	var size:float=[.20,.26,.23,.14,0,.18][biome]
	var speed:float=[2.6,4.2,1.5,1.25,0,1.25][biome]
	for i in 3:
		var x:float=-28+30*i+rng.randf_range(-4,4)
		var z:float=[-16,3,18][i]
		var particle:=CPUParticles3D.new()
		particle.name="LocalWeather%d"%i
		particle.amount=count
		particle.lifetime=5.0
		particle.preprocess=5.0 if quality==null else 1.5
		particle.fixed_fps=24 if quality==null else 16
		particle.local_coords=false
		particle.emission_shape=CPUParticles3D.EMISSION_SHAPE_BOX
		particle.emission_box_extents=Vector3(12,4.2,9)
		particle.position=Vector3(x,field.height_at(x,z)+5.0,z)
		particle.direction=drift.normalized()
		particle.spread=15
		particle.gravity=Vector3.ZERO
		particle.initial_velocity_min=speed*.65
		particle.initial_velocity_max=speed
		particle.scale_amount_min=.65
		particle.scale_amount_max=1.35
		var age:=Gradient.new()
		age.colors=PackedColorArray([Color.BLACK,Color.WHITE])
		particle.color_ramp=age
		var mat:=ShaderMaterial.new()
		mat.shader=FlakeShader
		mat.set_shader_parameter("noise_tex",NOISE_TEX)
		mat.set_shader_parameter("opacity",.55 if biome==1 else .68)
		mat.set_shader_parameter("glow",.75 if biome==2 else (.35 if biome==5 else .10))
		mat.set_shader_parameter("sway",.10)
		var quad:=QuadMesh.new()
		quad.size=Vector2.ONE*size;quad.material=mat
		particle.mesh=quad
		particle.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(particle)
		particle.emitting=Prefs.ui_motion()>0
		emitters.append(particle)
		weather_materials.append(mat)
		if quality!=null:
			particle.visibility_range_end=105.0
			particle.visibility_range_end_margin=8.0
			var notifier:=VisibleOnScreenNotifier3D.new()
			notifier.position=particle.position
			# Include the maximum drift across a particle lifetime.
			notifier.aabb=AABB(Vector3(-25,-14,-25),Vector3(50,28,50))
			add_child(notifier)
			weather_notifiers.append(notifier)
			notifier.screen_entered.connect(_refresh_effects)
			notifier.screen_exited.connect(_refresh_effects)
