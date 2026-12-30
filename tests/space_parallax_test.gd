extends SceneTree
# Rendered regression: checks actual pixels, not just CPU node transforms.
var failures := 0
func check(ok: bool, message: String) -> void:
 if not ok:
  failures += 1
  push_error(message)
func picture() -> Image:
 for i in range(3): await process_frame
 await RenderingServer.frame_post_draw
 return root.get_texture().get_image()
func difference(a: Image, b: Image) -> float:
 var total := 0.0
 for y in range(0,a.get_height(),2):
  for x in range(0,a.get_width(),2):
   var first := a.get_pixel(x,y)
   var second := b.get_pixel(x,y)
   total += absf(first.r-second.r)+absf(first.g-second.g)+absf(first.b-second.b)
 return total/(a.get_width()*a.get_height()*0.75)
func nebula_center(image: Image) -> float:
 var total := 0.0
 var count := 0
 for y in range(image.get_height() * 4 / 10, image.get_height() * 6 / 10, 4):
  for x in range(image.get_width() * 4 / 10, image.get_width() * 6 / 10, 4):
   total += image.get_pixel(x, y).get_luminance()
   count += 1
 return total / maxf(float(count), 1.0)

# Count plateaus in a quiet crop, without stars or a texture masking the contour.
func gradient_sample(image: Image) -> Vector2:
 var equal_neighbors := 0
 var luminance := 0.0
 var samples := 0
 for y in range(image.get_height() / 4, image.get_height() * 3 / 4, 3):
  for x in range(image.get_width() / 4, image.get_width() * 3 / 4, 3):
   var pixel := image.get_pixel(x, y)
   equal_neighbors += int(pixel == image.get_pixel(x + 1, y))
   luminance += pixel.get_luminance()
   samples += 1
 return Vector2(float(equal_neighbors), luminance) / float(samples)

# Sample optical contrast with/without just the analytic stars. Separate
# bright cores from broad haze and require the light to stay within two
# internal render pixels, even at phone-like viewport sizes.
func pinpoint_sample(lit: Image, dark: Image) -> Vector4:
 var samples := 0
 var visible := 0
 var bright := 0
 var compact := 0
 var average := 0.0
 var peak := 0.0
 for y in range(2, lit.get_height() - 2, 2):
  for x in range(2, lit.get_width() - 2, 2):
   var delta := maxf(0.0, lit.get_pixel(x, y).get_luminance() - dark.get_pixel(x, y).get_luminance())
   samples += 1
   average += delta
   peak = maxf(peak, delta)
   if delta > 0.08: visible += 1
   if delta < 0.16: continue
   bright += 1
   var outer := 0.0
   for offset in [Vector2i(-2, 0), Vector2i(2, 0), Vector2i(0, -2), Vector2i(0, 2)]:
    outer = maxf(outer, lit.get_pixel(x + offset.x, y + offset.y).get_luminance()
     - dark.get_pixel(x + offset.x, y + offset.y).get_luminance())
   if outer < 0.07: compact += 1
 return Vector4(float(visible) / samples, average / samples, peak, float(compact) / maxi(1, bright))

func _initialize() -> void: call_deferred("run")
func run() -> void:
 if DisplayServer.get_name()=="headless":
  print("Space parallax pixel checks: skipped without a rendering device")
  quit()
  return
 root.size = Vector2i(960,540)
 var camera := Camera3D.new()
 root.add_child(camera)
 camera.fov = 29
 camera.current = true
 var settings = preload("res://scripts/presentation/star_system/map_settings.gd").new()
 settings.background_layers.clear()
 settings.background_strength = 0
 settings.stardust_density = 160
 var environment = preload("res://scripts/presentation/star_system/space_environment.gd").new()
 root.add_child(environment)
 var rng := RandomNumberGenerator.new()
 rng.seed = 982
 environment.configure(camera,settings,rng)
 for layer in environment.dust: layer.hide()
 var sky: Image = await picture()
 var stationary_sky: Image = await picture()
 check(difference(sky,stationary_sky)==0,"Distant stars remain stable with a stationary camera")
 camera.position += Vector3(3,0,0)
 var moved_sky: Image = await picture()
 var sky_error := difference(sky,moved_sky)
 check(sky_error>0.00001,"Distant starfield must show subtle parallax during camera pan: %f" % sky_error)
 check(settings.starfield_parallax/70.0 < settings.stardust_parallax/14.0,"Distant-star angular motion is weaker than nearby point motion")
 var sky_material: ShaderMaterial = environment.sky.material_override
 # Compare the real rendered star layer with the same sky without stars.
 # This catches a return to nearly invisible subpixel stars independently of dust.
 camera.position = Vector3.ZERO
 sky_material.set_shader_parameter("star_brightness",0.0)
 var unlit_sky: Image = await picture()
 var visible_samples := 0
 var sample_count := 0
 for y in range(0,sky.get_height(),2):
  for x in range(0,sky.get_width(),2):
   sample_count += 1
   var delta := sky.get_pixel(x,y).get_luminance() - unlit_sky.get_pixel(x,y).get_luminance()
   if delta > 0.045: visible_samples += 1
 check(float(visible_samples)/float(sample_count)>0.0007,"Distant stars retain visible contrast against the dark sky: %d samples" % visible_samples)
 sky_material.set_shader_parameter("star_brightness",settings.star_brightness)
 sky_material.set_shader_parameter("parallax",0.0)
 camera.position = Vector3.ZERO
 var infinite_sky: Image = await picture()
 camera.position.x = 3
 var infinite_pan: Image = await picture()
 check(difference(infinite_sky,infinite_pan)<0.0001,"Zero starfield parallax remains a supported calibration setting")
 sky_material.set_shader_parameter("parallax",settings.starfield_parallax)
 var distant := MeshInstance3D.new()
 distant.mesh = BoxMesh.new()
 distant.mesh.size = Vector3.ONE*10
 distant.position = Vector3(3,0,-100)
 var red := StandardMaterial3D.new()
 red.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
 red.albedo_color = Color.RED
 distant.material_override = red
 root.add_child(distant)
 var behind_sphere: Image = await picture()
 var center := behind_sphere.get_pixel(480,270)
 check(center.r>center.g+0.2,"Sky must not occlude objects beyond its geometric radius")
 distant.free()
 environment.sky.hide()
 for layer in environment.dust: layer.show()
 camera.position = Vector3.ZERO
 var dots: Image = await picture()
 var still: Image = await picture()
 check(difference(dots,still)==0,"White points remain pixel-stable while stationary")
 camera.position.x = 3
 var panned: Image = await picture()
 var pan_error := difference(dots,panned)
 check(pan_error>0.00001,"White points visibly move under camera pan: %f" % pan_error)
 camera.position.z = 2
 var zoomed: Image = await picture()
 check(difference(panned,zoomed)>0.00001,"White points show depth change during zoom")
 print("Space parallax pixels: sky pan difference %.8f; debris pan difference %.8f; %d failures" % [sky_error,pan_error,failures])
 environment.free()
 # Check real CC0 pixels in the opaque Starfront sky on both rendering backends.
 camera.transform = Transform3D.IDENTITY
 rng.seed = 982
 var bold = preload("res://scripts/presentation/star_system/space_environment.gd").new()
 root.add_child(bold)
 bold.configure(camera, settings, rng, null, 1.0, {}, true)
 for layer in bold.dust: layer.hide()
 var bold_sky: ShaderMaterial = bold.sky.material_override
 var punctuated: Image = await picture()
 var stable_sky: Image = await picture()
 check(difference(punctuated, stable_sky) == 0.0, "Punctuated sky and fine star cores do not flicker on a fixed camera")
 camera.look_at(Vector3(-0.15, -0.50, -0.86))
 var soft_default: Image = await picture()
 bold_sky.set_shader_parameter("atmosphere_grade", Vector4(0.0, 0.0, 0.0, 1.0))
 var no_cloud: Image = await picture()
 check(difference(soft_default, no_cloud) > 0.003, "The default cloud has visible shape without changing the fine stars")
 bold_sky.set_shader_parameter("atmosphere_grade", Vector4.ONE)
 check(difference(soft_default, await picture()) == 0.0, "Restoring the production cloud is pixel stable")
 var sky_star_brightness: float = bold_sky.get_shader_parameter("star_brightness")
 var original_size := root.size
 for phone_size in [Vector2i(804, 360), Vector2i(1608, 720)]:
  root.size = phone_size
  var lit := await picture()
  bold_sky.set_shader_parameter("star_brightness", 0.0)
  var dark := await picture()
  bold_sky.set_shader_parameter("star_brightness", sky_star_brightness)
  var points := pinpoint_sample(lit, dark)
  print("Starfront stars %s: contrast fraction, mean lift, peak, compact ratio %s" % [phone_size, points])
  check(points.x > 0.00035 and points.x < 0.045 and points.z > 0.22,
   "Granular stars retain distinct bright pinpoints rather than a dim veil at %s: %s" % [phone_size, points])
  check(points.y < 0.012 and points.w > 0.70,
   "Star light stays sparse and concentrated in compact cores at %s: %s" % [phone_size, points])
  var target := "res://.godot/testlogs/starfront-color"
  DirAccess.make_dir_recursive_absolute(target)
  var renderer := RenderingServer.get_current_rendering_method()
  check(lit.save_png("%s/%s-pinpoints-%dx%d.png" % [target, renderer, phone_size.x, phone_size.y]) == OK,
   "Save the current rendered starfield at phone resolution")
 root.size = original_size
 await picture()
 bold_sky.set_shader_parameter("star_brightness", 0.0)
 bold_sky.set_shader_parameter("atmosphere_grade", Vector4(1.0, 0.0, 0.0, 1.0))
 var dithered := gradient_sample(await picture())
 bold_sky.set_shader_parameter("starfront_sky_dither", false)
 var quantized := gradient_sample(await picture())
 check(quantized.x > 0.6 and dithered.x < quantized.x * 0.8,
  "Sky dithering breaks up flat quantization bands: %s vs %s" % [quantized, dithered])
 check(absf(dithered.y - quantized.y) < 0.005, "Sky dithering keeps mean dark-sky brightness")
 bold_sky.set_shader_parameter("starfront_sky_dither", true)
 bold_sky.set_shader_parameter("star_brightness", sky_star_brightness)
 bold_sky.set_shader_parameter("atmosphere_grade", Vector4.ONE)
 camera.transform = Transform3D.IDENTITY
 # The following source-chip tests isolate the retained legacy lookup path.
 bold_sky.set_shader_parameter("starfront_atmosphere", false)
 punctuated = await picture()
 var original_texture := bold_sky.get_shader_parameter("nebula_bank_texture") as Texture2D
 # Equal-opacity source chips: weak gray is below the black point, while
 # a bright saturated filament is retained without lifting the weak chip.
 var chip := Image.create_empty(4,4,false,Image.FORMAT_RGBA8)
 chip.fill(Color(0.13, 0.13, 0.13))
 bold_sky.set_shader_parameter("nebula_bank_texture", ImageTexture.create_from_image(chip))
 var near_black: Image = await picture()
 bold_sky.set_shader_parameter("nebula_punctuated", false)
 var old_fog: Image = await picture()
 check(difference(near_black, old_fog) > 0.008 and nebula_center(near_black) + 0.004 < nebula_center(old_fog),
  "A dim uniform source stays near black instead of washing the chart at the same opacity")
 bold_sky.set_shader_parameter("nebula_punctuated", true)
 chip.fill(Color(0.17, 0.62, 0.89))
 bold_sky.set_shader_parameter("nebula_bank_texture", ImageTexture.create_from_image(chip))
 var highlights: Image = await picture()
 var nominal_peak: float = bold_sky.get_shader_parameter("nebula_filament_peak")
 bold_sky.set_shader_parameter("nebula_filament_peak", 0.0)
 var no_peak: Image = await picture()
 check(difference(highlights, no_peak) > 0.02 and nebula_center(highlights) > nebula_center(near_black) + 0.03,
  "Bright colored knots survive the black-point grade and respond to peak control")
 chip.fill(Color(0.89, 0.89, 0.89))
 bold_sky.set_shader_parameter("nebula_bank_texture", ImageTexture.create_from_image(chip))
 var without_neutral_boost: Image = await picture()
 bold_sky.set_shader_parameter("nebula_filament_peak", nominal_peak)
 check(difference(without_neutral_boost, await picture()) == 0.0, "Neutral baked stars get no filament highlight boost")
 # Reproduce the Capella ring inversion: the baked core is brighter
 # than its teal halo in the source, but the old chroma gate made it darker.
 bold_sky.set_shader_parameter("star_brightness", 0.0)
 chip.fill(Color(0.10, 0.69, 0.66))
 bold_sky.set_shader_parameter("nebula_bank_texture", ImageTexture.create_from_image(chip))
 var teal_halo: Image = await picture()
 chip.fill(Color(0.96, 0.99, 1.0))
 bold_sky.set_shader_parameter("nebula_bank_texture", ImageTexture.create_from_image(chip))
 var luminous_core: Image = await picture()
 check(nebula_center(luminous_core) > nebula_center(teal_halo) + 0.04,
  "The nearly white core stays brighter than its teal halo instead of rendering as a sky hole")
 bold_sky.set_shader_parameter("star_brightness", bold._art.star_brightness)
 bold_sky.set_shader_parameter("nebula_bank_texture", original_texture)
 bold_sky.set_shader_parameter("nebula_punctuated", false)
 var protected_sky: Image = await picture()
 check(difference(punctuated, protected_sky) > 0.002, "The real seed no longer uses the broad #291 bank treatment")
 var boost: float = bold_sky.get_shader_parameter("nebula_edge_boost")
 bold_sky.set_shader_parameter("nebula_edge_boost", 0.0)
 var no_boost: Image = await picture()
 check(difference(protected_sky, no_boost) > 0.0001 and absf(nebula_center(protected_sky) - nebula_center(no_boost)) < 0.0005,
  "The perimeter boost adds visible color without whitening the chart center")
 bold_sky.set_shader_parameter("nebula_edge_boost", boost)
 var feather: float = bold_sky.get_shader_parameter("nebula_fade_variation")
 bold_sky.set_shader_parameter("nebula_fade_variation", 0.0)
 var plain_fade: Image = await picture()
 check(difference(protected_sky, plain_fade) > 0.00004 and absf(nebula_center(protected_sky) - nebula_center(plain_fade)) < 0.0005,
  "The irregular feather alters the shoulder, not the quiet core")
 bold_sky.set_shader_parameter("nebula_fade_variation", feather)
 bold_sky.set_shader_parameter("nebula_chart_protection", 0.76)
 var darker_center: Image = await picture()
 check(nebula_center(protected_sky) > nebula_center(darker_center) + 0.0001,
  "The default allows slightly more nebula color through the chart center")
 bold_sky.set_shader_parameter("nebula_chart_protection", 0.0)
 var exposed_sky: Image = await picture()
 bold_sky.set_shader_parameter("nebula_bank_enabled", false)
 var old_sky: Image = await picture()
 check(difference(protected_sky, old_sky) > 0.001, "CC0 bank contributes visible color with the tactical mask on")
 check(nebula_center(exposed_sky) > nebula_center(protected_sky) + 0.001,
  "The tactical mask visibly darkens the chart center without removing the bank")
 # The old near layer repeated every 4/parallax world units along the
 # reference viewing direction. Isolate that layer; a return to the same
 # camera pose must still reproduce exactly the same pixels.
 bold.sky.hide()
 for layer in bold.layers: layer.hide()
 bold.dust[0].show()
 bold.dust[1].hide()
 camera.transform = Transform3D.IDENTITY
 camera.position = Vector3.ZERO
 var initial_depth: Image = await picture()
 camera.position.z = 4.0 / settings.stardust_parallax
 var old_wrap: Image = await picture()
 check(difference(initial_depth, old_wrap) > 0.00001, "Zoom no longer repeats the near dust at the former 4-unit wrap")
 camera.position = Vector3.ZERO
 check(difference(initial_depth, await picture()) == 0.0, "Returning through zoom restores seeded dust exactly")
 bold.free()
 # Isolate procedural nebulae, galaxies and replacement PNG-style textures.
 for kind in range(3):
  camera.transform = Transform3D.IDENTITY
  var layer = preload("res://scripts/presentation/star_system/sky_layer.gd").new()
  layer.kind = mini(kind,1)
  layer.angular_position = Vector2(180,0)
  layer.apparent_size = Vector2(45,30)
  layer.opacity = 0.8
  if kind==2:
   var image := Image.create(4,4,false,Image.FORMAT_RGBA8)
   for y in range(4):
    for x in range(4): image.set_pixel(x,y,Color(x/3.0,y/3.0,0.5,0.8))
   layer.texture = ImageTexture.create_from_image(image)
  settings.background_layers.assign([layer])
  settings.background_strength = 1.0
  settings.stardust_enabled = false
  var backdrop = preload("res://scripts/presentation/star_system/space_environment.gd").new()
  root.add_child(backdrop)
  rng.seed = 982
  backdrop.configure(camera,settings,rng)
  backdrop.sky.hide()
  var original: Image = await picture()
  var idle: Image = await picture()
  check(difference(original,idle)==0,"Celestial layer remains stationary without camera movement: %d" % kind)
  camera.position.x = 3
  var translated: Image = await picture()
  check(difference(original,translated)<0.0001,"Zero-parallax celestial layer follows the current render camera without lag: %d" % kind)
  backdrop.layers[0].material_override.set_shader_parameter("sky_parallax",0.15)
  var parallax_start: Image = await picture()
  camera.position.x = 6
  var parallax_end: Image = await picture()
  check(difference(parallax_start,parallax_end)>0.00001,"Celestial layer supports smooth optional parallax: %d" % kind)
  camera.rotate_y(0.05)
  var turned: Image = await picture()
  check(difference(parallax_end,turned)>0.00001,"Celestial layer responds to camera orientation: %d" % kind)
  var settled: Image = await picture()
  check(difference(turned,settled)==0,"Celestial layer does not jitter after camera stops: %d" % kind)
  backdrop.free()
 camera.transform = Transform3D.IDENTITY
 var world_quad := MeshInstance3D.new()
 world_quad.mesh = QuadMesh.new()
 world_quad.mesh.size = Vector2(2,2)
 world_quad.position.z = -5
 var world_material := ShaderMaterial.new()
 world_material.shader = preload("res://shaders/cosmic_layer.gdshader")
 world_material.set_shader_parameter("billboard",true)
 world_material.set_shader_parameter("use_texture",true)
 world_material.set_shader_parameter("tint",Color.RED)
 world_material.set_shader_parameter("opacity",1.0)
 var white := Image.create(2,2,false,Image.FORMAT_RGBA8)
 white.fill(Color.WHITE)
 world_material.set_shader_parameter("source_texture",ImageTexture.create_from_image(white))
 world_quad.material_override = world_material
 root.add_child(world_quad)
 var world_visible: Image = await picture()
 check(world_visible.get_pixel(480,270).r>0.5,"Encounter celestial objects retain normal world-space rendering")
 # At opacity 1 the genuine PNG still shows sky in its transparent corners.
 world_material.set_shader_parameter("cutout_mode",1)
 world_material.set_shader_parameter("tint",Color.WHITE)
 world_material.set_shader_parameter("source_texture",preload("res://third_party/screaming_brain_planets/blue-giant.png"))
 var planet: Image = await picture()
 var planet_corner := Vector2i(camera.unproject_position(Vector3(0.90,0.90,-5.0)))
 world_quad.hide()
 var empty_sky: Image = await picture()
 check(planet.get_pixelv(planet_corner).is_equal_approx(empty_sky.get_pixelv(planet_corner))
  and planet.get_pixel(480,270).b > empty_sky.get_pixel(480,270).b + 0.03,
  "At full material opacity the planet is visible but its PNG corners stay transparent")
 world_quad.show()
 world_material.set_shader_parameter("cutout_mode",0)
 world_material.set_shader_parameter("tint",Color.RED)
 world_material.set_shader_parameter("source_texture",ImageTexture.create_from_image(white))
 world_quad.position.x = 10
 var world_moved: Image = await picture()
 var moved_center := world_moved.get_pixel(480,270)
 check(absf(moved_center.r-moved_center.g)<0.1,"Encounter celestial objects remain anchored to their world position")
 world_quad.free()
 print("Celestial layer pixel checks: %d failures" % failures)
 camera.free()
 await verify_cinematic_grade()
 quit(1 if failures else 0)

func verify_cinematic_grade() -> void:
 var service := root.get_node("CinematicGrade")
 var build := preload("res://scripts/build_profile.gd")
 build._unlocked = true
 var env := WorldEnvironment.new()
 env.environment = Environment.new()
 env.environment.background_mode = Environment.BG_COLOR
 env.environment.background_color = Color(0.22, 0.27, 0.40)
 root.add_child(env)
 var camera := Camera3D.new()
 root.add_child(camera)
 camera.current = true
 var swatch := MeshInstance3D.new()
 var quad := QuadMesh.new()
 quad.size = Vector2(8, 8)
 swatch.mesh = quad
 swatch.position.z = -4.0
 var paint := StandardMaterial3D.new()
 paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
 paint.albedo_color = Color(0.22, 0.27, 0.40)
 swatch.material_override = paint
 root.add_child(swatch)
 var hud := ColorRect.new()
 hud.color = Color(0.9, 0.22, 0.18)
 hud.size = Vector2(70, 50)
 root.add_child(hud)
 service.set_enabled(false)
 var original: Image = await picture()
 service.set_grade({"exposure": 0.7, "gamma_b": 0.15, "saturation": 0.7})
 service.set_enabled(true)
 var changed: Image = await picture()
 check(difference(original, changed) > 0.015 and original.get_pixel(20,20) == changed.get_pixel(20,20),
  "Scene-only native grading is visible through the renderer and leaves the HUD pixel unchanged")
 service.compare_original(true)
 check(difference(original, await picture()) == 0.0, "Original A/B restores the exact frame")
 service.set_enabled(false)
 service.compare_original(false)
 hud.free()
 swatch.free()
 camera.free()
 env.free()
 build._unlocked = false
