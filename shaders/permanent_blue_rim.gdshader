shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled;

// A permanent camera-facing edge highlight; independent of star or scene lights.
uniform vec4 edge_color : source_color = vec4(0.22, 0.65, 1.0, 1.0);
uniform float strength : hint_range(0.0, 1.0) = 0.85;
void fragment() {
	float facing = max(dot(normalize(NORMAL), normalize(VIEW)), 0.0);
	float edge = 1.0 - smoothstep(0.20, 0.46, facing);
	ALBEDO = edge_color.rgb;
	ALPHA = strength * edge * edge_color.a;
}
