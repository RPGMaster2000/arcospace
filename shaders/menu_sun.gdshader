shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;
// One occludable billboard: warm disc, corona and restrained optical streaks.
uniform vec4 sun_color : source_color = vec4(1.0, 0.76, 0.4, 1.0);
// Default preserves title/battle presentation; map materials may enlarge the core.
uniform float core_scale : hint_range(1.0, 2.0) = 1.0;
// Map-only optical calibration; defaults retain menu and combat appearance.
uniform float corona_spread = 1.0;
uniform float corona_strength = 1.0;
uniform float core_whitening = 0.0;
uniform bool map_corona_visibility = false;
// Starfront map contribution; other scenes keep their own solar look.
uniform float starfront_surface_heat = 0.0;
varying float source_visibility;
uniform float flare_intensity : hint_range(0.0, 1.0) = 0.22;
void vertex() {
	vec4 source_clip = PROJECTION_MATRIX * VIEW_MATRIX * MODEL_MATRIX * vec4(0.0,0.0,0.0,1.0);
	vec2 source_uv = source_clip.xy / max(source_clip.w,0.0001) * 0.5 + 0.5;
	float edge = min(min(source_uv.x,1.0-source_uv.x),min(source_uv.y,1.0-source_uv.y));
	source_visibility = source_clip.w > 0.0 ? smoothstep(-0.03,0.04,edge) : 0.0;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}
float surface_hash(highp vec2 cell) {
	highp vec3 p = fract(vec3(cell.xyx) * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}
float surface_noise(highp vec2 position) {
	vec2 cell = floor(position);
	vec2 blend = fract(position);
	blend = blend * blend * (3.0 - 2.0 * blend);
	vec4 corners;
	if (starfront_surface_heat > 0.0) {
		corners = vec4(surface_hash(cell), surface_hash(cell + vec2(1.0, 0.0)), surface_hash(cell + vec2(0.0, 1.0)), surface_hash(cell + vec2(1.0)));
	} else {
		vec4 phases = dot(cell, vec2(127.1, 311.7)) + vec4(0.0, 127.1, 311.7, 438.8);
		corners = fract(sin(phases) * 43758.5453);
	}
	return mix(mix(corners.x, corners.y, blend.x), mix(corners.z, corners.w, blend.x), blend.y);
}
void fragment() {
	vec2 p = (UV - vec2(0.5)) * 2.0;
	float r = length(p);
	float disc = 1.0 - smoothstep(0.10 * core_scale, 0.14 * core_scale, r);
	float corona = exp(-r * 9.0 / (core_scale * corona_spread)) * 0.65 * corona_strength;
	float rays = (exp(-abs(p.y) * 100.0) + exp(-abs(p.x) * 65.0) * 0.3) * exp(-r * 3.0);
	float fade = 1.0 - smoothstep(0.7, 1.0, r);
	ALBEDO = mix(sun_color.rgb, vec3(1.0), core_whitening * (1.0 - smoothstep(0.02 * core_scale, 0.11 * core_scale, r)));
	if (map_corona_visibility) {
		float core_radius = 0.14 * core_scale;
		float pixels = max(fwidth(r), 0.001);
		disc = 1.0 - smoothstep(core_radius - pixels, core_radius + pixels, r);
		float altitude = max(0.0, r - core_radius);
		float halo = exp(-altitude * 16.0 / corona_spread) * (1.0 - smoothstep(0.05, 0.16, altitude));
		corona = halo * 0.43 * corona_strength;
		float warmth = smoothstep(0.04, 0.24, sun_color.r - sun_color.b);
		vec3 amber = OUTPUT_IS_SRGB ? vec3(1.0, 0.48, 0.12) : vec3(1.0, 0.196, 0.013);
		vec3 plasma = mix(sun_color.rgb, amber, 0.45 * warmth);
		ALBEDO = mix(sun_color.rgb, amber, 0.80 * warmth);
		if (disc > 0.0) {
			vec2 local = p / core_radius;
			float cells = surface_noise(local * 12.0) * 0.67 + surface_noise(local * 28.0) * 0.33;
			float facing = sqrt(max(0.0, 1.0 - dot(local, local)));
			float heat = 0.16 + 0.40 * facing + 0.31 * cells;
			vec3 photosphere = mix(plasma * 0.72, vec3(1.0, 0.98, 0.87), heat);
			ALBEDO = mix(ALBEDO, photosphere, smoothstep(0.0, 0.8, disc));
		}
		if (starfront_surface_heat > 0.0) {
			vec3 hot_edge = OUTPUT_IS_SRGB ? vec3(1.0, 0.45, 0.095) : vec3(1.0, 0.17, 0.009);
			vec3 hot_cells = OUTPUT_IS_SRGB ? vec3(1.0, 0.97, 0.68) : vec3(1.0, 0.902, 0.42);
			if (disc > 0.0) {
				vec2 local = p / core_radius;
				vec2 rotated = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * local;
				float granules = surface_noise(local * 19.0) * 0.55 + surface_noise(rotated * 43.0) * 0.45;
				float center_heat = sqrt(max(0.0, 1.0 - dot(local, local)));
				float mottled_heat = clamp(0.21 + 0.49 * center_heat + 0.34 * granules, 0.0, 0.96);
				vec3 orange_rim = mix(hot_edge * 0.84, hot_cells, mottled_heat);
				float photosphere_rim = smoothstep(0.80, 0.99, r / core_radius);
				orange_rim = mix(orange_rim, hot_edge, photosphere_rim * 0.76);
				ALBEDO = mix(ALBEDO, orange_rim, starfront_surface_heat);
			} else {
				float compact_halo = exp(-altitude * 10.2) * (1.0 - smoothstep(0.075, 0.21, altitude));
				corona += compact_halo * 0.43 * starfront_surface_heat;
				ALBEDO = mix(ALBEDO, hot_edge, starfront_surface_heat);
			}
		}
	}
	float optical_visibility = map_corona_visibility ? source_visibility : 1.0;
	ALPHA = clamp((disc + (corona + rays * flare_intensity) * optical_visibility) * fade, 0.0, 1.0);
}
