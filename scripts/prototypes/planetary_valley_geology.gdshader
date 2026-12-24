shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
#include "res://scripts/prototypes/planetary_cutaway.gdshaderinc"

// The licensed cliff material is projected in world units so overlapping
// boulders read as continuous strata, not stretched moss-painted props.
uniform sampler2D cliff_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D cliff_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec3 rock_tint = vec3(0.75, 0.79, 0.77);
uniform float original_color = 0.0;
uniform float texture_scale = 0.26;
varying vec3 world_pos;
varying vec3 world_normal;
void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}
void fragment() {
	if (planetary_cutaway_discard(world_pos, FRAGCOORD.xy)) { discard; }
	vec3 n = normalize(world_normal);
	vec3 w = pow(abs(n), vec3(5.0));
	w /= max(w.x + w.y + w.z, 0.0001);
	// Shared horizontal band elevation across all pieces; restrained tiling.
	vec3 p = world_pos * texture_scale;
	vec3 dx = dFdx(p);
	vec3 dy = dFdy(p);
	vec3 c = vec3(0.0);
	vec3 bump = vec3(0.0);
	float mass = 0.0;
	if (w.x > 0.015) {
		c += textureGrad(cliff_albedo, p.zy, dx.zy, dy.zy).rgb * w.x;
		vec2 q = textureGrad(cliff_normal, p.zy, dx.zy, dy.zy).rg * 2.0 - 1.0;
		bump += vec3(0.0, q.y, q.x) * w.x;
		mass += w.x;
	}
	if (w.y > 0.015) {
		c += textureGrad(cliff_albedo, p.xz, dx.xz, dy.xz).rgb * w.y;
		vec2 q = textureGrad(cliff_normal, p.xz, dx.xz, dy.xz).rg * 2.0 - 1.0;
		bump += vec3(q.x, 0.0, q.y) * w.y;
		mass += w.y;
	}
	if (w.z > 0.015) {
		c += textureGrad(cliff_albedo, p.xy, dx.xy, dy.xy).rgb * w.z;
		vec2 q = textureGrad(cliff_normal, p.xy, dx.xy, dy.xy).rg * 2.0 - 1.0;
		bump += vec3(q.x, q.y, 0.0) * w.z;
		mass += w.z;
	}
	c /= max(mass, 0.0001);
	float luma = dot(c, vec3(0.2126, 0.7152, 0.0722));
	ALBEDO = mix(vec3(luma), c, original_color) * rock_tint;
	bump /= max(mass, 0.0001);
	bump -= n * dot(n, bump);
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(n + bump * 0.45), 0.0)).xyz);
	ROUGHNESS = 0.91;
	SPECULAR = 0.18;
	AO = 0.88;
	AO_LIGHT_AFFECT = 0.16;
}
