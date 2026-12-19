shader_type spatial;
render_mode cull_disabled;

uniform sampler2D plating : source_color, filter_linear_mipmap;
varying vec3 hull_point;

void vertex() {
	hull_point = VERTEX;
}

void fragment() {
	// Leave the far side of the nose intact and expose the central frame.
	float fracture = 0.32 + hull_point.z * 0.36 + sin(hull_point.z * 17.0) * 0.06;
	if (hull_point.x > fracture && hull_point.z > -0.07 + hull_point.y * 0.55) {
		discard;
	}
	vec3 paint = texture(plating, UV).rgb;
	float edge = 1.0 - smoothstep(0.0, 0.18, abs(hull_point.x - fracture));
	ALBEDO = mix(paint * vec3(0.62, 0.73, 0.87), vec3(0.25, 0.15, 0.10), edge * 0.62);
	METALLIC = 0.44;
	ROUGHNESS = mix(0.60, 0.88, edge);
}
