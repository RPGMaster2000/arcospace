shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;
// QZForge Character FX v1.1.0 glint, flattened include; CC0 owner-confirmed.
uniform vec3 col_core : source_color = vec3(0.92, 0.99, 1.0);
uniform vec3 col_yellow : source_color = vec3(0.62, 0.9, 1.0);
varying float life;
void vertex() {
    life = COLOR.r;
    MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
    MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(
            vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
            vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
            vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
            vec4(0.0, 0.0, 0.0, 1.0));
}
void fragment() {
    vec2 p = UV * 2.0 - 1.0;
    float sw = pow(max(0.0, sin(clamp(life, 0.0, 1.0) * 3.14159)), 0.7);
    float m = max(abs(p.x), abs(p.y));
    float arms = exp(-abs(p.x * p.y) * 38.0) * (1.0 - smoothstep(0.15, max(0.151, 0.95 * sw + 0.001), m));
    float core = exp(-dot(p, p) * 26.0);
    float flare = exp(-abs(p.y) * 34.0) * (1.0 - smoothstep(0.1, max(0.101, 0.95 * sw + 0.001), abs(p.x))) * 0.45;
    float a = clamp(arms * 0.85 + core + flare, 0.0, 1.0);
    ALBEDO = mix(col_yellow, col_core, clamp(core * 1.5, 0.0, 1.0)) * 2.2;
    ALPHA = a * sw;
}
