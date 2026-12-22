extends SceneTree
## One actual developer battlefield through either renderer; keep the heavy
## multi-seed geometry / rules checks in the headless suite.
const Assault=preload("res://scenes/prototypes/planetary_assault.tscn")
const Prefs=preload("res://scripts/ui/menu_preferences.gd")
var checks:=0
var failures:=0
func _initialize():run.call_deferred()
func check(ok:bool,message:String):
	checks+=1
	if not ok:
		failures+=1
		push_error(message)
func run():
	root.content_scale_size=Vector2i(804,360)
	root.size=Vector2i(804,360)
	Prefs.set_skip_cinematics(true);Prefs.set_battle_vfx(true);Prefs.set_ui_motion(0)
	var host=Assault.instantiate()
	host.assault_seed=44
	host.environment_index=9
	host.daylight_override=2
	root.add_child(host)
	await process_frame
	host.tactical.pitch=40.0;host.tactical.yaw=-12;host.tactical.zoom=.85;host.tactical.initialized=false
	var c:Node3D=host.daylight_controller
	var field:Node3D=host.terrain.valley
	check(c.biome==1 and c.phase==2 and field.road_meshes.size()>15,"Actual seeded desert dusk prototype")
	var method:=RenderingServer.get_current_rendering_method()
	var mobile:=method!="gl_compatibility"
	check(is_equal_approx(c.sun.light_energy,float(c.current_recipe.sun_energy)*(1.66 if mobile else 1.0)),"Renderer-specific direct-light calibration is active")
	check(is_equal_approx(c.environment.ambient_light_energy,maxf(.215,float(c.current_recipe.ambient_energy)+(-.01 if mobile else 0.0))),"Calibrated fill preserves shadow depth")
	check(is_equal_approx(c.environment.adjustment_saturation,1.12 if mobile else 1.03),"Renderer-specific grade is active")
	if DisplayServer.get_name()!="headless":
		if not OS.get_cmdline_user_args().is_empty():check(method==OS.get_cmdline_user_args()[0],"Requested renderer active without fallback")
		await RenderingServer.frame_post_draw
		var im:=root.get_texture().get_image()
		check(im!=null and not im.is_empty(),"Actual game rendered a nonempty frame")
		if im!=null and not im.is_empty():
			var hues:Dictionary={}
			var low:=1.0;var high:=0.0
			for y in range(int(im.get_height()*.12),int(im.get_height()*.64),8):
				for x in range(int(im.get_width()*.08),int(im.get_width()*.92),8):
					var p:=im.get_pixel(x,y)
					var luma:=p.r*.2126+p.g*.7152+p.b*.0722
					low=minf(low,luma);high=maxf(high,luma)
					hues[p.to_html(false)]=true
			check(hues.size()>80 and high-low>.15,"Terrain, material and sunlight render with actual color variation")
			DirAccess.make_dir_recursive_absolute("res://.godot/testlogs")
			check(im.save_png("res://.godot/testlogs/planetary-valley-"+method+".png")==OK,"Rendered frame captured")
	host.free()
	print("Planetary Valley Render: %d checks, %d failures"%[checks,failures])
	quit(1 if failures>0 else 0)
