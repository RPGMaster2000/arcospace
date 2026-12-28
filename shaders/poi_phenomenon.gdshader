shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, blend_mix;

uniform sampler2D cloud_texture : source_color, filter_linear_mipmap;
uniform sampler2D noise_texture : filter_linear, repeat_enable;
uniform int variant = 0;
uniform float detail = 0.0;
uniform float seed_offset = 0.0;
uniform float phase = 0.0;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(
		vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
		vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
		vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
		vec4(0.0, 0.0, 0.0, 1.0));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	if (variant == 0) {
		// Detailed source artwork supplies dust texture; a shaped luminance
		// edge prevents the imported image from becoming a visible rectangle.
		float n = texture(noise_texture,p*0.60+seed_offset+vec2(phase*0.018,0.0)).r;
		vec2 q = vec2(p.x*0.91,p.y*1.23+0.18*sin(p.x*3.2+seed_offset));
		float edge = 1.0-smoothstep(0.48,1.02,length(q)+(n-0.5)*0.25);
		vec2 uv = clamp(UV+vec2(0.06*sin(p.y*4.0+seed_offset), 0.025*sin(phase*0.10+p.x)),vec2(0.001),vec2(0.999));
		vec3 tex = texture(cloud_texture,uv).rgb;
		float glow = max(tex.r,max(tex.g,tex.b));
		// Normalize the authored cloud highlights across sRGB and linear
		// renderers. The source includes a large amount of dark space.
		float signal = OUTPUT_IS_SRGB ? glow : pow(max(glow,0.0),0.45);
		float density = (0.12 + smoothstep(0.06,0.54,signal)*0.88) * edge;
		float ripple = smoothstep(0.42,0.76,n)*edge;
		vec3 violet = vec3(0.40,0.16,0.78);
		vec3 radiation = vec3(1.0,0.52,0.12);
		ALBEDO = mix(violet,radiation,smoothstep(0.36,0.85,signal+n*0.22))* (0.40+0.95*signal+0.27*ripple);
		ALPHA = clamp(density*mix(0.86,1.14,detail)+ripple*0.12,0.0,0.96);
	} else {
		// The dark throat and multiple sheared annuli distinguish a wormhole
		// from a ripped anomaly. One billboard and two noise reads.
		vec2 q = vec2(p.x,p.y*(variant==1 ? 1.12 : 1.01));
		float r = length(q);
		float angle = atan(q.y,q.x+0.00001);
		float spiral = angle/6.2831853 + r*0.70;
		float n = texture(noise_texture,vec2(spiral*3.0-phase*0.025,r*1.9+seed_offset)).r;
		float flow = texture(noise_texture,vec2(spiral*5.0+phase*0.032,r*3.0)).r;
		float rim_r = variant==1 ? 0.56 : 0.67+sin(angle*3.0)*0.065;
		float offset = r-rim_r+(n-0.5)*0.12;
		float rim = exp(-offset*offset/0.0040);
		float outer = exp(-abs(offset)/0.11)*0.50;
		float inner = exp(-abs(offset+0.15)/0.045) * flow * 0.63;
		float cut = 1.0-smoothstep(0.88,1.0,r);
		float throat = (1.0-smoothstep(rim_r-0.12,rim_r,r))*0.85;
		vec3 cold = vec3(0.14,0.72,1.0);
		vec3 hot = variant==1 ? vec3(0.77,0.46,1.0) : vec3(0.99,0.29,0.70);
		vec3 color = mix(cold,hot,smoothstep(0.28,0.78,n));
		ALBEDO = vec3(0.012,0.009,0.024)+color*(rim*1.05+outer*0.58+inner);
		ALPHA = clamp(throat+rim+outer+inner*0.6,0.0,1.0)*cut;
	}
}
