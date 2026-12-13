// Adapted for ARCOspace from QZForge (CC0). See STAGE10B.md.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
// A glowing star flash for a one-particle GPUParticles3D (local_coords = false): a white-hot round body with
// `rays` spikes that shoots out fast, holds a moment and fades away.

// Number of spikes of the star.
uniform int rays : hint_range(4, 16) = 8;
// How thin the spikes are (1 = fat and jagged, 15 = needles).
uniform float sharp : hint_range(1.0, 20.0) = 6.0;
// Size of the round body as a fraction of the star.
uniform float body : hint_range(0.1, 0.6) = 0.28;
// Strength of the halo around the star (0..1).
uniform float halo : hint_range(0.0, 1.0) = 0.0;
// Turns the star as it ages.
uniform float spin : hint_range(-2.0, 2.0) = 0.0;

uniform vec3 col_core : source_color = vec3(1.0, 1.0, 0.95);
uniform vec3 col_yellow : source_color = vec3(1.0, 0.88, 0.35);
uniform vec3 col_orange : source_color = vec3(1.0, 0.5, 0.12);

// Set on every shot by the controller so the stars do not all point the same way.
uniform float shot_seed = 0.5;

uniform float age : hint_range(0.0, 1.0) = 0.0;
varying float seed;

void vertex() {
    seed = shot_seed + float(INSTANCE_ID) * 0.37;
    MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
    MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(
            vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
            vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
            vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
            vec4(0.0, 0.0, 0.0, 1.0));
}

void fragment() {
    vec2 p = UV * 2.0 - 1.0;
    float e = 1.0 - pow(1.0 - clamp(age * 5.0, 0.0, 1.0), 3.0);
    float S = mix(0.25, 1.0, e) * (1.0 - 0.5 * smoothstep(0.5, 1.0, age));
    float a = atan(p.y, p.x) + spin * age * 3.0 + seed * 6.2832;
    float ray = pow(abs(cos(float(rays) * 0.5 * a)), sharp);
    float r = length(p);
    float edge = mix(body, 1.0, ray) * S;
    float d = r / max(edge, 0.001);
    float star = 1.0 - smoothstep(0.55, 1.0, d);
    float hot = 1.0 - smoothstep(0.0, max(S * body * 1.6, 0.001), r);
    float glow = halo * 0.4 * (1.0 - smoothstep(0.1, 1.0, r)) * S;
    float ring = halo * 0.7 * (1.0 - smoothstep(0.0, 0.035, abs(r - 0.86 * mix(0.45, 1.0, e)))) * (1.0 - smoothstep(0.6, 1.0, age));

    vec3 c = mix(col_orange, col_yellow, 1.0 - smoothstep(0.3, 1.0, d));
    c = mix(c, col_core, hot);
    float fade = 1.0 - smoothstep(0.55, 1.0, age);
    ALBEDO = c;
    ALPHA = clamp(star * fade + hot * fade + glow * fade + ring, 0.0, 1.0);
}
