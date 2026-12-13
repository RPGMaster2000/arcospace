shader_type spatial;
render_mode unshaded, fog_disabled;

uniform sampler2D clouds : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 sun_direction = vec3(-0.49, 0.67, 0.55);
uniform vec4 sky_rim : source_color = vec4(0.35, 0.66, 0.99, 1.0);
uniform vec4 night_fill : source_color = vec4(0.12, 0.19, 0.35, 1.0);
uniform vec2 terminator = vec2(-0.23, 0.78);
uniform float night_rim = 0.17;

void fragment() {
	vec3 world_normal = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float elevation = dot(world_normal, normalize(sun_direction));
	float sunlight = smoothstep(terminator.x, terminator.y, elevation);
	float grazing = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float atmosphere = grazing * grazing * grazing * mix(night_rim, 1.0, sunlight);
	vec3 bands = texture(clouds, UV).rgb;
	ALBEDO = bands * mix(night_fill.rgb * 0.45, vec3(0.93, 0.82, 0.68), sunlight)
		+ sky_rim.rgb * atmosphere * 0.48;
}
