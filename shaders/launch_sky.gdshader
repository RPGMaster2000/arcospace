shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform float opacity : hint_range(0.0, 1.0) = 1.0;
uniform vec2 rise = vec2(0.0);
uniform vec4 upper_sky : source_color = vec4(0.11, 0.27, 0.42, 1.0);
uniform vec4 horizon : source_color = vec4(0.53, 0.67, 0.75, 1.0);

float cloud_noise(vec2 position) {
	vec2 cell = floor(position);
	vec2 blend = fract(position);
	blend = blend * blend * (3.0 - 2.0 * blend);
	vec4 phases = dot(cell, vec2(31.3, 119.5)) + vec4(0.0, 31.3, 119.5, 150.8);
	vec4 corners = fract(sin(phases) * 15748.36);
	return mix(mix(corners.x, corners.y, blend.x), mix(corners.z, corners.w, blend.x), blend.y);
}

void fragment() {
	vec2 scene = UV + rise;
	float low = smoothstep(0.13, 0.94, UV.y);
	float bank = cloud_noise(scene * vec2(11.0, 3.8)) * 0.61;
	bank += cloud_noise(scene * vec2(21.0, 13.0) + vec2(0.0, bank)) * 0.29;
	bank += cloud_noise(scene * vec2(53.0, 25.0)) * 0.10;
	float cloud = smoothstep(0.32, 0.77, bank) * low;
	float sunward = exp(-distance(UV * vec2(1.0, 0.9), vec2(0.76, 0.53)) * 4.0);
	ALBEDO = mix(upper_sky.rgb, horizon.rgb, low * 0.59 + cloud * 0.41);
	ALBEDO += vec3(0.24, 0.16, 0.087) * sunward;
	ALPHA = opacity;
}
