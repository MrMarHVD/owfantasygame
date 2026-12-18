shader_type spatial;

uniform sampler2D grain : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 wood;

void vertex() {
	wood = VERTEX;
}

void fragment() {
	// Offset the growth rings so the grain cuts across the oval shaft.
	float n = texture(grain, wood.xy*vec2(3.0,0.16)).r;
	float ring = length(wood.xz + vec2(0.026,0.008)) + n*0.002;
	float latewood = texture(grain, vec2(ring*31.0,wood.y*0.28)).r;
	float pores = texture(grain, wood.zy*vec2(125.0,1.5)).r;
	ALBEDO = mix(vec3(0.102,0.031,0.009), vec3(0.36,0.143,0.036), latewood) * (0.63 + 0.74*pores);
	ROUGHNESS = 0.48 + 0.20*n;
}
