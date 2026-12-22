shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled;

// A bounded, low-alpha sheet rather than a volumetric raymarch. The existing
// QZForge noise asset supplies irregular edges and moving internal detail.
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec4 mist_color : source_color=vec4(0.66,0.77,0.85,1.0);
uniform vec4 sun_color : source_color=vec4(1.0,0.80,0.60,1.0);
uniform vec2 wind=vec2(0.013,0.005);
uniform vec2 light_direction=vec2(0.7,0.2);
uniform float phase_offset=0.0;
uniform float density : hint_range(0.0,0.6)=0.18;
uniform float motion=1.0;
varying float distance_fade;

void vertex() {
	vec3 position_world=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	distance_fade=smoothstep(5.0,18.0,length(CAMERA_POSITION_WORLD-position_world));
}
void fragment() {
	vec2 p=UV*2.0-1.0;
	vec2 flow=wind*TIME*motion+vec2(phase_offset,phase_offset*0.37);
	float n=texture(noise_tex,UV*vec2(1.7,0.8)+flow).r;
	float n2=texture(noise_tex,UV*vec2(2.4,1.9)-flow*0.57+0.43).g;
	float body=1.0-smoothstep(0.45,1.0,length(p)+0.20*(n-0.5));
	float whorl=smoothstep(0.15,0.80,0.7*n+0.3*n2);
	float lit=0.5+0.5*dot(p,normalize(light_direction+vec2(0.001)));
	ALBEDO=mix(mist_color.rgb,sun_color.rgb,clamp(lit*0.26+whorl*0.1,0.0,0.34));
	ALPHA=body*whorl*density*distance_fade;
}
