shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;

uniform sampler2D drift : repeat_enable, filter_linear_mipmap;
varying float age;
varying flat float seed;

void vertex() {
	seed = COLOR.r;
	age = fract(seed + TIME * (0.295 + seed * 0.15));
	float angle = seed * 38.0 + age * 2.5;
	vec3 p = vec3(0.12 * cos(angle), 1.73 * age, 0.12 * sin(angle));
	p.x += 0.30 * age * sin(age * 5.0 + TIME * 0.51);
	p.z += 0.14 * age * cos(age * 7.0 + TIME * 0.62);
	vec4 point = MODELVIEW_MATRIX * vec4(VERTEX + p, 1.0);
	point.xy += (UV - 0.5) * (0.38 + age * 0.82);
	POSITION = PROJECTION_MATRIX * point;
}

void fragment() {
	vec2 uv = UV - 0.5;
	float falloff = max(0.0, 1.0 - 4.0 * dot(uv, uv));
	float ash = texture(drift, uv * 0.94 + vec2(seed, age * 0.38)).r;
	ALBEDO = mix(vec3(0.21,0.105,0.045), vec3(0.049,0.063,0.072), smoothstep(0.0,0.41,age));
	ALPHA = smoothstep(0.19,0.7,ash) * falloff * falloff * sin(PI * age) * 0.14;
}
