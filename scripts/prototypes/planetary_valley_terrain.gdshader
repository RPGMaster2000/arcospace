shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

#include "res://scripts/prototypes/planetary_cutaway.gdshaderinc"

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
uniform float rock_original_color=1.0;
uniform float rock_roughness : hint_range(0.0,1.0)=0.83;
uniform float trail_roughness : hint_range(0.0,1.0)=0.94;
uniform float surface_scale=1.0;
uniform float frost_specular=0.0;
uniform bool efficient_sampling=false;
// Mobile engagement presentation only. Reuse the already available camera
// targets; no additional screen pass, texture reads or light sources.
uniform bool engagement_readability=false;
// R8 visibility mask created once from the seeded terrain and static casters.
uniform bool baked_shadow_enabled=false;
uniform sampler2D baked_shadow_mask : hint_default_black, filter_linear, repeat_disable;
uniform vec2 baked_shadow_origin=vec2(0.0);
uniform float baked_shadow_darkness=0.52;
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
vec3 rock_color(vec3 c) {
	return mix(vec3(dot(c,vec3(0.2126,0.7152,0.0722))),c,rock_original_color);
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
	// Broken pockets of exposed stone, rather than a uniform slope wash.
	float breakup=(detail-0.5)*0.13;
	float exposed=1.0-n.y+(land_mask.g-0.45)*0.20+(broad-0.5)*0.22+breakup*1.4;
	float stony=smoothstep(0.075,0.31,exposed);
	float worn=smoothstep(0.04,0.92,clamp(land_mask.b+breakup*land_mask.b,0.0,1.0));
	vec2 g_uv=land_pos.xz*(0.21*surface_scale);
	vec2 t_uv=land_pos.xz*(0.28*surface_scale);
	float rs=0.26*surface_scale;
	// Use explicit gradients calculated outside the conditional samples. Low
	// weight layers can then be omitted without incorrect mip selection at
	// the transition. Full quality retains all five color/normal pairs.
	vec3 dx=dFdx(land_pos);
	vec3 dy=dFdy(land_pos);
	if (planetary_terrain_cutaway_discard(land_pos, FRAGCOORD.xy)) { discard; }
	float cutoff=efficient_sampling ? 0.008 : -1.0;
	float gw=(1.0-worn)*(1.0-stony);
	float tw=worn;
	vec3 rw=w*(1.0-worn)*stony;
	vec3 ground_tint=mix(ground_low,ground_high,variation);
	vec3 rock_tint=mix(rock_low,rock_high,variation);
	vec3 color=vec3(0.0);
	vec3 bump=vec3(0.0);
	float weight=0.0;
	if (gw>cutoff) {
		float gs=0.21*surface_scale;
		color+=textureGrad(grass_texture,g_uv,dx.xz*gs,dy.xz*gs).rgb*ground_tint*gw;
		vec2 gn=textureGrad(grass_normal,g_uv,dx.xz*gs,dy.xz*gs).rg*2.0-1.0;
		bump+=vec3(gn.x,0.0,gn.y)*gw;
		weight+=gw;
	}
	if (tw>cutoff) {
		float ts=0.28*surface_scale;
		color+=textureGrad(trail_texture,t_uv,dx.xz*ts,dy.xz*ts).rgb*trail_tint*tw;
		vec2 tn=textureGrad(trail_normal,t_uv,dx.xz*ts,dy.xz*ts).rg*2.0-1.0;
		bump+=vec3(tn.x,0.0,tn.y)*tw;
		weight+=tw;
	}
	// Retain triplanar color and normal mapping on all substantial cliff
	// projections, while planar surfaces ordinarily need only one projection.
	if (rw.x>cutoff) {
		color+=rock_color(textureGrad(rock_texture,land_pos.zy*rs,dx.zy*rs,dy.zy*rs).rgb)*rock_tint*rw.x;
		vec2 rx=textureGrad(rock_normal,land_pos.zy*rs,dx.zy*rs,dy.zy*rs).rg*2.0-1.0;
		bump+=vec3(0.0,rx.y,rx.x)*rw.x;
		weight+=rw.x;
	}
	if (rw.y>cutoff) {
		color+=rock_color(textureGrad(rock_texture,land_pos.xz*rs,dx.xz*rs,dy.xz*rs).rgb)*rock_tint*rw.y;
		vec2 ry=textureGrad(rock_normal,land_pos.xz*rs,dx.xz*rs,dy.xz*rs).rg*2.0-1.0;
		bump+=vec3(ry.x,0.0,ry.y)*rw.y;
		weight+=rw.y;
	}
	if (rw.z>cutoff) {
		color+=rock_color(textureGrad(rock_texture,land_pos.xy*rs,dx.xy*rs,dy.xy*rs).rgb)*rock_tint*rw.z;
		vec2 rz=textureGrad(rock_normal,land_pos.xy*rs,dx.xy*rs,dy.xy*rs).rg*2.0-1.0;
		bump+=vec3(rz.x,rz.y,0.0)*rw.z;
		weight+=rw.z;
	}
	// Normalize after discarding tiny contributions to keep color calibration.
	float shoulder=4.0*worn*(1.0-worn);
	ALBEDO=color/max(weight,0.0001)*(0.94+0.12*broad)*(1.0-0.09*shoulder);
	float focus_relief=0.0;
	if (engagement_readability && planetary_cutaway_eye.w>0.001) {
		float ally_distance=length(land_pos.xz-planetary_cutaway_ally.xz);
		float enemy_distance=length(land_pos.xz-planetary_cutaway_enemy.xz);
		float ally_weight=planetary_cutaway_ally.w>0.0 ? 1.0-smoothstep(3.0,12.0,ally_distance) : 0.0;
		float enemy_weight=planetary_cutaway_enemy.w>0.0 ? 1.0-smoothstep(3.0,12.0,enemy_distance) : 0.0;
		focus_relief=max(ally_weight,enemy_weight)*planetary_cutaway_eye.w;
		// De-emphasize fine texture contrast, not the environment's exposure.
		float luma=dot(ALBEDO,vec3(0.2126,0.7152,0.0722));
		ALBEDO=mix(ALBEDO,vec3(luma),0.18*focus_relief);
		// Grounded muted faction pool on the immediate terrain beneath the
		// formation. Roads and props retain their own materials.
		float ally_halo=(1.0-smoothstep(1.0,4.0,ally_distance))*ally_weight;
		float enemy_halo=(1.0-smoothstep(1.0,4.0,enemy_distance))*enemy_weight;
		ALBEDO=mix(ALBEDO,ALBEDO*vec3(0.72,1.12,1.17),ally_halo*0.34*planetary_cutaway_eye.w);
		ALBEDO=mix(ALBEDO,ALBEDO*vec3(1.30,0.72,0.69),enemy_halo*0.34*planetary_cutaway_eye.w);
	}
	if (baked_shadow_enabled) {
		vec2 uv=clamp((land_pos.xz-baked_shadow_origin)/168.0+vec2(0.5),vec2(0.0),vec2(1.0));
		float shade=texture(baked_shadow_mask,uv).r;
		ALBEDO*=mix(vec3(1.0),vec3(0.94,1.0,1.09)*(1.0-baked_shadow_darkness),shade);
	}
	bump/=max(weight,0.0001);
	bump-=n*dot(n,bump);
	vec3 perturbed=normalize(n+bump*normal_strength*(1.0-0.33*focus_relief));
	NORMAL=normalize((VIEW_MATRIX*vec4(perturbed,0.0)).xyz);
	ROUGHNESS=clamp(mix(mix(ground_roughness,rock_roughness,stony),trail_roughness,worn)
		+(detail-0.5)*0.10,0.47,1.0);
	SPECULAR=0.23+frost_specular*(1.0-stony)*(1.0-worn);
	// Baked vertex concavity uses existing color channel and no extra fetch.
	ALBEDO*=mix(0.82,1.0,land_mask.a);
	AO=clamp(land_mask.a*(1.0-0.10*stony*detail),0.56,1.0);
	AO_LIGHT_AFFECT=0.22;
}
