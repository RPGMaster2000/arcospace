shader_type spatial;
render_mode unshaded, cull_back, blend_add, depth_draw_never, shadows_disabled;

uniform vec4 ink : source_color = vec4(0.35, 0.68, 1.0, 1.0);
varying float axial;

void vertex() {
	axial = VERTEX.y + 0.5;
}

void fragment() {
	float lens = pow(clamp(dot(NORMAL, VIEW), 0.0, 1.0), 0.65);
	float band = sin(axial * 63.0 - TIME * 31.0) * sin(axial * 29.0 - TIME * 13.0);
	float muzzle = exp(-axial * 15.0);
	float envelope = smoothstep(0.0, 0.035, axial) * smoothstep(0.0, 0.09, 1.0 - axial);
	ALBEDO = ink.rgb * (0.7 + muzzle * 0.55);
	ALPHA = (0.30 + band * 0.10) * lens * envelope;
}
