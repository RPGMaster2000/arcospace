// Scene-scoped by the tactical camera. No alpha blending or extra viewport.
// All other scenes and unfocused views leave the strength at zero.
global uniform vec4 planetary_cutaway_eye;
global uniform vec4 planetary_cutaway_ally;
global uniform vec4 planetary_cutaway_enemy;
global uniform vec2 planetary_cutaway_land;

float planetary_cutaway_ray(vec3 point, vec4 target) {
	if (target.w <= 0.0) { return 0.0; }
	vec3 path = target.xyz - planetary_cutaway_eye.xyz;
	float length_to_target = max(length(path), 0.001);
	vec3 axis = path / length_to_target;
	vec3 relative = point - planetary_cutaway_eye.xyz;
	float depth = dot(relative, axis);
	// Leave the troops' own road and anything beyond them intact.
	if (depth <= 0.02 || depth >= length_to_target - 0.65) { return 0.0; }
	float radius = target.w * clamp(depth / length_to_target, 0.12, 1.0);
	float gap = length(relative - axis * depth);
	float boundary = 1.0 - smoothstep(radius * 0.57, radius, gap);
	return boundary * smoothstep(0.65, 1.2, length_to_target - depth);
}

// Interleaved gradient noise is stable across frames and disperses
// the feather pixels without a coarse repeating checker pattern.
float planetary_cutaway_threshold(vec2 pixel) {
	return fract(52.9829189 * fract(dot(floor(pixel), vec2(0.06711056, 0.00583715))));
}

bool planetary_cutaway_discard(vec3 point, vec2 pixel) {
	if (planetary_cutaway_eye.w <= 0.001) { return false; }
	float cut = max(planetary_cutaway_ray(point, planetary_cutaway_ally),
		planetary_cutaway_ray(point, planetary_cutaway_enemy)) * planetary_cutaway_eye.w;
	// Stable screen-door feathering at the edge, a clear opening in the center.
	// Keep opaque depth writing; never sort an entire transparent mountainside.
	float threshold = planetary_cutaway_threshold(pixel);
	return cut > threshold;
}

// Ground is special: never punch holes through an already clear road.
// Enable a terrain ray only if the CPU heightfield check found an actual
// obstruction, and only cut material above that formation's floor.
bool planetary_terrain_cutaway_discard(vec3 point, vec2 pixel) {
	if (planetary_cutaway_eye.w <= 0.001 || max(planetary_cutaway_land.x, planetary_cutaway_land.y) <= 0.001) { return false; }
	float a = point.y >= planetary_cutaway_ally.y + 0.03 ?
		planetary_cutaway_ray(point, planetary_cutaway_ally) * planetary_cutaway_land.x : 0.0;
	float b = point.y >= planetary_cutaway_enemy.y + 0.03 ?
		planetary_cutaway_ray(point, planetary_cutaway_enemy) * planetary_cutaway_land.y : 0.0;
	float threshold = planetary_cutaway_threshold(pixel);
	return max(a, b) * planetary_cutaway_eye.w > threshold;
}
