shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, shadows_disabled;
// Adapted from QZForge Weather v1.1.0 weather_flake: owner-confirmed CC0.
// Standalone variant without shelter, depth sampling or vendor quality globals.
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float softness = 0.55;
uniform float opacity = 0.9;
uniform float glow = 0.25;
uniform float sway = 0.15;
uniform float ragged = 0.25;
uniform vec3 col_core : source_color = vec3(1.0);
uniform vec3 col_yellow : source_color = vec3(0.88, 0.92, 0.98);
varying float life;
varying float seed;
varying float near_fade;
void vertex() {
    life = COLOR.r;
    seed = fract(sin(float(INSTANCE_ID) * 12.9898) * 43758.5453);
    float size = length(MODEL_MATRIX[0].xyz);
    vec3 center = MODEL_MATRIX[3].xyz;
    center.x += sin(TIME * 1.7 + seed * TAU) * sway;
    center.z += cos(TIME * 1.3 + seed * TAU) * sway;
    near_fade = smoothstep(0.5, 3.0, length(CAMERA_POSITION_WORLD - center));
    MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], vec4(center, 1.0));
    VERTEX *= size;
}
void fragment() {
    vec2 p = UV * 2.0 - 1.0;
    float n = texture(noise_tex, UV * 0.35 + seed * vec2(1.0, 7.3)).g;
    float r = length(p) * (1.0 + (n - 0.5) * ragged);
    float a = 1.0 - smoothstep(mix(0.85, 0.0, softness), 1.0, r);
    vec3 c = mix(col_core, col_yellow, smoothstep(-0.4, 0.8, p.y + (n - 0.5)));
    ALBEDO = c;
    EMISSION = c * glow;
    ALPHA = a * opacity * near_fade * smoothstep(0.0, 0.1, life) * (1.0 - smoothstep(0.85, 1.0, life));
}
