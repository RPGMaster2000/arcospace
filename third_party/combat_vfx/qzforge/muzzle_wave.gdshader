// Adapted for ARCOspace from QZForge (CC0). See STAGE10B.md.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;

uniform vec3 col_core : source_color = vec3(1.0, 0.96, 0.72);
uniform vec3 col_edge : source_color = vec3(1.0, 0.54, 0.12);
uniform float shot_seed = 0.5;

uniform float age : hint_range(0.0, 1.0) = 0.0;

void vertex() {
}

void fragment() {
    vec2 p = UV * 2.0 - 1.0;
    float angle = atan(p.y, p.x + 0.00001) + shot_seed * TAU;
    float r = length(p);
    float travel = 1.0 - pow(1.0 - age, 2.35);
    float front = mix(0.11, 0.93, travel);
    float ripple = (sin(angle * 7.0 + age * 4.0) + sin(angle * 11.0 - age * 2.3)) * age * 0.012;
    float d = abs(r - front + ripple);
    float width = max(fwidth(r) * 0.55, mix(0.052, 0.013, age));
    float crest = 1.0 - smoothstep(width * 0.34, width * 1.7, d);
    float wake = exp(-abs(r - front * 0.81) * 36.0) * 0.20;
    float breaks = mix(0.30, 1.0, smoothstep(-0.70, 0.40, sin(angle * 3.0) + sin(angle * 8.0) * 0.5));
    float fade = (1.0 - age) * (1.0 - smoothstep(0.26, 1.0, age));
    ALBEDO = mix(col_edge, col_core, crest * (1.0 - age)) * 1.65;
    ALPHA = (crest * 0.72 + wake) * breaks * fade * (1.0 - smoothstep(0.84, 1.0, r));
}
