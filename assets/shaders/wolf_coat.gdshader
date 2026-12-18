shader_type spatial;
render_mode diffuse_burley, cull_disabled;

uniform vec3 tint = vec3(1.);
uniform float lightness = 0.;
uniform float seed_offset = 0.;

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(.1031,.1030,.0973));
	q += dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}

float variation(vec2 uv) {
	vec2 cell = floor(uv);
	vec2 f = smoothstep(vec2(0.),vec2(1.),fract(uv));
	return mix(mix(hash(cell),hash(cell+vec2(1,0)),f.x),
		mix(hash(cell+vec2(0,1)),hash(cell+vec2(1,1)),f.x),f.y);
}

void fragment() {
	vec2 p = UV + seed_offset;
	float fleck = variation(vec2(p.x*270., (p.y-.61*p.x)*680.));
	float mask = variation(p*vec2(11.,8.));
	vec3 base = COLOR.rgb * tint * (.7+.6*mask);
	base = mix(base,vec3(.76,.733,.69),lightness*(.7+.3*mask));
	ALBEDO = base*(.74+.52*fleck);
	ROUGHNESS = .78;
	SPECULAR = .22;
}
