shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled;

// A permanent camera-facing edge highlight; independent of star or scene lights.
uniform vec4 edge_color : source_color = vec4(0.16, 0.32, 0.86, 1.0);
uniform float strength : hint_range(0.0, 1.0) = 0.46;
uniform float edge_width : hint_range(0.05, 0.60) = 0.40;
void fragment() {
	float facing = max(dot(normalize(NORMAL), normalize(VIEW)), 0.0);
	float edge = 1.0 - smoothstep(0.0, edge_width, facing);
	ALBEDO = edge_color.rgb;
	ALPHA = strength * edge * edge_color.a;
}
