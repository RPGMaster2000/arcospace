shader_type spatial;
render_mode unshaded, cull_disabled;
uniform vec4 tint : source_color = vec4(0.3,0.6,0.85,1.0);
uniform float poi_contrast = 0.0;
vec3 poi_grade(vec3 rgb) {
	float peak = max(rgb.r, max(rgb.g, rgb.b));
	float gain = mix(0.86, 1.22, smoothstep(0.28, 0.80, peak));
	return rgb * mix(1.0, gain, poi_contrast);
}

void fragment() {
 float wave = 0.7 + 0.3*sin(UV.x*37.0-TIME*0.5+sin(UV.y*12.0));
 ALBEDO=tint.rgb*wave;
 EMISSION=tint.rgb*wave*0.35;

	ALBEDO = poi_grade(ALBEDO);
}
