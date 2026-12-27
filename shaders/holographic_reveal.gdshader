shader_type canvas_item;
render_mode unshaded;

// A single, texture-free canvas pass. Progress 0 is an opaque plate; 1
// is fully clear, including the last corner on very wide displays.
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform vec4 accent : source_color = vec4(0.28, 0.77, 0.92, 1.0);
uniform vec4 plate : source_color = vec4(0.027, 0.052, 0.083, 1.0);

void fragment() {
	vec4 incoming = COLOR;
	float axis = UV.x * 0.76 + UV.y * 0.24;
	// Coarse, deliberately irregular scan segments, not a hard geometric wipe.
	float bands = floor(UV.y * 21.0);
	float offset = sin(bands * 2.37) * 0.012 + sin(UV.y * 31.0) * 0.009;
	float edge = mix(-0.15, 1.15, progress);
	float residual = axis + offset - edge;
	float cover = smoothstep(-0.09, 0.09, residual);
	float rim = smoothstep(-0.105, -0.035, residual) * (1.0 - smoothstep(0.015, 0.10, residual));
	float filament = 1.0 - smoothstep(0.003, 0.011, abs(residual));
	float scan = 0.70 + 0.30 * sin(UV.y * 260.0);
	float grid_x = 1.0 - smoothstep(0.008, 0.035, abs(fract(UV.x * 17.0) - 0.5));
	float grid_y = 1.0 - smoothstep(0.008, 0.035, abs(fract(UV.y * 10.0) - 0.5));
	float grid = max(grid_x, grid_y);
	float vignette = 1.0 - smoothstep(0.15, 0.80, length((UV - vec2(0.44, 0.5)) * vec2(0.8, 1.0)));
	float signal = 0.025 * grid * cover + 0.040 * vignette * cover;
	vec3 ink = mix(plate.rgb, accent.rgb, signal + 0.13 * rim + 0.035 * grid * rim);
	ink += accent.rgb * (0.12 * rim * scan + 0.34 * filament);
	float alpha = max(cover * plate.a, rim * 0.30 + filament * 0.20);
	// Endpoint guards avoid a one-pixel residual at the beginning/end.
	alpha = progress <= 0.0 ? plate.a : (progress >= 1.0 ? 0.0 : alpha);
	COLOR = vec4(ink, alpha * incoming.a);
}
