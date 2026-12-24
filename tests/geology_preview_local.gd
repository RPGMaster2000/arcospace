extends SceneTree
const Assault=preload("res://scenes/prototypes/planetary_assault.tscn")
const Prefs=preload("res://scripts/ui/menu_preferences.gd")
const MobileQuality=preload("res://resources/planetary_valley_mobile.tres")
const Options=preload("res://scripts/prototypes/planetary_valley_launch_options.gd")
var failures:=0
var checks:=0
func _initialize():run.call_deferred()
func check(ok:bool,message:String):
	checks+=1
	if not ok:
		failures+=1
		push_error(message)
func shot(label:String):
	for i in 4:await RenderingServer.frame_post_draw
	var im:=root.get_texture().get_image()
	check(im!=null and not im.is_empty(),"Actual battlefield image")
	if im!=null and not im.is_empty():
		check(im.save_png("res://.godot/testlogs/geology-"+label+"-"+RenderingServer.get_current_rendering_method()+".png")==OK,"Captured "+label)
func run():
	root.content_scale_size=Vector2i(1608,720)
	root.size=Vector2i(1608,720)
	DirAccess.make_dir_recursive_absolute("res://.godot/testlogs")
	Prefs.set_skip_cinematics(true);Prefs.set_battle_vfx(true);Prefs.set_ui_motion(0)
	for pair in [[42,7],[43,8],[44,9],[45,7]]:
		var host=Assault.instantiate()
		host.assault_seed=pair[0];host.environment_index=pair[1];host.daylight_override=1
		host.valley_quality=MobileQuality
		host.valley_shadow_override=Options.Shadows.BAKED
		root.add_child(host)
		for i in 3:await process_frame
		var field:Node3D=host.terrain.valley
		check(field.get_meta("geology_pieces",0)>=12,"Actual generated field has rock outcrops")
		check(host.daylight_controller.baked_result.shaded_pixels>0,"Baked shadow mask active")
		host.tactical.show_overview()
		host.tactical.pitch=40;host.tactical.zoom=.86;host.tactical.initialized=false
		host.tactical.update_view(1)
		await shot(str(pair[0])+"-overview")
		host.tactical.focus_lane(0)
		host.tactical.pitch=32;host.tactical.zoom=1.5;host.tactical.initialized=false
		host.tactical.update_view(1)
		await shot(str(pair[0])+"-near")
		host.free()
		await process_frame
	print("Geology visual probe: ",checks," checks, ",failures," failures")
	quit(1 if failures>0 else 0)
