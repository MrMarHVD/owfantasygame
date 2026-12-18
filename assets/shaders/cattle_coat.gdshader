shader_type spatial;
render_mode diffuse_burley;
uniform vec3 hide_tint = vec3(1.);
uniform float pattern_seed;
uniform float patch_threshold;

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031,0.1030,0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y)*q.z);
}

float spots(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(vec2(0.), vec2(1.), fract(p));
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),
		mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x), f.y);
}

void fragment() {
	vec2 hide = UV * vec2(4.,2.5);
	float pale = smoothstep(.10,.24,COLOR.g);
	vec3 pigment = COLOR.rgb * mix(hide_tint, vec3(1.), pale);
	vec2 p = hide * 2.4 + pattern_seed;
	float hair = spots(hide * vec2(134.,248.));
	float edge = spots(p) + .27*(spots(p*4.)-.5) + .12*(spots(p*10.)-.5);
	float white = smoothstep(patch_threshold,patch_threshold+.045,edge);
	ALBEDO = mix(pigment,vec3(.69,.64,.56),white)*(.92+.16*hair);
	ROUGHNESS = .62+.12*hair;
	SPECULAR = .29;
}
