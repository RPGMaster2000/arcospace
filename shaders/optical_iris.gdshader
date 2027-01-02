shader_type canvas_item;
render_mode unshaded;

// Original rounded-octagonal aperture. One texture-free compositing pass,
// shaped in screen-height units so the lens does not stretch on phones.
uniform vec2 anchor = vec2(0.5);
uniform float aspect = 1.777778;
uniform float openness : hint_range(0.0, 1.0) = 1.0;
uniform vec4 plate : source_color = vec4(0.027, 0.071, 0.122, 1.0);
uniform vec4 accent : source_color = vec4(0.32, 0.75, 0.90, 1.0);

void fragment() {
	vec2 metric = vec2(aspect, 1.0);
	vec2 p = (UV - anchor) * metric;
	float reach = length(max(anchor, 1.0 - anchor) * metric) * 1.10 + 0.05;
	const float blades = 8.0;
	const float sector = TAU / blades;
	float angle = atan(p.y, p.x + 0.000001);
	// The profile remains convex: no pointed star or copied emblem.
	float phase = angle + (1.0 - openness) * 0.21;
	float face = mod(phase + sector * 0.5, sector) - sector * 0.5;
	float distance_to_center = length(p) * mix(1.0, cos(face) / cos(PI / blades), 0.45);
	float edge = distance_to_center - reach * openness;
	float cover = smoothstep(-0.006, 0.006, edge);
	float glint = 1.0 - smoothstep(0.0015, 0.0058, abs(edge));
	float feather = 1.0 - smoothstep(0.007, 0.032, abs(edge));
	// Short mechanically segmented trim and one quieter concentric register.
	float segment = smoothstep(0.04, 0.13, abs(face));
	float outer = (1.0 - smoothstep(0.001, 0.003, abs(edge - 0.027))) * segment;
	float blade_tone = (0.5 + 0.5 * cos(face * blades + 0.35)) * (1.0 - smoothstep(0.018, 0.15, max(edge, 0.0)));
	float active = smoothstep(0.0, 0.10, openness) * (1.0 - smoothstep(0.90, 1.0, openness));
	vec3 ink = mix(plate.rgb, accent.rgb, active * (0.11 * blade_tone + 0.15 * feather + 0.15 * outer + 0.58 * glint));
	float alpha = max(cover, active * (0.24 * feather + 0.52 * glint));
	// Explicit endpoints: fully covered before ownership handoff, fully clear
	// at the end, even with an off-axis anchor or atypical aspect ratio.
	if (openness <= 0.0) {
		ink = plate.rgb;
		alpha = 1.0;
	} else if (openness >= 1.0) {
		alpha = 0.0;
	}
	COLOR = vec4(ink, alpha);
}
