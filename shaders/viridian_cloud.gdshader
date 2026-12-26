shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add, fog_disabled;
// Two painted plates, not raymarching; world-space quads retain parallax and depth.
uniform sampler2D plate : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D veil : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 tint : source_color = vec4(0.2, 0.8, 0.7, 1.0);
uniform float strength = 0.5;
uniform float elapsed = 0.0;
uniform float phase = 0.0;
void fragment() {
	vec2 uv = UV - 0.5;
	float t = elapsed * 0.12;
	vec2 shift = vec2(sin(t + phase), cos(t * 0.67 + phase)) * 0.032;
	vec3 a = texture(plate, clamp(UV + shift, vec2(0.0), vec2(1.0))).rgb;
	vec3 b = texture(veil, clamp(UV * 0.86 + 0.07 - shift * 0.7, vec2(0.0), vec2(1.0))).rgb;
	float p = max(a.r, max(a.g, a.b));
	float q = max(b.r, max(b.g, b.b));
	float density = smoothstep(0.035, 0.60, p * 0.76 + q * 0.24);
	float feather = 1.0 - smoothstep(0.25, 0.70, length(uv * vec2(1.05, 0.95)));
	float glow = 0.88 + 0.12 * sin(t * 0.75 + phase + uv.x * 4.0);
	ALBEDO = tint.rgb * mix(0.18, 0.78, density);
	ALPHA = density * feather * strength * glow;
}
