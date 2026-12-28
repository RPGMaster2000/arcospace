shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_never;
// One opaque backdrop: three low-frequency noise samples, one sparse star layer with optional position jitter.
// Scene-local uniforms define the appearance; there is no gameplay/modifier lookup.
uniform vec3 space_color = vec3(0.028, 0.058, 0.11);
uniform vec3 cloud_color = vec3(0.19, 0.29, 0.42);
uniform vec3 accent_color = vec3(0.32, 0.38, 0.50);
uniform float cloud_intensity : hint_range(0.0, 1.0) = 0.1;
uniform bool classic_space = false;
uniform bool starfront_atmosphere = false;
uniform bool starfront_sky_dither = true;
uniform bool authored_cloud_bank = false;
uniform sampler2D authored_cloud_texture : filter_linear_mipmap, repeat_disable;
uniform mat3 authored_cloud_basis = mat3(1.0);
uniform mat3 sky_world_to_art = mat3(1.0);
uniform vec2 authored_cloud_half_span = vec2(0.9, 0.4);
uniform float authored_cloud_mix : hint_range(0.0, 1.0) = 0.68;
uniform float authored_residual_tint_gain : hint_range(1.0, 1.3) = 1.10;
uniform sampler2D clean_nebula_texture : filter_linear_mipmap, repeat_enable;
uniform float atmosphere_hue_limit = 1.0;
uniform vec3 distant_cloud_tint = vec3(0.0);
uniform vec4 atmosphere_grade = vec4(1.0);
uniform float cloud_scale : hint_range(1.0, 12.0) = 4.0;
uniform float animation_speed : hint_range(0.0, 0.1) = 0.0;
uniform float star_density : hint_range(0.0, 1.0) = 0.14;
uniform float star_resolution : hint_range(50.0, 500.0) = 95.0;
uniform float star_size : hint_range(0.4, 1.3) = 1.0;
uniform float star_jitter : hint_range(0.0, 1.0) = 0.0;
uniform bool fine_stars = false;
uniform float star_brightness : hint_range(0.0, 1.0) = 0.35;
uniform float streak_intensity : hint_range(0.0, 1.0) = 0.0;
uniform float rift_intensity : hint_range(0.0, 1.0) = 0.0;
uniform vec2 feature_center = vec2(0.66, 0.50);
uniform float variation_seed = 1.0;
uniform vec3 reference_origin;
uniform float parallax : hint_range(0.0, 0.5) = 0.12;
// These authored tiles are sampled as display color and converted with the rest of the sky.
uniform bool nebula_bank_enabled = false;
uniform sampler2D nebula_bank_texture : filter_linear_mipmap, repeat_enable;
uniform float nebula_bank_gain = 1.9;
uniform float nebula_bank_peak = 0.38;
uniform float nebula_chart_protection = 0.68;
uniform float nebula_edge_boost : hint_range(0.0, 0.7) = 0.34;
uniform float nebula_fade_variation : hint_range(0.0, 0.65) = 0.42;
uniform bool nebula_punctuated = false;
uniform float nebula_black_floor = 0.16;
uniform float nebula_exposure = 0.0;
uniform float nebula_source_gain = 1.0;
uniform float nebula_filament_peak : hint_range(0.38, 0.80) = 0.62;
uniform vec3 nebula_highlight_tint = vec3(1.0);
uniform vec2 nebula_uv_scale = vec2(5.0, 4.0);
uniform vec2 nebula_uv_offset = vec2(0.0);
uniform float nebula_bank_slope = 0.62;
uniform float nebula_copper_mix = 0.0;
// Author the backdrop in display color so a low-energy cloud does not lift
// the whole map when Mobile blends in linear space.
vec3 display_to_linear(vec3 color) {
	return mix(color / 12.92, pow((color + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), color));
}
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
// A single far-depth surface avoids visible sphere facets on Mobile Vulkan.
void vertex() {
	// Move a tiny amount inside the clip boundary so the backdrop survives
	// far-depth quantization. It remains behind ordinary map geometry.
	POSITION = vec4(VERTEX.xy, CLIP_SPACE_FAR + 0.00001, 1.0);
}
void fragment() {
	vec4 view_ray = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, 1.0, 1.0);
	vec3 direction = normalize(mat3(INV_VIEW_MATRIX) * view_ray.xyz);
	// Intersect the direction with the same virtual sky sphere. Translation
	// affects distant stars by a fraction of the foreground dust motion.
	vec3 offset = (CAMERA_POSITION_WORLD - reference_origin) * parallax / 70.0;
	offset /= max(1.0, length(offset) / 0.85);
	float along = dot(offset, direction);
	vec3 sample_direction = normalize(offset + direction * (sqrt(1.0 - dot(offset, offset) + along * along) - along));
	// Authored camera pitch compensation is fixed in world space, not screen-locked.
	sample_direction = sky_world_to_art * sample_direction;
	vec2 panorama = vec2(atan(sample_direction.z, sample_direction.x) / TAU + 0.5,
		asin(clamp(sample_direction.y, -1.0, 1.0)) / PI + 0.5);
	vec2 uv = panorama * vec2(2.4, 1.0);
	float t = TIME * animation_speed;
	vec2 p = uv * cloud_scale + vec2(variation_seed, t);
	float n = noise(p) * 0.60 + noise(p * 2.03 + vec2(t, 4.1)) * 0.28 + noise(p * 4.1) * 0.12;
	float cloud_mask = classic_space ? smoothstep(0.66, 0.94, n) : smoothstep(0.22, 0.85, n);
	vec3 color = space_color + mix(cloud_color, accent_color, smoothstep(0.45, 0.8, n)) * cloud_mask * cloud_intensity;
	if (nebula_bank_enabled && !starfront_atmosphere) {
		vec3 painted = texture(nebula_bank_texture, panorama * nebula_uv_scale + nebula_uv_offset).rgb;
		float glow = max(painted.r, max(painted.g, painted.b));
		float chroma = glow - min(painted.r, min(painted.g, painted.b));
		// Cap baked stars without flattening the lower-luminance filaments.
		vec3 copper = vec3(glow, glow * 0.42, glow * 0.23);
		painted = mix(painted, copper, nebula_copper_mix * smoothstep(0.04, 0.26, chroma));
		if (nebula_punctuated) {
			// A black point and a soft shoulder on the source, not a grey mask
			// or a screen-shaped hole. Dark pixels contribute almost no light.
			float y = dot(painted, vec3(0.2126, 0.7152, 0.0722));
			float saturated = smoothstep(0.15, 0.56, chroma / max(glow, 0.001));
			float source_level = mix(y, glow, 0.66) * nebula_source_gain * exp2(nebula_exposure);
			float body = smoothstep(nebula_black_floor, max(nebula_black_floor + 0.18, 0.66), source_level);
			float knots = smoothstep(0.47, 0.81,
				noise(panorama * vec2(15.0, 18.0) + nebula_uv_offset * 9.0) * 0.72 + n * 0.28);
			float peak = pow(body, 2.8) * mix(0.27, 1.0, knots) * saturated;
			// A cool muted body and a few bright knots share the same texture.
			vec3 ink = mix(vec3(y), painted, mix(0.32, 0.92, body * saturated)) / max(glow, 0.001);
			float ambient = body * body * (0.024 + 0.065 * saturated);
			// Hue belongs to the lit gas, not the space floor or analytic stars.
			vec3 tint = nebula_highlight_tint / max(max(nebula_highlight_tint.r,
				max(nebula_highlight_tint.g, nebula_highlight_tint.b)), 0.001);
			ink = mix(ink, tint * max(ink.r, max(ink.g, ink.b)), peak * 0.42);
			vec3 gas = ink * (ambient + peak * nebula_filament_peak);
			// The source has white star cores inside colored halos. A
			// saturation-only boost erased the cores but lit the halos,
			// turning those stars into dark holes. A separate luminance
			// shoulder restores bright cores without lifting neutral fog.
			float core = smoothstep(0.42, 0.98, y) * (1.0 - saturated) * 0.73;
			color += max(gas, vec3(core));
		} else {
			vec2 chart_pos = (SCREEN_UV - vec2(0.5, 0.49)) / vec2(0.43, 0.40);
			float chart_distance = length(chart_pos);
			float perimeter = smoothstep(0.72, 1.38, chart_distance);
			float peak_gain = min(nebula_bank_gain * (1.0 + nebula_edge_boost * perimeter),
				nebula_bank_peak / max(glow, 0.001));
			// Feather the shoulder with broad, stationary cloud contours, not pixel grain.
			// Keep the quiet core undisturbed and reuse the world-space sky noise for detail.
			float shoulder = smoothstep(0.42, 0.85, chart_distance);
			float contour = (noise(chart_pos * vec2(2.2, 2.9) + nebula_uv_offset * 6.0) - 0.5) * 0.75
				+ (n - 0.5) * 0.25;
			float chart = 1.0 - smoothstep(0.40, 1.36, chart_distance + contour * nebula_fade_variation * shoulder);
			float diagonal = abs(SCREEN_UV.y - 0.50 + (SCREEN_UV.x - 0.50) * nebula_bank_slope);
			float bank = mix(0.33, 1.0, 1.0 - smoothstep(0.14, 0.56, diagonal));
			color += painted * peak_gain * bank * (1.0 - chart * nebula_chart_protection);
		}
	}
	if (starfront_atmosphere && nebula_bank_enabled) {
		// Shape the light itself, not the finished frame. Model fill and HUD
		// are independent; the sky does not borrow their colors.
		vec3 bearing = normalize(vec3(0.31, -0.44, -0.84));
		vec3 broad_bearing = normalize(vec3(-0.15, -0.50, -0.86));
		float key = pow(max(dot(sample_direction, bearing), 0.0), 23.0);
		float broad = pow(max(dot(sample_direction, broad_bearing), 0.0), 5.2);
		vec2 flow_uv = sample_direction.xy * vec2(3.2, 4.8) + variation_seed * vec2(0.41, 0.18);
		float flow = noise(flow_uv + vec2(noise(flow_uv * 0.72), 0.0));
		float billows = smoothstep(0.32, 0.79, 0.71 * flow + 0.29 * noise(flow_uv * 2.45 + vec2(2.3, 5.1)));
		float light = broad * (0.115 + billows * 0.150) + key * 0.115;
		vec3 dominant = nebula_highlight_tint / max(0.001, max(max(nebula_highlight_tint.r, nebula_highlight_tint.g), nebula_highlight_tint.b));
		float luma = dot(dominant, vec3(0.2126, 0.7152, 0.0722));
		vec3 hue = mix(vec3(0.39), dominant, 0.82) * clamp(0.58 / max(0.001, luma), 0.76, 1.13);
		float inherited_filament = 0.0;
		if (!authored_cloud_bank) {
			vec3 filament = texture(clean_nebula_texture, panorama * nebula_uv_scale + nebula_uv_offset).rgb;
			float source = max(filament.r, max(filament.g, filament.b));
			float shape = smoothstep(nebula_black_floor, 0.74, source * 1.28);
			inherited_filament = shape * (0.032 + shape * 0.128) * (1.0 - 0.58 * broad);
		}
		float level = (light * atmosphere_grade.x + inherited_filament * atmosphere_grade.y * nebula_filament_peak) * exp2(nebula_exposure);
		float residual_tint_gain = authored_cloud_bank ? authored_residual_tint_gain : 1.0;
		vec3 procedural_glow = hue * min(0.34, level * residual_tint_gain) * atmosphere_hue_limit;
		if (authored_cloud_bank) {
			// A fixed direction on the world sky. The plate gets softer at its
			// angular edges and replaces the same cloud budget; no extra draw.
			vec3 bank_ray = authored_cloud_basis * sample_direction;
			vec2 local = vec2(bank_ray.x, -bank_ray.y) / (max(-bank_ray.z, 0.02) * authored_cloud_half_span);
			float edge = (1.0 - smoothstep(0.77, 1.0, max(abs(local.x), abs(local.y)))) * step(bank_ray.z, 0.0);
			vec3 painted = texture(authored_cloud_texture, clamp(local * 0.5 + 0.5, vec2(0.0), vec2(1.0))).rgb;
			float peak = max(painted.r, max(painted.g, painted.b));
			float coverage = smoothstep(0.10, 0.32, peak) * edge * authored_cloud_mix * clamp(atmosphere_grade.y, 0.0, 1.0);
			vec3 cloud = painted * (0.50 + 0.10 * clamp(atmosphere_grade.x, 0.0, 1.0));
			procedural_glow = mix(procedural_glow, cloud, coverage);
		}
		color += procedural_glow;
		if (atmosphere_grade.z > 0.0) {
			vec3 far_direction = normalize(vec3(-0.29, -0.78, -0.57));
			float far_lobe = pow(max(dot(sample_direction, far_direction), 0.0), 26.0);
			float cloud = mix(0.33, 1.0, noise(flow_uv * 2.4 + vec2(9.2, 17.1)));
			color += distant_cloud_tint * far_lobe * cloud * atmosphere_grade.z
				* (1.0 - smoothstep(0.11, 0.24, light));
		}
	}
	// One analytic world-space grid, not a second texture or moving noise.
	vec2 star_uv = uv * star_resolution;
	vec2 cell = floor(star_uv);
	vec2 random_position = vec2(hash(cell + variation_seed + 17.3), hash(cell.yx + variation_seed + 53.9));
	vec2 center = mix(vec2(0.5), vec2(0.20) + random_position * 0.60, star_jitter);
	vec2 spot = fract(star_uv) - center;
	float stars = 0.0;
	vec3 star_color = mix(vec3(0.53, 0.70, 0.94), vec3(1.0, 0.84, 0.64), random_position.x * 0.6);
	if (fine_stars) {
		// Keep the higher density of dim pinpoints and the rare luminous stars
		// in one layer. A compact, pixel-footprint filter makes each point
		// visible at phone resolution without a large halo or screen-locked snap.
		float present = step(1.0 - star_density, hash(cell + variation_seed));
		float rare = step(0.983, hash(cell + 71.9));
		if (starfront_atmosphere) {
			vec2 change_x = dFdx(star_uv);
			vec2 change_y = dFdy(star_uv);
			vec2 pixel = max(vec2(length(vec2(change_x.x, change_y.x)),
				length(vec2(change_x.y, change_y.y))), vec2(0.001));
			float footprint = max(pixel.x, pixel.y);
			// Stable centers stay inside their cells. Work in approximate screen
			// pixels so tall equirectangular cells cannot make giant oval stars.
			center = mix(vec2(0.5), vec2(0.29) + random_position * 0.42, star_jitter);
			vec2 cell_pos = fract(star_uv);
			vec2 point_px = (cell_pos - center) / pixel;
			float rank = pow(random_position.y, 1.65);
			float radius = mix(0.34, 0.57, rank) * (star_size / 0.69);
			float peak = mix(0.24, 1.0, rank);
			stars = peak * (1.0 - smoothstep(max(0.0, radius - 0.34), radius + 0.38, length(point_px)));
			// Rare, warmer/whiter stars get a tiny cross at high contrast;
			// every other point is sub-two-pixel, not a stylized star shape.
			vec2 axes = abs(point_px);
			float rays = (1.0 - smoothstep(0.06, 0.46, min(axes.x, axes.y)))
				* (1.0 - smoothstep(0.46, 1.3, max(axes.x, axes.y)));
			stars += rare * (stars * 0.28 + rays * 0.25);
			star_color = mix(star_color, vec3(0.93, 0.96, 1.0), 0.45 + rank * 0.35);
			// At very coarse render scales or near the angular seam a cell can
			// be undersampled. Fade its support rather than aliasing a new dot.
			// The boundary term also prevents discontinuities at cell borders.
			float cell_edge = min(min(cell_pos.x, cell_pos.y), min(1.0 - cell_pos.x, 1.0 - cell_pos.y));
			stars *= present * (1.0 - smoothstep(0.48, 0.90, footprint))
				* smoothstep(0.0, min(0.12, footprint * 0.20), cell_edge);
		} else {
			// Preserve the older analytic calibration for non-atmospheric skies.
			vec2 pixel = max(fwidth(star_uv), vec2(0.001));
			float footprint = max(pixel.x, pixel.y);
			float core = max(0.048 * star_size, min(0.23, footprint * 0.34));
			float softness = clamp(footprint * 0.33, 0.009, 0.19);
			float spread = min(0.24, core + rare * 0.045);
			stars = present * (1.0 - smoothstep(max(0.0, spread - softness), spread + softness, length(spot)));
			stars *= mix(0.31, 1.0, pow(random_position.y, 2.4));
			float axes = min(abs(spot.x), abs(spot.y));
			float rays = (1.0 - smoothstep(0.006, max(0.02, softness * 0.77), axes))
				* (1.0 - smoothstep(0.09, 0.35, max(abs(spot.x), abs(spot.y))));
			stars += present * rare * (stars * 0.52 + rays * 0.27);
		}
	} else {
		float radius = mix(0.14, mix(0.085, 0.175, pow(hash(cell + 92.7), 2.0)), star_jitter);
		float edge = max(length(fwidth(uv * star_resolution)) * 0.5, 0.015);
		// Keep distant stars legible on compact output without expanding them into
		// large halos. Their positions remain fixed in the world-relative field.
		radius *= star_size;
		radius = max(radius, min(edge, 0.16) * star_jitter * star_size);
		stars = (1.0 - smoothstep(max(0.0, radius - edge), radius + edge, length(spot))) * step(1.0 - star_density, hash(cell + variation_seed));
		stars *= mix(1.0, 0.42 + pow(random_position.y, 3.0) * 0.58, star_jitter);
		if (star_jitter == 0.0) {
			stars = (1.0 - smoothstep(0.025, 0.14, length(spot))) * step(1.0 - star_density, hash(cell + variation_seed));
		}
	}
	color += star_color * stars * star_brightness;
	// Sparse, gently moving streaks rather than full-screen lightning flashes.
	float streak = exp(-abs(uv.y - 0.45 - sin(uv.x * 4.0 + t) * 0.16 - sin(uv.x * 15.0 - t) * 0.015) * 230.0);
	color += accent_color * streak * streak_intensity * smoothstep(0.5, 0.85, n);
	vec2 r = (panorama - feature_center) * vec2(2.4, 1.0);
	float ring = exp(-abs(length(r) - 0.34 - sin(atan(r.y, r.x) * 3.0 + t) * 0.018) * 100.0);
	color += accent_color * ring * rift_intensity * (0.7 + 0.3 * n);
	vec3 output_color = OUTPUT_IS_SRGB ? color : display_to_linear(color);
	if (starfront_atmosphere && starfront_sky_dither) {
		// Static pixel noise rounds a smooth gradient before the scene buffer
		// quantizes it. Do not dither the HUD, geometry, or other sky profiles.
		float grain = fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715)))) - 0.5;
#if CURRENT_RENDERER == RENDERER_MOBILE
		// Mobile's default packed RGB10 scene buffer spans 0..2 in linear space.
		output_color = max(output_color + grain * (2.0 / 1023.0), vec3(0.0));
#else
		vec3 display_dithered = max(color + grain * (1.0 / 255.0), vec3(0.0));
		output_color = OUTPUT_IS_SRGB ? display_dithered : display_to_linear(display_dithered);
#endif
	}
	ALBEDO = output_color;
}
