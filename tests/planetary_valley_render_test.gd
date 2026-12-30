extends SceneTree
## One actual developer battlefield through either renderer; keep the heavy
## multi-seed geometry / rules checks in the headless suite.
const Assault=preload("res://scenes/prototypes/planetary_assault.tscn")
const Prefs=preload("res://scripts/ui/menu_preferences.gd")
const MobileQuality=preload("res://resources/planetary_valley_mobile.tres")
const Occlusion=preload("res://scripts/prototypes/planetary_camera_occlusion.gd")
const Options=preload("res://scripts/prototypes/planetary_valley_launch_options.gd")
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
	if DisplayServer.get_name()!="headless":
		await verify_dither_mask()
	var host=Assault.instantiate()
	host.assault_seed=44
	host.environment_index=9
	host.daylight_override=2
	host.valley_quality=MobileQuality
	host.valley_shadow_override=Options.Shadows.REALTIME
	root.add_child(host)
	for i in 3: await process_frame
	check(host.tactical.safe_area.size.y>60.0,"Short landscape keeps a real unobstructed central combat region")
	check(not host.allocation_button.get_global_rect().intersects(host.tray.get_global_rect()),"Short landscape keeps the allocation launcher clear of cards")
	host.tactical.pitch=40.0;host.tactical.yaw=-12;host.tactical.zoom=.85;host.tactical.initialized=false
	var c:Node3D=host.daylight_controller
	var field:Node3D=host.terrain.valley
	check(c.biome==1 and c.phase==2 and field.road_meshes.size()>15,"Actual seeded desert dusk prototype")
	var viewport:Viewport=host.camera.get_viewport()
	check(is_equal_approx(viewport.scaling_3d_scale,MobileQuality.render_scale),"Actual valley viewport uses mobile budget")
	check(viewport.size==Vector2i(host.map_container.size),"3D scaling preserves native HUD and camera projection coordinates")
	var method:=RenderingServer.get_current_rendering_method()
	var mobile:=method!="gl_compatibility"
	check(is_equal_approx(c.sun.light_energy,float(c.current_recipe.sun_energy)*(1.66 if mobile else 1.0)),"Renderer-specific direct-light calibration is active")
	check(is_equal_approx(c.environment.ambient_light_energy,maxf(.215,float(c.current_recipe.ambient_energy)+(-.01 if mobile else 0.0))),"Calibrated fill preserves shadow depth")
	check(is_equal_approx(c.environment.adjustment_saturation,1.12 if mobile else 1.03),"Renderer-specific grade is active")
	if DisplayServer.get_name()!="headless":
		if not OS.get_cmdline_user_args().is_empty():check(method==OS.get_cmdline_user_args()[0],"Requested renderer active without fallback")
		await RenderingServer.frame_post_draw
		var target:Vector3=field.curves[1].sample_baked(field.curves[1].get_baked_length()*.4)
		var point:Vector2=host.camera.unproject_position(target)*host.map_container.size/Vector2(viewport.size)
		check(host.tactical.lane_at(point)==1,"Scaled rendering preserves projected lane picking")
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
		# Verify the mobile emitter notifier can run weather in the actual
		# visible scene, and that accessibility/VFX toggles take precedence.
		Prefs.set_ui_motion(1)
		for i in 3:await RenderingServer.frame_post_draw
		check(c.emitters.any(func(e):return e.emitting),"Mobile weather runs inside the visible battlefield")
		Prefs.set_battle_vfx(false)
		check(c.emitters.all(func(e):return not e.emitting and not e.visible),"Battle VFX Off stops mobile weather")
		check(c.get_children().all(func(n):return not n.visible if n is MeshInstance3D else true),"Battle VFX Off hides mobile mist")
		Prefs.set_battle_vfx(true);Prefs.set_ui_motion(0)
	host.free()
	await verify_persistent_telemetry()
	if DisplayServer.get_name()!="headless":
		# Same seed, time, camera and mobile profile; change only shadow mode.
		var baked=Assault.instantiate()
		baked.assault_seed=44
		baked.environment_index=9
		baked.daylight_override=2
		baked.valley_quality=MobileQuality
		baked.valley_shadow_override=Options.Shadows.BAKED
		root.add_child(baked)
		await process_frame
		baked.tactical.pitch=40.0;baked.tactical.yaw=-12;baked.tactical.zoom=.85;baked.tactical.initialized=false
		for i in 3:await RenderingServer.frame_post_draw
		var b_view:Viewport=baked.camera.get_viewport()
		check(not baked.daylight_controller.sun.shadow_enabled and b_view.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)==0,"Baked battlefield uses zero real-time shadow draws")
		check(baked.daylight_controller.baked_result.shaded_pixels>0,"Baked static shadows are populated")
		check(baked.daylight_controller.baked_result.checkpoint_casters>0,"Rendered bake includes checkpoint buildings outside terminal base subtree")
		var image:=root.get_texture().get_image()
		check(image!=null and not image.is_empty(),"Actual baked battlefield rendered")
		if image!=null and not image.is_empty():
			var hues:Dictionary={}
			for y in range(int(image.get_height()*.12),int(image.get_height()*.64),8):
				for x in range(int(image.get_width()*.08),int(image.get_width()*.92),8):
					hues[image.get_pixel(x,y).to_html(false)]=true
			check(hues.size()>80,"Baked shading retains terrain color detail")
			check(image.save_png("res://.godot/testlogs/planetary-valley-baked-"+method+".png")==OK,"Comparable baked frame captured")
		root.content_scale_size = Vector2i(1608,720)
		root.size = Vector2i(1608,720)
		for i in 3: await process_frame
		check(baked.lane_stack.get_global_rect().position.y < 48.0,"Ultrawide lanes sit near top")
		check(not baked.lane_stack.get_global_rect().intersects(baked.resource_rows.player.heading.get_parent().get_global_rect()) and not baked.lane_stack.get_global_rect().intersects(baked.resource_rows.enemy.heading.get_parent().get_global_rect()),"Lane strip and reserve panels have separate regions")
		check(not baked.allocation_button.get_global_rect().intersects(baked.tray.get_global_rect()),"Lower allocation shares no card space")
		Prefs.set_ui_motion(0)
		baked.tactical.reset_view()
		baked.tactical.update_view(1.0)
		for i in 2: await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png("res://.godot/testlogs/planetary-mobile-before-"+method+".png")==OK,"Current desktop-style view at phone aspect captured")
		Prefs.set_ui_motion(1)
		for i in 3: await RenderingServer.frame_post_draw
		check(baked.cards.all(func(card): return not card.visible or (is_equal_approx(card._pose_angle, preload("res://resources/presentation/battle_interface.tres").hand_lean) and card.material != null and card.material == card._projected_material)),"Visible cards use actual starship perspective at normal UI motion")
		for lane in [1,0]:
			baked._select_lane(lane)
			baked.tactical.focus_lane(lane)
			baked.tactical.update_view(1.0)
			for i in 3: await RenderingServer.frame_post_draw
			var blocked: Array[Rect2]=baked.tactical.occupied_rects()
			blocked.append_array(baked._hud_rects())
			var visible_readouts: Array[Rect2]=baked.tactical.update_formation_readouts(blocked)
			check(visible_readouts.size()>=2 and baked.tactical.formation_readouts[lane].player.visible
				and baked.tactical.formation_readouts[lane].enemy.visible, "Both selected formation indicators fit with any other visible lanes")
			for a in range(visible_readouts.size()):
				for b in range(a + 1, visible_readouts.size()):
					check(not visible_readouts[a].intersects(visible_readouts[b]), "Projected formation indicators never overlap")
			await RenderingServer.frame_post_draw
			var polish_image := root.get_texture().get_image()
			check(polish_image.save_png("res://.godot/testlogs/planetary-assault-hud-"+method+"-lane"+str(lane)+".png")==OK,"Ultrawide selected-lane HUD screenshot")
		await verify_occlusion(baked, method)
		# Capture a presentation-only checkpoint fixture so the background fill
		# can be visually reviewed at 1/3, 2/3 and secured without changing rules.
		var preview_fronts: Array[Dictionary]=baked.model.lane_views()
		var preview_distances: Array[float]=[]
		for i in range(3):
			preview_distances.append(float(baked.groups[i].player.get_meta("road_distance")))
			preview_fronts[i].conquered=i+1
			baked.groups[i].player.set_meta("road_distance",baked.terrain.engagement_distance(i,i+1))
		preview_fronts[2].status="secured"
		baked.tactical.sync(preview_fronts,1,-1,Color.WHITE,false)
		await RenderingServer.frame_post_draw
		var progress_image:=root.get_texture().get_image()
		check(progress_image.save_png("res://.godot/testlogs/planetary-assault-progress-"+method+".png")==OK,"Checkpoint progress preview captured at different completion states")
		for i in range(3): baked.groups[i].player.set_meta("road_distance",preview_distances[i])
		baked._refresh(false)
		var test_card=preload("res://cards/12_laser_burst.tres")
		baked.model.hands.player.cards[0]=test_card
		baked.model.shared.player[test_card.family]=50
		baked._refresh(false)
		baked._player_order(0,false)
		await RenderingServer.frame_post_draw
		check(is_instance_valid(baked.card_motion.action_card) and baked.card_motion.action_card.name=="PressedCard" and not baked.feedback.overlay.visible,"Actual card play uses same in-slot activation as regular combat")
		var action_image := root.get_texture().get_image()
		check(action_image.save_png("res://.godot/testlogs/planetary-assault-card-"+method+".png")==OK,"Actual shared card activation screenshot")
		baked._restart()
		await process_frame
		baked.free()
		# Exact same desert seed, lighting and renderer as the before image,
		# but exercise the actual phone-only presentation at startup.
		Prefs.set_ui_motion(0)
		var phone=Assault.instantiate()
		phone.assault_seed=44
		phone.environment_index=9
		phone.daylight_override=2
		phone.valley_quality=MobileQuality
		phone.valley_shadow_override=Options.Shadows.BAKED
		phone.mobile_engagement_view=true
		root.add_child(phone)
		for i in 3: await process_frame
		check(phone.tactical.engagement_focused and phone.tactical.zoom>=2.7,"Phone starts focused on central engagement")
		var group:Node3D=phone.groups[1].player
		var contacts:=group.get_node("BakedContactShadows") as MultiMeshInstance3D
		var actual_pose:=contacts.multimesh.get_instance_transform(0)
		var expected_pose:=preload("res://scripts/prototypes/planetary_valley_baked_shadows.gd").contact_pose(group,phone.terrain.valley,group.get_child(0))
		check(actual_pose.is_equal_approx(expected_pose),"Rendered contact batch uses actual sun-aligned projected transform")
		for lane in [1,0,2]:
			phone.lane_buttons[lane].pressed.emit()
			phone.tactical.update_view(1.0)
			for i in 2: await RenderingServer.frame_post_draw
			var occupied:Array[Rect2]=phone.tactical.occupied_rects()
			occupied.append_array(phone._hud_rects())
			var instruments:Array[Rect2]=phone.tactical.update_formation_readouts(occupied)
			check(instruments.size()>=2 and phone.tactical.formation_readouts[lane].player.visible and phone.tactical.formation_readouts[lane].enemy.visible,"Both mobile formation telemetry instruments remain visible")
			check(phone.tactical.formation_readouts[lane].player.health_ink()==phone.tactical.formation_readouts[lane].player.CYAN and phone.tactical.formation_readouts[lane].enemy.health_ink()==phone.tactical.formation_readouts[lane].enemy.RED,"Projected faction colors match the command strip")
			var lane_rects: Array[Rect2]=phone.tactical.occupied_rects()
			check(lane_rects.size()==5,"Three lane command targets and both cycling arrows remain independently selectable")
			for a in range(lane_rects.size()):
				for b in range(a + 1,lane_rects.size()):
					check(not lane_rects[a].intersects(lane_rects[b]), "Lane controls do not overlap")
			await RenderingServer.frame_post_draw
			var capture:=root.get_texture().get_image()
			for side in ["player", "enemy"]:
				var rect: Rect2=phone.tactical.formation_readouts[lane][side].get_global_rect()
				var ratio: Vector2=Vector2(capture.get_size())/Vector2(phone.size)
				var colored:=0
				# Inspect the actual bottom health rail, not the blue shields.
				for y in range(int((rect.position.y+rect.size.y*.7)*ratio.y),int((rect.end.y-3.0)*ratio.y)):
					for x in range(int((rect.position.x+9.0)*ratio.x),int((rect.end.x-9.0)*ratio.x)):
						var pixel:=capture.get_pixel(x,y)
						var matches := (pixel.g>pixel.r+.18 and pixel.b>pixel.r+.12) if side=="player" else (pixel.r>pixel.g+.30 and pixel.r>pixel.b+.25)
						if matches:
							colored+=1
				check(colored>10,"Rendered "+side+" hull rail has distinct faction contrast")
			if lane==1:
				# Verify paint on vehicle bodies, distinct from telemetry or outlines.
				var viewport_scale:Vector2=phone.map_container.size/phone.camera.get_viewport().get_visible_rect().size
				var image_scale:Vector2=Vector2(capture.get_size())/Vector2(phone.size)
				for side in ["player","enemy"]:
					var paint_pixels:=0
					for k in 6:
						var unit:Node3D=phone.groups[lane][side].get_child(k)
						var center:Vector2=(phone.map_container.get_global_transform()*(phone.camera.unproject_position(unit.to_global(Vector3(0,.35,0)))*viewport_scale))*image_scale
						for yy in range(maxi(0,int(center.y)-4),mini(capture.get_height(),int(center.y)+5)):
							for xx in range(maxi(0,int(center.x)-5),mini(capture.get_width(),int(center.x)+6)):
								var pix:=capture.get_pixel(xx,yy)
								var painted := (pix.g>pix.r+.12 and pix.b>pix.r+.10) if side=="player" else (pix.r>pix.g+.23 and pix.r>pix.b+.20)
								if painted: paint_pixels+=1
					check(paint_pixels>12,"Actual "+side+" rover body paint is visible ("+str(paint_pixels)+" pixels)")
			check(capture.save_png("res://.godot/testlogs/planetary-mobile-engagement-"+method+"-lane"+str(lane)+".png")==OK,"Actual selected lane close-up captured")
		phone.overview_button.pressed.emit()
		phone.tactical.update_view(1.0)
		for i in 2: await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png("res://.godot/testlogs/planetary-mobile-overview-"+method+".png")==OK,"Actual mobile map overview captured")
		var overview_blocked: Array[Rect2] = phone.tactical.occupied_rects()
		overview_blocked.append_array(phone._hud_rects())
		var overview_readouts: Array[Rect2] = phone.tactical.update_formation_readouts(overview_blocked)
		check(overview_readouts.size() == 6, "Mobile overview shows all six living formations simultaneously")
		phone.tactical.lane_arrows[1].pressed.emit()
		check(phone.selected == 0 and phone.tactical.engagement_lane == 0, "Mobile arrow wraps from south to north and moves the camera to the selected lane")

		phone.lane_buttons[1].pressed.emit()
		phone.isometric_button.pressed.emit()
		phone.tactical.update_view(1.0)
		for i in 2: await RenderingServer.frame_post_draw
		check(phone.tactical.isometric_view and is_equal_approx(phone.camera.fov,phone.tactical.ISO_FOV),"ISO profile uses near-orthographic long lens")
		check(phone.daylight_controller.lens_haze_offset>10.0,"ISO view adjusts real scene fog bounds for the long lens")
		check(Occlusion.ground_clearance(phone.terrain.valley,phone.camera.global_position)>=Occlusion.CAMERA_CLEARANCE-.001,"ISO lens remains clear on actual seeded landscape")
		check(root.get_texture().get_image().save_png("res://.godot/testlogs/planetary-mobile-iso-"+method+"-lane1.png")==OK,"Actual ISO close-up captured")
		phone.overview_button.pressed.emit()
		phone.tactical.update_view(1.0)
		for i in 2: await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png("res://.godot/testlogs/planetary-mobile-iso-"+method+"-overview.png")==OK,"Actual ISO overview captured")
		phone.isometric_button.pressed.emit()
		phone.tactical.update_view(1.0)
		check(is_equal_approx(phone.camera.fov,phone.tactical.CANYON_FOV),"Original camera lens restored")
		for i in 2: await RenderingServer.frame_post_draw
		check(is_zero_approx(phone.daylight_controller.lens_haze_offset),"Perspective restores original fog range")
		phone.free()
	print("Planetary Valley Render: %d checks, %d failures"%[checks,failures])
	quit(1 if failures>0 else 0)

# Exercise the real phone-only presentation at both supported aspect sizes,
# even headless. Geometry and interaction checks do not claim phone rendering.
func verify_persistent_telemetry() -> void:
	for dimensions in [Vector2i(804, 360), Vector2i(1608, 720)]:
		root.content_scale_size = dimensions
		root.size = dimensions
		var phone = Assault.instantiate()
		phone.assault_seed = 44
		phone.environment_index = 9
		phone.daylight_override = 2
		phone.valley_quality = MobileQuality
		phone.valley_shadow_override = Options.Shadows.BAKED
		phone.mobile_engagement_view = true
		root.add_child(phone)
		for frame in 3: await process_frame
		for lane in [1, 0, 2]:
			phone.lane_buttons[lane].pressed.emit()
			phone.tactical.update_view(1.0)
			await process_frame
			var occupied: Array[Rect2] = phone.tactical.occupied_rects()
			occupied.append_array(phone._hud_rects())
			var readouts: Array[Rect2] = phone.tactical.update_formation_readouts(occupied)
			check(phone.tactical.formation_readouts[lane].player.visible and phone.tactical.formation_readouts[lane].enemy.visible,
				"Close view shows both living formations on lane %d at %s" % [lane, dimensions])
			for rect in readouts:
				check(not occupied.any(func(other): return other.intersects(rect)), "Close-view readout does not cover HUD")
		phone.overview_button.pressed.emit()
		phone.tactical.update_view(1.0)
		await process_frame
		var blocked: Array[Rect2] = phone.tactical.occupied_rects()
		blocked.append_array(phone._hud_rects())
		var overview: Array[Rect2] = phone.tactical.update_formation_readouts(blocked)
		check(overview.size() == 6, "All six living formations have visible telemetry at %s" % dimensions)
		for a in range(overview.size()):
			check(not blocked.any(func(other): return other.intersects(overview[a])), "Overview readout protects HUD")
			for b in range(a + 1, overview.size()):
				check(not overview[a].intersects(overview[b]), "Overview readout protects other units")
		var arrows: Array[Button] = phone.tactical.lane_arrows
		for arrow in arrows:
			var map_rect: Rect2 = phone.map_container.get_global_rect()
			check(map_rect.encloses(arrow.get_global_rect()) and arrow.size.x >= 48.0 and arrow.size.y >= 48.0,
				"Lane arrow remains a usable in-frame target")
		# Dispatch a real viewport click to the control instead of invoking
		# the selection helper directly. Camera and card targeting agree.
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.position = arrows[1].get_global_rect().get_center()
		click.pressed = true
		root.push_input(click, true)
		click.pressed = false
		root.push_input(click, true)
		await process_frame
		check(phone.selected == 0 and phone.tactical.engagement_lane == 0 and phone.lane_buttons[0].button_pressed,
			"Actual next-arrow click wraps south to north without selecting the map")
		phone.free()
		await process_frame
	# Validate compact safe-slot repacking for genuinely cramped seeds:
	# all on-screen units get a nonoverlapping readout, even with no room
	# near their original projections.
	root.content_scale_size = Vector2i(804, 360)
	root.size = Vector2i(804, 360)
	for biome in range(6):
		var short = Assault.instantiate()
		short.assault_seed = 44 + biome * 19
		short.environment_index = 7 + biome
		short.valley_quality = MobileQuality
		short.valley_shadow_override = Options.Shadows.BAKED
		short.mobile_engagement_view = true
		root.add_child(short)
		for frame in 3: await process_frame
		short.tactical.show_overview()
		short.tactical.update_view(1.0)
		await process_frame
		var occupied: Array[Rect2] = short.tactical.occupied_rects()
		occupied.append_array(short._hud_rects())
		var bars: Array[Rect2] = short.tactical.update_formation_readouts(occupied)
		check(bars.size() == 6, "All six formations have a safe readout in cramped biome %d" % biome)
		for lane in range(3):
			for side in ["player", "enemy"]:
				var widget = short.tactical.formation_readouts[lane][side]
				check(widget.visible and widget.shield_icon_count() == ceili(float(widget.armor) / 2.0),
					"Compact readout preserves one armor pip per two armor")
				if widget.armor % 2 == 1:
					check(widget.shield_fraction(widget.shield_icon_count() - 1) == .5, "Odd armor remains a half pip")
		for a in range(bars.size()):
			check(not occupied.any(func(other): return other.intersects(bars[a])), "Cramped readout protects HUD")
			for b in range(a + 1, bars.size()):
				check(not bars[a].intersects(bars[b]), "Cramped readouts stay separate")
		short.free()
		await process_frame


# Exercise the exact shared shader include at constant coverage. This
# small isolated target verifies spatial density and stability independently
# of the terrain, camera, textures, and lighting involved in verify_occlusion.
func verify_dither_mask() -> void:
	var probe := SubViewport.new()
	probe.size = Vector2i(64, 64)
	probe.disable_3d = true
	probe.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(probe)
	var panel := ColorRect.new()
	panel.size = Vector2(probe.size)
	probe.add_child(panel)
	var shader := Shader.new()
	shader.code = """shader_type canvas_item;
#include "res://scripts/prototypes/planetary_cutaway.gdshaderinc"
uniform float coverage = 0.5;
void fragment() {
	float mask = coverage > planetary_cutaway_threshold(FRAGCOORD.xy) ? 1.0 : 0.0;
	COLOR = vec4(vec3(mask), 1.0);
}
"""
	var material := ShaderMaterial.new()
	material.shader = shader
	panel.material = material
	for count in range(5):
		material.set_shader_parameter("coverage", float(count) * .25)
		await RenderingServer.frame_post_draw
		var mask := probe.get_texture().get_image()
		check(mask != null and not mask.is_empty(), "Dither probe rendered at coverage %d/4" % count)
		if mask == null or mask.is_empty(): continue
		var exact := 0
		var diagonal := 0
		for y in range(0, mask.get_height() - 1, 2):
			for x in range(0, mask.get_width() - 1, 2):
				var revealed := 0
				for dy in 2:
					for dx in 2:
						if mask.get_pixel(x + dx, y + dy).r > .5:
							revealed += 1
				if revealed == count: exact += 1
				if mask.get_pixel(x, y).r > .5: diagonal += 1
		var quads := (mask.get_width() >> 1) * (mask.get_height() >> 1)
		check(exact == quads, "Every 2x2 quad has exact %d/4 single-pixel coverage (%d/%d)" % [count, exact, quads])
		if count == 2:
			check(diagonal > quads / 4 and diagonal < quads * 3 / 4,
				"Half coverage varies the local diagonal instead of repeating a checkerboard")
			await RenderingServer.frame_post_draw
			var repeated := probe.get_texture().get_image()
			check(repeated != null and mask.get_data() == repeated.get_data(),
				"Stationary half-fade mask is pixel-identical across frames")
	probe.free()
	await process_frame

# Actual generated landscape plus an authored, instanced rock mesh moved into
# the sightline for a deterministic GPU regression. No model or save changes.
func verify_occlusion(host: Control, method: String) -> void:
	Prefs.set_ui_motion(0)
	var tactical=host.tactical
	var field:Node3D=host.terrain.valley
	var old_yaw:float=tactical.yaw
	var old_pitch:float=tactical.pitch
	var old_zoom:float=tactical.zoom
	var worst:=INF
	var unsafe:=Transform3D.IDENTITY
	var bad_lane:=0
	var bad_yaw:=0.0
	host.set_process(false)
	for lane in 3:
		tactical.focus_lane(lane)
		tactical.zoom=2.8
		tactical.pitch=16.0
		tactical.update_view(1.0)
		var distance:=minf(host.camera.size*.91/(2.0*tan(deg_to_rad(19.0))),62.0/tactical.displayed_zoom)
		for angle in range(-180,180,15):
			var pose:=Occlusion.orbit_pose(tactical.focus,float(angle),16.0,distance,tactical.safe_area.get_center()-tactical.size*.5,tactical.size.y,38.0)
			var clearance:=Occlusion.ground_clearance(field,pose.origin)
			if clearance<worst:
				worst=clearance
				unsafe=pose
				bad_lane=lane
				bad_yaw=float(angle)
	host._select_lane(bad_lane)
	tactical.focus_lane(bad_lane)
	tactical.yaw=bad_yaw
	tactical.update_view(1.0)
	check(worst<0.0,"Reproduced original camera inside actual seeded cliff")
	host.camera.global_transform=unsafe
	tactical.occlusion.reset()
	tactical.update_formation_readouts(host._hud_rects())
	for i in 2: await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png("res://.godot/testlogs/planetary-occluded-before-"+method+".png")==OK,"Captured the original obstructed close-up")
	tactical.update_view(1.0)
	check(Occlusion.ground_clearance(field,host.camera.global_position)>=Occlusion.CAMERA_CLEARANCE-.001,"Corrected same camera stays outside seeded terrain")
	tactical.update_formation_readouts(host._hud_rects())
	for i in 2: await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png("res://.godot/testlogs/planetary-occluded-after-"+method+".png")==OK,"Captured the corrected close-up")
	# Now isolate the fragment cutaway from the camera correction. A real
	# terrain-rock asset, with its normal atlas and cutaway shader, blocks
	# the camera-to-formation ray at an otherwise identical camera pose.
	var batch:MultiMeshInstance3D
	for child in field.get_children():
		if child is MultiMeshInstance3D and str(child.name).begins_with("TerrainRocks"):
			batch=child
			break
	check(is_instance_valid(batch),"Seed contains the imported rock batch")
	if is_instance_valid(batch):
		var camera:Camera3D=host.camera
		# Project a physical troop below its screen-space telemetry, not the
		# readout itself. The test rock is deliberately high contrast so it
		# cannot be mistaken for terrain of similar colour in the pixel probe.
		var sample_target:Vector3=host.groups[bad_lane].player.get_child(0).global_position+Vector3.UP*.30
		var point:Vector2=camera.unproject_position(sample_target)*host.map_container.size/Vector2(camera.get_viewport().size)+host.map_container.get_global_rect().position
		var center:=Vector2i(point)
		var clean:=root.get_texture().get_image()
		var rock:=MeshInstance3D.new()
		rock.mesh=batch.multimesh.mesh
		var material:=rock.mesh.surface_get_material(0).duplicate() as ShaderMaterial
		material.set_shader_parameter("original_albedo", null)
		material.set_shader_parameter("base_color", Color("f000df"))
		material.set_shader_parameter("emission_color", Vector3(.5,.015,.45))
		rock.material_override=material
		var bounds:=rock.mesh.get_aabb()
		var scale_factor:=2.8/maxf(.001,maxf(bounds.size.x,maxf(bounds.size.y,bounds.size.z)))
		rock.scale=Vector3.ONE*scale_factor
		field.add_child(rock)
		rock.global_position=camera.global_position.lerp(sample_target,.50)-bounds.get_center()*scale_factor
		tactical.occlusion.reset()
		for i in 2: await RenderingServer.frame_post_draw
		var blocked:=root.get_texture().get_image()
		blocked.save_png("res://.godot/testlogs/planetary-rock-blocked-"+method+".png")
		# Advance the actual shader through a normal-motion mid-fade at a
		# stationary camera, then finish the reveal. This tests that the
		# screen-door fade changes real obstruction pixels, not just a scalar.
		tactical.occlusion.update(camera,field,host.groups,bad_lane,true,.10,false)
		for i in 2: await RenderingServer.frame_post_draw
		var partial:=root.get_texture().get_image()
		check(partial.save_png("res://.godot/testlogs/planetary-rock-mid-fade-"+method+".png")==OK,"Captured the real partially faded obstruction")
		tactical.occlusion.update(camera,field,host.groups,bad_lane,true,.10,false)
		for i in 2: await RenderingServer.frame_post_draw
		var revealed:=root.get_texture().get_image()
		var blocked_difference:=patch_difference(clean,blocked,center)
		var revealed_difference:=patch_difference(clean,revealed,center)
		print("OCCLUSION GPU crop differences: obstructed=",blocked_difference," cutaway=",revealed_difference)
		check(blocked_difference>.025 and revealed_difference<blocked_difference*.65,"Actual rock obscures formation pixels; shader restores the same visible pixels")
		check(revealed.save_png("res://.godot/testlogs/planetary-rock-cutaway-"+method+".png")==OK,"Captured restored sightline through the rock")
		var partial_difference:=patch_difference(clean,partial,center)
		print("OCCLUSION GPU mid-fade difference: ",partial_difference)
		check(partial_difference>revealed_difference+.015 and partial_difference<blocked_difference-.015,"Mid-fade exposes a portion of the previously blocked crop")
		tactical.occlusion.update(camera,field,host.groups,bad_lane,false,.50,false)
		for i in 2: await RenderingServer.frame_post_draw
		var restored:=root.get_texture().get_image()
		check(patch_difference(blocked,restored,center)<blocked_difference*.25,"Foreground obstruction fully restores after leaving close-up")
		rock.free()
	tactical.yaw=old_yaw
	tactical.pitch=old_pitch
	tactical.zoom=old_zoom
	tactical.focus_lane(host.selected)
	tactical.update_view(1.0)
	host.set_process(true)
	Prefs.set_ui_motion(1)

func patch_difference(a: Image,b: Image,center: Vector2i) -> float:
	var difference:=0.0
	var count:=0
	for y in range(maxi(0,center.y-10),mini(a.get_height(),center.y+11)):
		for x in range(maxi(0,center.x-10),mini(a.get_width(),center.x+11)):
			var p:=a.get_pixel(x,y)
			var q:=b.get_pixel(x,y)
			difference+=(absf(p.r-q.r)+absf(p.g-q.g)+absf(p.b-q.b))/3.0
			count+=1
	return difference/maxi(count,1)
