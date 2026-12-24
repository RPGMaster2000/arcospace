shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec4 tint : source_color = vec4(0.55, 0.85, 0.92, 1.0);
uniform vec2 border_uv = vec2(0.01, 0.025);

void fragment() {
	vec2 edge = min(UV, vec2(1.0) - UV);
	float border = 1.0 - smoothstep(0.45, 1.0, min(edge.x / border_uv.x, edge.y / border_uv.y));
	ALBEDO = tint.rgb;
	ALPHA = tint.a * mix(0.045, 0.30, border);
}
