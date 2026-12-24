shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;

// Reuse the painted Starfront cloud plates as density maps (not as opaque
// rectangles). Every sample is clipped inside the actual ellipsoid section.
uniform sampler2D cloud_plate : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 storm_color : source_color;
uniform float phase;
uniform float density;
uniform float layer;
uniform float front_strength = 0.0;
uniform int shape_profile = 0;
uniform float pattern_angle;
uniform vec2 pattern_offset;
uniform float pattern_flip = 1.0;
uniform float drift_amount = 0.0;
uniform float motion_enabled = 1.0;

float plate_density(vec3 sample_color) {
	// Max channel also preserves the fine structure of saturated plates.
	return sqrt(max(max(sample_color.r, sample_color.g), sample_color.b));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float radius = length(p);
	float edge = 1.0 - smoothstep(0.73, 1.0, radius);
	// The outer support never moves. Some fronts have slow, bounded internal
	// motion; reduced motion uses one stable phase for the exact same storm.
	float t = TIME * motion_enabled;
	float drift_phase = mod(t, 96.0) * (6.2831853 / 96.0) + phase;
	vec2 current = vec2(sin(drift_phase), cos(drift_phase * 2.0 + phase)) * drift_amount;
	float co = cos(pattern_angle);
	float si = sin(pattern_angle);
	vec2 q = mat2(vec2(co, si), vec2(-si, co)) * (p + current);
	q.x *= pattern_flip;
	// The art is not merely rotated: three distinct flow geometries break up
	// the otherwise identical elliptical silhouettes.
	if (shape_profile == 1) {
		// Broken banks: offset the two halves across a soft, oblique seam.
		q.y += 0.23 * smoothstep(-0.25, 0.4, q.x) - 0.10;
		q.x *= 1.17;
	} else if (shape_profile == 2) {
		// Curl the dust ridge around the centre without rotating the hazard.
		float twist = 1.65 * (1.0 - clamp(radius, 0.0, 1.0));
		float ct = cos(twist);
		float st = sin(twist);
		q = mat2(vec2(ct, st), vec2(-st, ct)) * q;
		q.y += 0.17 * sin(q.x * 2.8 + phase + layer);
	} else {
		// Thin, branching fronts sweep diagonally through the volume.
		q.y += 0.09 * sin(q.x * 2.6 + phase + layer);
	}
	vec2 sample_uv = vec2(0.5) + q * vec2(0.32, 0.31) + pattern_offset;
	float core = plate_density(texture(cloud_plate, sample_uv).rgb);
	float veil = plate_density(texture(cloud_plate, sample_uv * 0.68 + vec2(0.13, 0.16) +
		vec2(sin(phase + layer), cos(phase + layer)) * 0.09 - current * 0.06).rgb);
	float structure = smoothstep(0.15, 0.74, core);
	float wisps = smoothstep(0.13, 0.65, veil);
	float ridge = smoothstep(0.51, 0.94, core);
	// Light rims and translucent folds, not a uniform coloured disk.
	float cloud = structure * 0.84 + wisps * 0.16;
	float glimmer = (0.5 + 0.5 * sin(t * 0.22 + phase)) * motion_enabled *
		drift_amount * 0.55 * ridge;
	vec3 ink = storm_color.rgb * (0.72 + structure * 0.55);
	vec3 silver = mix(storm_color.rgb, vec3(0.84, 0.91, 1.0), 0.40);
	ALBEDO = mix(ink, silver * 1.24, ridge * 0.72 + glimmer);
	float strength = mix(1.05, 1.26, front_strength);
	ALPHA = edge * min(0.76, density * strength * (0.020 + cloud * 0.96 + ridge * 0.20));
}
