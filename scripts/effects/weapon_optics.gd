extends RefCounted
## Material bindings for the selected vendor layers. No vendor timeline or audio runs here.

const NOISE := preload("res://third_party/combat_vfx/qzforge/noise.png")
const WAVE := preload("res://third_party/combat_vfx/qzforge/muzzle_wave.gdshader")
const STAR := preload("res://third_party/combat_vfx/qzforge/lightning_flash.gdshader")
const RADIANT := preload("res://third_party/combat_vfx/qzforge/explosion_radiant.gdshader")
const TRAIL := preload("res://third_party/combat_vfx/qzforge/projectile_trail.gdshader")
const ORB := preload("res://third_party/combat_vfx/qzforge/projectile_orb.gdshader")
const VOID := preload("res://third_party/combat_vfx/binbun/DarkMagicFX/shader/void_ball.gdshader")
const QUAD := preload("res://resources/presentation/weapon_flash_quad.tres")
const HALO := preload("res://third_party/combat_vfx/kenney/muzzle_halo.png")
const SPARK := preload("res://third_party/combat_vfx/kenney/spark.png")


static func layer(shader: Shader, ink: Color, hot: Color) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	if shader == VOID:
		material.set_shader_parameter("primary_color", hot)
		material.set_shader_parameter("secondary_color", ink.darkened(0.55))
		material.set_shader_parameter("noise_texture", NOISE)
		material.set_shader_parameter("emission", 1.9)
		material.set_shader_parameter("displacement_amount", 0.21)
		return material
	material.set_shader_parameter("col_core", hot)
	if shader == WAVE:
		material.set_shader_parameter("col_edge", ink)
		return material
	material.set_shader_parameter("col_yellow", ink)
	material.set_shader_parameter("col_orange", ink.darkened(0.16))
	if shader != STAR:
		material.set_shader_parameter("col_red", ink.darkened(0.35))
		material.set_shader_parameter("col_deep", ink.darkened(0.66))
	if shader == RADIANT:
		material.set_shader_parameter("turbulence", NOISE)
	elif shader != STAR:
		material.set_shader_parameter("noise_tex", NOISE)
	return material


static func quad(material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = QUAD
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return instance


static func compact_flash(ink: Color, directional: bool) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.albedo_texture = SPARK if directional else HALO
	material.albedo_color = ink * 1.55
	return material
