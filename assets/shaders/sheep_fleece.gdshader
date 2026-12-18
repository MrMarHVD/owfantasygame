shader_type spatial;
render_mode diffuse_burley;

#include "res://assets/shaders/sheep_fleece.gdshaderinc"

void fragment() {
	vec2 p = UV + vec2(seed_offset, 0.);
	// Rounded locks are roughly 3 cm across. Warm the occluded wool
	// between locks, keeping the outside of each curl pale.
	vec4 curl = coat_clumps(p * 31., .009, VERTEX, NORMAL);
	NORMAL = curl.xyz;
	float crimp = nap_detail(p, vec2(140.));
	float depth = (curl.w + .5) * (curl.w + .5);
	vec3 wool = mix(vec3(.86, .82, .76), vec3(1.22, 1.23, 1.24), depth);
	ALBEDO = pigment(UV, COLOR.rgb) * wool * (1. + .33 * crimp);
	ROUGHNESS = .90 - .10 * curl.w;
	RIM = .38;
	RIM_TINT = .81;
	SPECULAR = .17;
}
