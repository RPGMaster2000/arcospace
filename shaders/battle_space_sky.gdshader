shader_type spatial;
render_mode unshaded, fog_disabled, cull_front, depth_draw_opaque;
// Write the distant opaque surface depth normally: disabling it lets this
// background overwrite transparent beam passes. Foreground geometry still occludes VFX.
// Standard arenas only. A stationary enclosing mesh supplies coverage; sampling
// follows the world ray, never the mesh UV, position, scale or active camera pose.
uniform sampler2D panorama : source_color, filter_linear_mipmap, repeat_enable;
uniform mat3 panorama_basis = mat3(1.0);
uniform vec2 panorama_center = vec2(0.48, 0.49);
uniform float panorama_brightness : hint_range(0.0, 2.0) = 0.40;
uniform vec4 panorama_tint : source_color = vec4(1.0);
uniform vec4 space_color : source_color = vec4(0.006, 0.012, 0.025, 1.0);
// For prewarped panoramas, map half-spans on the sky (xy) to half-spans in the image (zw).
uniform vec4 angular_focus = vec4(0.25);
uniform mat3 panorama_orientation = mat3(1.0);
uniform bool packed_stars = false;
uniform vec4 backdrop_grade = vec4(1.0, 1.0, 0.0, 0.0);
uniform vec3 backdrop_light = vec3(1.0);

vec2 focus_uv(vec2 uv) {
	vec2 angular_distance = abs(uv);
	vec2 angular_span = angular_focus.xy;
	vec2 image_span = angular_focus.zw;
	vec2 inner = min(angular_distance, angular_span) * image_span / angular_span;
	vec2 outer = max(angular_distance - angular_span, vec2(0.0)) * (0.5 - image_span) / (0.5 - angular_span);
	return sign(uv) * (inner + outer);
}

void fragment() {
	vec3 world_ray = normalize((INV_VIEW_MATRIX * vec4(-VIEW, 0.0)).xyz);
	vec3 composed_ray = panorama_basis * world_ray;
	vec3 ray = panorama_orientation * composed_ray;
	vec2 uv = vec2(atan(ray.x, -ray.z) / TAU, -asin(clamp(ray.y, -1.0, 1.0)) / PI);
	if (any(notEqual(angular_focus.xy, angular_focus.zw))) uv = focus_uv(uv);
	uv += panorama_center;
	// Unwrap horizontal derivatives at the longitude seam before mip selection.
	vec2 dx = dFdx(uv);
	vec2 dy = dFdy(uv);
	dx.x -= round(dx.x);
	dy.x -= round(dy.x);
	uv.y = clamp(uv.y, 0.001, 0.999);
	float footprint = exp2(backdrop_grade.z);
	vec4 sky = textureGrad(panorama, uv, dx * footprint, dy * footprint);
	vec3 clouds = sky.rgb * panorama_tint.rgb * panorama_brightness;
	if (packed_stars) {
		float level = dot(clouds, vec3(0.2126, 0.7152, 0.0722));
		clouds = max(vec3(0.0), mix(vec3(level), clouds, backdrop_grade.x));
		clouds *= max(0.0, 1.0 + (level - 0.12) * (backdrop_grade.y - 1.0));
		// Feather two fixed world-direction wells around the standard ship lanes.
		vec2 separation = vec2(abs(abs(composed_ray.x) - 0.27), composed_ray.y * 2.8);
		float protection = (1.0 - smoothstep(0.009, 0.097, dot(separation, separation)))
			* smoothstep(0.35, 0.75, -composed_ray.z) * backdrop_grade.w;
		float stars = sky.a * sky.a * backdrop_light.y * (1.0 - protection);
		clouds = (clouds * backdrop_light.z * (1.0 - protection * 0.64)
			+ vec3(0.73, 0.83, 1.0) * stars) * backdrop_light.x;
	}
	ALBEDO = clouds + space_color.rgb * 0.08;
}
