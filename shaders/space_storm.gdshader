shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;

// Reuse the painted Starfront cloud plates as density maps (not as opaque
// rectangles). Every sample is clipped inside the actual ellipsoid section.
uniform sampler2D cloud_plate : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D veil_plate : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D fog_plate : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 storm_color : source_color;
uniform float phase;
uniform float density;
uniform float layer;
uniform float front_strength = 0.0;
uniform int shape_profile = 0;
uniform float pattern_angle;
uniform vec2 pattern_offset;
uniform float pattern_flip = 1.0;
uniform float pattern_scale = 1.0;
uniform float drift_amount = 0.0;
uniform float motion_enabled = 1.0;
uniform float mobile_lift = 0.0;

float plate_density(vec3 sample_color) {
	// Max channel also preserves the fine structure of saturated plates.
	return pow(max(max(sample_color.r, sample_color.g), sample_color.b), mix(0.5, 0.33, mobile_lift));
}

// Analytic ellipsoidal puffs, no particles, 3D noise or ray marching.
// Vary their size and overlap so the body reads as a cloud, not a flat ribbon.
float soft_puff(vec2 p, vec2 center, vec2 axes) {
	vec2 d = (p - center) / axes;
	return 1.0 - smoothstep(0.06, 1.0, dot(d, d));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float radius = length(p);
	// Broad, deliberately irregular feather rather than a visible ellipse.
	float edge = 1.0 - smoothstep(0.62, 1.0, radius);
	// The outer support never moves. Some fronts have slow, bounded internal
	// motion; reduced motion uses one stable phase for the exact same storm.
	float t = TIME * motion_enabled;
	float drift_phase = mod(t, 96.0) * (6.2831853 / 96.0) + phase;
	vec2 current = vec2(sin(drift_phase), cos(drift_phase * 2.0 + phase)) * drift_amount;
	float co = cos(pattern_angle);
	float si = sin(pattern_angle);
	vec2 q = mat2(vec2(co, si), vec2(-si, co)) * (p + current);
	q.x *= pattern_flip;
	// Shape and plate are independent. Distances describe diffuse bands and
	// cloud masses, not lines; all contours dissolve before the region edge.
	float silhouette = 1.0;
	vec2 v = q;
	float ripples = 0.045 * sin(v.x * 11.0 + phase) +
		0.035 * sin(v.y * 13.0 - phase + layer);
	if (shape_profile == 1) {
		// Broken archipelago: two offset, irregular lobes with a soft seam.
		float a = length((v - vec2(-0.31, -0.22)) * vec2(1.05, 1.58));
		float b = length((v - vec2(0.31, 0.25)) * vec2(1.18, 1.55));
		silhouette = 1.0 - smoothstep(0.29, 0.69, min(a, b) + ripples);
		q.y += 0.26 * smoothstep(-0.25, 0.4, q.x) - 0.11;
		q.x *= 1.17;
	} else if (shape_profile == 2) {
		// Sweep a curved crescent around a smaller, diffuse inner cloud.
		float arc = length((v - vec2(-0.18, 0.10)) * vec2(0.91, 1.16));
		float band = abs(arc - 0.55) + ripples;
		silhouette = (1.0 - smoothstep(0.15, 0.41, band)) *
			smoothstep(-0.76, 0.02, v.y + 0.34 * v.x);
		float twist = 2.45 * (1.0 - clamp(radius, 0.0, 1.0));
		float ct = cos(twist);
		float st = sin(twist);
		q = mat2(vec2(ct, st), vec2(-st, ct)) * q;
	} else if (shape_profile == 3) {
		// Long sinuous river / squall: a wide S-shaped ribbon.
		float river = 0.36 * sin(v.x * 3.8);
		silhouette = 1.0 - smoothstep(0.10, 0.44, abs(v.y - river) + ripples);
		q.y -= river;
		q.y *= 1.6;
	} else if (shape_profile == 4) {
		// Turbulent bloom: asymmetrical billows of different scales.
		float a = length((v - vec2(-0.22, 0.08)) * vec2(1.15, 1.0));
		float b = length((v - vec2(0.36, -0.26)) * vec2(1.72, 1.35));
		float c = length((v - vec2(0.20, 0.43)) * vec2(1.65, 1.9));
		silhouette = 1.0 - smoothstep(0.30, 0.68, min(a, min(b, c)) + ripples);
		q += vec2(sin(v.y * 3.4), cos(v.x * 3.6)) * 0.16;
	} else if (shape_profile == 5) {
		// Fan: several separated wispy arms from a shared core.
		float sector = atan(v.y + 0.12, v.x + 0.36);
		float arms = 0.5 + 0.5 * cos(sector * 5.0 + radius * 2.4);
		silhouette = mix(1.0, smoothstep(0.24, 0.86, arms), smoothstep(0.05, 0.54, radius));
		silhouette *= 1.0 - smoothstep(0.50, 0.98, length(v + vec2(0.16, 0.0)));
		q.y += 0.21 * sin(q.x * 4.0 + phase);
	} else {
		// Forked ion front: two branching, feathered cloud bands.
		float sweep = 0.17 * sin(v.x * 3.4);
		float fork = 0.48 * smoothstep(-0.35, 0.75, v.x);
		float branch = min(abs(v.y - sweep - fork), abs(v.y - sweep + fork * 0.67));
		silhouette = 1.0 - smoothstep(0.10, 0.37, branch + ripples);
		q.y -= sweep;
	}
	// Independent texture domains, rather than repeating the same plate
	// at three heights. A broad third texture supplies the fog body.
	vec2 sample_uv = vec2(0.5) + q * vec2(0.32, 0.31) * pattern_scale + pattern_offset;
	float core = plate_density(texture(cloud_plate, sample_uv).rgb);
	vec2 veil_q = vec2(-q.y, q.x) * vec2(0.76, 0.91);
	vec2 veil_uv = vec2(0.49, 0.52) + veil_q * 0.29
		+ vec2(sin(phase + layer), cos(phase + layer)) * 0.085 - current * 0.07;
	float veil = plate_density(texture(veil_plate, veil_uv).rgb);
	vec2 fog_uv = vec2(0.53, 0.47) + (v + vec2(0.11, -0.08)) * 0.21
		- pattern_offset * 0.5 + current * 0.04;
	float fog_sample = plate_density(texture(fog_plate, fog_uv).rgb);
	float structure = smoothstep(0.15, 0.74, core);
	float wisps = smoothstep(0.13, 0.65, veil);
	float ridge = smoothstep(0.51, 0.94, core);
	// Broad, uneven softly shaded puffs, broken up by independent cloud art.
	// Keep them inside the existing irregular outline and fade before the
	// exact ellipsoid edge. No extra transparent surfaces are required.
	vec2 fog_point = v + vec2(0.10 * sin(v.y * 3.2 + phase), 0.08 * cos(v.x * 3.6 - phase));
	float puff_a = soft_puff(fog_point, vec2(-0.25, -0.11), vec2(0.57, 0.45));
	float puff_b = soft_puff(fog_point, vec2(0.26, 0.12), vec2(0.48, 0.63));
	float puff_c = soft_puff(fog_point, vec2(-0.02, 0.34), vec2(0.48, 0.41));
	float fog_body = max(puff_a, max(puff_b, puff_c)) * (0.32 + 0.68 * smoothstep(0.11, 0.72, fog_sample));
	float cloud = structure * 0.68 + wisps * 0.32;
	float feather = mix(0.23 * wisps, 1.0, silhouette) *
		(0.65 + 0.35 * smoothstep(0.10, 0.70, core));
	float glimmer = (0.5 + 0.5 * sin(t * 0.22 + phase)) * motion_enabled *
		drift_amount * 0.55 * ridge;
	// Lower sheets suggest shadowed bulk; top/fine folds catch light.
	float depth_shade = 0.81 + 0.17 * smoothstep(-0.65, 0.65, layer) + 0.17 * fog_sample;
	vec3 ink = storm_color.rgb * (0.84 + structure * 0.35) * depth_shade;
	vec3 silver = mix(storm_color.rgb, vec3(0.84, 0.91, 1.0), 0.40);
	ALBEDO = mix(ink, silver * 1.12, ridge * 0.65 + glimmer);
	float strength = mix(1.05, 1.26, front_strength) * mix(1.0, 1.21, mobile_lift);
	// Soft-knee opacity compression: faint textured folds get a lift;
	// bright folds approach a ceiling rather than blowing out. No
	// constant opacity floor outside the silhouette or the saved region.
	float textured_floor = 0.045 * silhouette * smoothstep(0.04, 0.34, core + veil * 0.35);
	float fog_mass = fog_body * (0.17 + 0.43 * silhouette);
	float raw = density * strength * (feather * (cloud * 1.18 + ridge * 0.23) + fog_mass * 0.42 + textured_floor);
	float balanced = 0.68 * raw / (0.34 + raw);
	ALPHA = edge * min(0.52, balanced);
}
