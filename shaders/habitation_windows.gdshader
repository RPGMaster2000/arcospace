shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

// One static mesh per vessel. The baked UV selects a restrained window hue and
// intensity; no light nodes, transparent billboard, texture sample or TIME.
void fragment() {
	vec3 cool = vec3(0.52, 0.77, 1.0);
	vec3 warm = vec3(1.0, 0.88, 0.69);
	vec3 tint = mix(cool, warm, smoothstep(0.30, 0.70, UV.x));
	float power = smoothstep(0.09, 0.72, UV.y);
	ALBEDO = tint * mix(0.085, 0.87, power);
	EMISSION = tint * power * 0.29;
}
