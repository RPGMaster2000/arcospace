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
uniform vec3 angular_detail = vec3(0.0);
// Art-directed negative space, opt-in per packed backdrop. Leave stars alone.
uniform vec2 cloud_window = vec2(0.0);
uniform vec2 cloud_black_point = vec2(0.0);
// The title's ringed-giant panorama has its far arc baked over the planet.
// This art-specific repair is disabled for every other backdrop.
uniform bool repair_title_ring = false;
// Only modern Starfront battles carry a validated bank. Zero strength preserves
// the authored sky for all other boards and historical combat checkpoints.
uniform sampler2D system_cloud_texture : source_color, filter_linear_mipmap, repeat_disable;
uniform float system_cloud_gain : hint_range(0.0, 0.42) = 0.0;
uniform vec2 system_cloud_half_span = vec2(0.8, 0.36);
// Independent seeded world-space composition; neutral for old checkpoints.
uniform vec4 system_cloud_layout = vec4(0.0, 0.0, 0.0, 1.0);

vec2 focus_uv(vec2 uv) {
	vec2 angular_distance = abs(uv);
	vec2 angular_span = angular_focus.xy;
	vec2 image_span = angular_focus.zw;
	vec2 inner = min(angular_distance, angular_span) * image_span / angular_span;
	vec2 outer = max(angular_distance - angular_span, vec2(0.0)) * (0.5 - image_span) / (0.5 - angular_span);
	return sign(uv) * (inner + outer);
}

float field_hash(vec2 cell) {
	vec3 p = fract(vec3(cell.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float cloud_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(field_hash(cell), field_hash(cell + vec2(1.0, 0.0)), f.x),
		mix(field_hash(cell + vec2(0.0, 1.0)), field_hash(cell + 1.0), f.x), f.y);
}

vec3 fine_stars(vec2 angle, vec2 coverage) {
	const vec2 grid = vec2(780.0, 394.0);
	vec2 p = angle * grid;
	vec2 cell = floor(p);
	cell.x = mod(cell.x, grid.x);
	float energy = field_hash(cell);
	// Neither the core nor the halo emits below this threshold. Skip shaping
	// the empty cells while retaining the authored distribution and footprint.
	if (energy <= 0.86) return vec3(0.0);
	vec2 point = vec2(field_hash(cell + 91.0), field_hash(cell + 38.0)) * 0.72 + 0.14;
	float footprint = clamp(max(coverage.x * grid.x, coverage.y * grid.y), 0.002, 0.14);
	float d = length(fract(p) - point);
	float radius = min(mix(0.015, 0.062, pow(energy, 7.0)), footprint * mix(0.58, 1.38, pow(energy, 5.0)));
	float bright = (1.0 - smoothstep(radius, radius + footprint * 0.72, d)) * smoothstep(0.86, 0.997, energy);
	float halo = (1.0 - smoothstep(radius, radius + footprint * 2.4, d)) * smoothstep(0.982, 0.999, energy) * 0.11;
	vec3 ink = mix(vec3(0.57, 0.75, 1.0), vec3(1.0, 0.70, 0.49), field_hash(cell + 10.0));
	return ink * (bright + halo);
}

// Image-space spherical limb fitted to the authored 4096 x 2048 panorama.
// The source is equirectangular, so an ordinary UV ellipse would miss the limb.
float title_planet_limb(vec2 uv) {
	vec2 angles = (uv - vec2(0.5)) * vec2(TAU, -PI);
	vec3 direction = vec3(sin(angles.x) * cos(angles.y), sin(angles.y), -cos(angles.x) * cos(angles.y));
	return dot(direction, vec3(-0.00153772, -0.29205132, -0.95640141)) - 0.90521686;
}

// Follow the local spherical contour during vertical patch transport.
// Simply clamping a displaced sample to the limb collapses a wide band into
// one pixel and can drag the filtered rear ring back across the silhouette.
float title_limb_half_width(float latitude) {
	const float center_latitude = -0.296372;
	return acos(clamp((0.90521686 - sin(latitude) * sin(center_latitude)) / (cos(latitude) * cos(center_latitude)), -1.0, 1.0));
}

vec2 title_surface_sample(vec2 source, float original_y) {
	const vec2 image_size = vec2(4096.0, 2048.0);
	const float center_longitude = -0.00160784;
	float latitude = (0.5 - source.y / image_size.y) * PI;
	float longitude = (source.x / image_size.x - 0.5) * TAU - center_longitude;
	float edge = title_limb_half_width(latitude);
	float original_edge = title_limb_half_width((0.5 - original_y / image_size.y) * PI);
	float distance_to_limb = original_edge - abs(longitude);
	float follow = 1.0 - smoothstep(0.005, 0.055, distance_to_limb);
	longitude += sign(longitude) * (edge - original_edge) * follow;
	longitude = center_longitude + clamp(longitude, -edge + 0.004, edge - 0.004);
	return vec2(longitude / TAU + 0.5, source.y / image_size.y);
}

vec4 repair_title_ring_sample(vec4 original, vec2 uv, vec2 dx, vec2 dy) {
	const vec2 image_size = vec2(4096.0, 2048.0);
	vec2 source = uv * image_size;
	// Allow the limb (not a rectangular cutoff) to determine both ring ends.
	if (source.x < 1740.0 || source.x > 2375.0 || source.y < 1070.0 || source.y > 1260.0) return original;
	// Fit the narrow rear arc in source pixels; include its filtered fringes.
	// The wider foreground arc and the rest of the panorama stay untouched.
	float x = source.x - 2048.0;
	float upper = 1143.0 + 0.213 * x + 0.00010 * x * x - 7.0;
	float lower = 1163.0 + 0.196 * x + 0.00020 * x * x + 9.0;
	float stripe = smoothstep(upper - 4.0, upper, source.y) * (1.0 - smoothstep(lower, lower + 4.0, source.y));
	if (stripe <= 0.0) return original;
	// Cover the filtered ring right up to the silhouette, avoiding a bright stub.
	float limb = smoothstep(-0.0011, 0.00015, title_planet_limb(uv));
	if (limb <= 0.0) return original;
	// Reflect adjoining textured patches into the gap instead of smearing
	// two fixed rows across it. Each sample varies over both axes, preserving
	// the fine cloud bands on the illuminated side as well as dark detail.
	float t = smoothstep(upper, lower, source.y);
	vec2 above = title_surface_sample(vec2(source.x, upper - 4.0 - max(0.0, source.y - upper) * 0.78), source.y);
	vec2 below = title_surface_sample(vec2(source.x, lower + 4.0 + max(0.0, lower - source.y) * 0.78), source.y);
	vec4 top = textureGrad(panorama, above, dx, dy);
	vec4 bottom = textureGrad(panorama, below, dx, dy);
	return mix(original, mix(top, bottom, t), stripe * limb);
}

void fragment() {
	vec3 world_ray = normalize((INV_VIEW_MATRIX * vec4(-VIEW, 0.0)).xyz);
	vec3 composed_ray = panorama_basis * world_ray;
	vec3 ray = panorama_orientation * composed_ray;
	vec2 uv = vec2(atan(ray.x, -ray.z) / TAU, -asin(clamp(ray.y, -1.0, 1.0)) / PI);
	vec2 angle = uv + 0.5;
	vec2 angle_dx = dFdx(angle);
	vec2 angle_dy = dFdy(angle);
	angle_dx.x -= round(angle_dx.x);
	angle_dy.x -= round(angle_dy.x);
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
	if (repair_title_ring) sky = repair_title_ring_sample(sky, uv, dx * footprint, dy * footprint);
	vec3 clouds = sky.rgb * panorama_tint.rgb * panorama_brightness;
	if (packed_stars) {
		float level = dot(clouds, vec3(0.2126, 0.7152, 0.0722));
		clouds = max(vec3(0.0), mix(vec3(level), clouds, backdrop_grade.x));
		clouds *= max(0.0, 1.0 + (level - 0.12) * (backdrop_grade.y - 1.0));
		if (cloud_black_point.y > cloud_black_point.x) {
			float perceptual = OUTPUT_IS_SRGB ? level : pow(max(level, 0.0), 1.0 / 2.2);
			clouds *= smoothstep(cloud_black_point.x, cloud_black_point.y, perceptual);
		}
		float cloud_mask = 1.0;
		if (cloud_window.x > 0.0 && cloud_window.y > 0.0) {
			cloud_mask = 1.0 - smoothstep(0.42, 1.0, length((angle - 0.5) / cloud_window));
			clouds *= cloud_mask;
		}
		// Feather two fixed world-direction wells around the standard ship lanes.
		vec2 separation = vec2(abs(abs(composed_ray.x) - 0.27), composed_ray.y * 2.8);
		float protection = (1.0 - smoothstep(0.009, 0.097, dot(separation, separation)))
			* smoothstep(0.35, 0.75, -composed_ray.z) * backdrop_grade.w;
		float stars = sky.a * sky.a * backdrop_light.y * (1.0 - protection);
		if (angular_detail.x > 0.0) {
			vec2 coverage = abs(angle_dx) + abs(angle_dy);
			vec3 points = fine_stars(angle, coverage) * angular_detail.x;
			float dust = smoothstep(0.42, 0.94, cloud_noise(angle.yx * vec2(91.0, 145.0) + vec2(11.5, 37.2)));
			float haze = 0.0;
			if (angular_detail.z > 0.0) {
				vec2 diagonal = vec2(angle.x + 0.68 * angle.y, angle.y - 0.38 * angle.x);
				haze = pow(cloud_noise(diagonal * vec2(64.0, 36.0) + 71.8), 3.0);
			}
			clouds += ((points * (1.0 - protection * 0.55))
				+ panorama_tint.rgb * (dust * angular_detail.y + haze * angular_detail.z) * cloud_mask * (1.0 - protection) * 0.67);
		}
		clouds = (clouds * backdrop_light.z * (1.0 - protection * 0.64)
			+ vec3(0.73, 0.83, 1.0) * stars) * backdrop_light.x;
	}
	vec3 background = clouds + space_color.rgb * 0.08;
	if (system_cloud_gain > 0.0) {
		// In the authored camera's fixed world basis, not the current screen.
		// A feathered distant cloud fades off-axis during cinematic camera moves.
		vec2 local = vec2(composed_ray.x, -composed_ray.y) /
			(max(-composed_ray.z, 0.02) * system_cloud_half_span);
		local -= system_cloud_layout.xy;
		float c = cos(system_cloud_layout.z);
		float s = sin(system_cloud_layout.z);
		local = mat2(vec2(c, s), vec2(-s, c)) * local;
		local.x *= system_cloud_layout.w;
		float edge = (1.0 - smoothstep(0.75, 1.0, max(abs(local.x), abs(local.y)))) * step(composed_ray.z, 0.0);
		vec3 painted = texture(system_cloud_texture, clamp(local * 0.5 + 0.5, vec2(0.0), vec2(1.0))).rgb;
		float peak = max(background.r, max(background.g, background.b));
		float display_peak = OUTPUT_IS_SRGB ? peak : pow(max(peak, 0.0), 1.0 / 2.2);
		// More visible in quiet dark space; keep existing celestial landmarks
		// and bright stars dominant, with especially low ink behind ship lanes.
		float room = 1.0 - 0.80 * smoothstep(0.03, 0.28, display_peak);
		vec2 lane = vec2(abs(abs(composed_ray.x) - 0.27), composed_ray.y * 2.8);
		float lane_protection = (1.0 - smoothstep(0.009, 0.097, dot(lane, lane))) * smoothstep(0.35, 0.75, -composed_ray.z);
		float strength = OUTPUT_IS_SRGB ? system_cloud_gain : pow(system_cloud_gain, 2.2);
		background += painted * strength * edge * room * (1.0 - lane_protection * 0.55);
	}
	ALBEDO = background;
}
