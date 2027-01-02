shader_type canvas_item;
// Technical scan of the existing transparent portrait, not another 3D pass.
uniform bool scan_enabled = false;
uniform vec4 line_ink : source_color = vec4(0.52, 0.86, 0.96, 1.0);
varying vec4 item_tint;

void vertex() {
	item_tint = COLOR;
}

float brightness(vec3 value) {
	return dot(value, vec3(0.2126, 0.7152, 0.0722));
}

void fragment() {
	vec2 step_uv = TEXTURE_PIXEL_SIZE * 1.25;
	vec4 source = texture(TEXTURE, UV);
	vec4 left = texture(TEXTURE, UV - vec2(step_uv.x, 0.0));
	vec4 right = texture(TEXTURE, UV + vec2(step_uv.x, 0.0));
	vec4 top = texture(TEXTURE, UV - vec2(0.0, step_uv.y));
	vec4 bottom = texture(TEXTURE, UV + vec2(0.0, step_uv.y));
	float silhouette = max(abs(left.a - right.a), abs(top.a - bottom.a));
	float detail = max(abs(brightness(left.rgb) - brightness(right.rgb)),
		abs(brightness(top.rgb) - brightness(bottom.rgb)));
	float trace = max(smoothstep(0.10, 0.72, silhouette), source.a * smoothstep(0.08, 0.32, detail) * 0.8);
	float value = sqrt(clamp(brightness(source.rgb), 0.0, 1.0));
	vec3 wash = mix(vec3(0.025, 0.10, 0.16), vec3(0.10, 0.33, 0.44), value);
	vec3 rgb = mix(wash, line_ink.rgb, trace);
	float opacity = max(source.a * 0.79, silhouette * 0.93);
	if (scan_enabled) {
		float lead = fract(TIME / 4.8) * 1.20 - 0.10;
		float beam = exp(-abs(UV.x - lead) * 95.0);
		float trail = exp(-abs(UV.x - lead) * 24.0) * step(UV.x, lead);
		rgb = mix(rgb, line_ink.rgb, max(beam * 0.42, trail * 0.15) * source.a);
	}
	COLOR = vec4(rgb, opacity) * item_tint;
}
