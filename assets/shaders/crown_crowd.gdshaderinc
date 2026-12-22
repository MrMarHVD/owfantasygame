// INSTANCE_CUSTOM holds linear dye colour and a pose number plus individual phase.
varying vec3 dye;
varying vec3 skin;
varying vec3 trim;

vec2 crowd_motion(vec4 attributes, float time, out vec3 cloth_color, out vec3 skin_color, out vec3 trim_color) {
	float seed = fract(attributes.w);
	cloth_color = attributes.rgb;
	skin_color = mix(vec3(0.20, 0.080, 0.038), vec3(0.79, 0.51, 0.34), seed);
	trim_color = mix(vec3(0.029, 0.018, 0.015), vec3(0.26, 0.132, 0.059), pow(fract(seed * 41.0), 3.0));
	float t = time * (1.0 + seed * 0.52) + seed * 93.0;
	return vec2(sin(t) * 0.024, sin(t * 1.7) * 0.009);
}
