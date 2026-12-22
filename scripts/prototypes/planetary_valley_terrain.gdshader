shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// All surface colour and detail come from the licensed terrain maps; the
// procedural layer only determines how they mix. No parallax or displacement.
uniform sampler2D grass_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D trail_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D trail_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec3 ground_low=vec3(0.40,0.63,0.25);
uniform vec3 ground_high=vec3(0.69,0.88,0.46);
uniform vec3 rock_low=vec3(0.64,0.72,0.69);
uniform vec3 rock_high=vec3(0.91,0.94,0.85);
uniform vec3 trail_tint=vec3(0.64,0.61,0.52);
uniform float normal_strength : hint_range(0.0,1.0)=0.37;
uniform float ground_roughness : hint_range(0.0,1.0)=0.92;
uniform float rock_roughness : hint_range(0.0,1.0)=0.83;
uniform float trail_roughness : hint_range(0.0,1.0)=0.94;
uniform float surface_scale=1.0;
uniform float frost_specular=0.0;
varying vec3 land_pos;
varying vec3 land_normal;
varying vec4 land_mask;

float hash2(vec2 p) {
	return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);
}
float noise2(vec2 p) {
	vec2 cell=floor(p);
	vec2 f=fract(p);
	f=f*f*(3.0-2.0*f);
	return mix(mix(hash2(cell),hash2(cell+vec2(1.0,0.0)),f.x),
		mix(hash2(cell+vec2(0.0,1.0)),hash2(cell+vec2(1.0,1.0)),f.x),f.y);
}
void vertex() {
	land_pos = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	land_normal = normalize(MODEL_NORMAL_MATRIX*NORMAL);
	land_mask = COLOR;
}
void fragment() {
	vec3 n=normalize(land_normal);
	vec3 w=pow(abs(n),vec3(4.0));
	w/=max(w.x+w.y+w.z,0.0001);
	float broad=noise2(land_pos.xz*0.095);
	float detail=noise2(land_pos.xz*0.64);
	float variation=clamp(land_mask.r*0.65+broad*0.35,0.0,1.0);
	float breakup=(detail-0.5)*0.13;
	float stony=smoothstep(0.085,0.42,1.0-n.y+(land_mask.g-0.45)*0.24+breakup);
	float worn=smoothstep(0.04,0.92,clamp(land_mask.b+breakup*land_mask.b,0.0,1.0));
	vec2 g_uv=land_pos.xz*(0.21*surface_scale);
	vec2 t_uv=land_pos.xz*(0.28*surface_scale);
	float rs=0.16*surface_scale;
	// Triplanar rock avoids texture stretching on steep cuts and cliff faces.
	vec3 rock=texture(rock_texture,land_pos.zy*rs).rgb*w.x
		+texture(rock_texture,land_pos.xz*rs).rgb*w.y
		+texture(rock_texture,land_pos.xy*rs).rgb*w.z;
	vec3 grass=texture(grass_texture,g_uv).rgb;
	vec3 trail=texture(trail_texture,t_uv).rgb;
	grass*=mix(ground_low,ground_high,variation);
	rock*=mix(rock_low,rock_high,variation);
	vec3 terrain=mix(grass,rock,stony);
	// A soft shoulder of exposed soil breaks up the hard, painted path edge.
	float shoulder=4.0*worn*(1.0-worn);
	ALBEDO=mix(terrain,trail*trail_tint,worn)*(0.94+0.12*broad)*(1.0-0.09*shoulder);
	// Reconstruct one world-space perturbation from the matching GL normal maps.
	// Using tangential offsets rather than independent normal blending keeps the
	// same ground silhouette and avoids faceted edges between material regions.
	vec2 gn=texture(grass_normal,g_uv).rg*2.0-1.0;
	vec2 tn=texture(trail_normal,t_uv).rg*2.0-1.0;
	vec2 rx=texture(rock_normal,land_pos.zy*rs).rg*2.0-1.0;
	vec2 ry=texture(rock_normal,land_pos.xz*rs).rg*2.0-1.0;
	vec2 rz=texture(rock_normal,land_pos.xy*rs).rg*2.0-1.0;
	vec3 bump=mix(vec3(gn.x,0.0,gn.y),
		vec3(0.0,rx.y,rx.x)*w.x+vec3(ry.x,0.0,ry.y)*w.y+vec3(rz.x,rz.y,0.0)*w.z,stony);
	bump=mix(bump,vec3(tn.x,0.0,tn.y),worn);
	bump-=n*dot(n,bump);
	vec3 perturbed=normalize(n+bump*normal_strength);
	NORMAL=normalize((VIEW_MATRIX*vec4(perturbed,0.0)).xyz);
	ROUGHNESS=clamp(mix(mix(ground_roughness,rock_roughness,stony),trail_roughness,worn)
		+(detail-0.5)*0.10,0.47,1.0);
	SPECULAR=0.23+frost_specular*(1.0-stony)*(1.0-worn);
	AO=clamp(land_mask.a*(1.0-0.10*stony*detail),0.65,1.0);
	AO_LIGHT_AFFECT=0.12;
}
