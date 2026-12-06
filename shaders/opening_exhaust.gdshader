shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec4 exhaust : source_color = vec4(0.32, 0.74, 0.96, 1.0);
uniform float power : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	float plume = pow(1.0 - UV.y, 1.6) * smoothstep(0.12, 0.90, power);
	float noise = 0.78 + 0.22 * sin(UV.y * 43.0 - TIME * 33.0 + UV.x * 36.0);
	ALBEDO = exhaust.rgb;
	ALPHA = plume * noise * 0.48;
}
