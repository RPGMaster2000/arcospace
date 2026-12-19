// EasyTransition (IUX Games), MIT. See LICENSE in this directory.
// Extracted WIPE_DIAGONAL mask and endpoint handling from upstream blob d2cf4fe38a74ee29ed13d2d71e900f6f7d8bb702.
// Local adaptation: soft luminous edge, no screen texture or framebuffer copy.
shader_type canvas_item;
render_mode blend_mix;
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform vec4 transition_color : source_color = vec4(0.025, 0.07, 0.11, 1.0);
void fragment() {
	float d = 1.0 - (UV.x + UV.y * 0.24) / 1.24;
	float edge = progress * 1.12 - 0.06;
	float alpha = 1.0 - smoothstep(edge - 0.025, edge + 0.025, d);
	float rim = 1.0 - smoothstep(0.0, 0.012, abs(d - edge));
	if (progress <= 0.0) { alpha = 0.0; rim = 0.0; }
	else if (progress >= 1.0) { alpha = 1.0; rim = 0.0; }
	COLOR = vec4(mix(transition_color.rgb, vec3(0.32, 0.75, 0.85), rim), max(alpha, rim) * transition_color.a);
}
