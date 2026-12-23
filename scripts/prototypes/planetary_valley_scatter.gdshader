shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

#include "res://scripts/prototypes/planetary_cutaway.gdshaderinc"

uniform sampler2D original_albedo : source_color, hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D original_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec4 base_color : source_color = vec4(1.0);
uniform bool has_normal = false;
uniform float normal_scale = 1.0;
uniform float alpha_cutoff = 0.0;
uniform float roughness = 1.0;
uniform float metallic = 0.0;
uniform float specular = 0.5;
uniform vec3 emission_color : source_color = vec3(0.0);
varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec4 tex = texture(original_albedo, UV) * base_color;
	if (tex.a < alpha_cutoff) { discard; }
	if (planetary_cutaway_discard(world_pos, FRAGCOORD.xy)) { discard; }
	ALBEDO = tex.rgb;
	ROUGHNESS = roughness;
	METALLIC = metallic;
	SPECULAR = specular;
	EMISSION = emission_color;
	if (has_normal) {
		NORMAL_MAP = texture(original_normal, UV).rgb;
		NORMAL_MAP_DEPTH = normal_scale;
	}
}
