shader_type spatial;
render_mode cull_disabled;

uniform float polish : hint_range(0.0, 1.0) = 0.68;

// Linear reflectance of silvered plate, aged brass, lining, crimson wool,
// mail, dark hide, blued steel and the engraved borders, in bake_knight order.
const vec3 TINT[8] = {
	vec3(0.525,0.515,0.493), vec3(0.734,0.494,0.247), vec3(0.014,0.011,0.01),
	vec3(0.17,0.016,0.013), vec3(0.144,0.138,0.124), vec3(0.086,0.042,0.021),
	vec3(0.111,0.100,0.088), vec3(0.405,0.338,0.244)
};
const float LUSTRE[8] = {0.84,0.84,0.03,0.0,0.79,0.02,0.8,0.83};
const float ROUGH[8] = {0.305,0.29,0.77,0.86,0.46,0.54,0.38,0.34};
const int LAST_FINISH = 7;

// Each chased strip carries its own cross-section in COLOR.b, even on the
// pointed knees and curving gorget. Gilt wire borders a chain of cut leaves.
void chasing(vec2 uv, float across, float detail, inout vec3 pigment,
		inout float roughness, inout float height_mm) {
	float edge = abs(across - 0.5) * 2.0;
	float wire = smoothstep(0.67, 0.88, edge);
	float t = uv.x * (TAU / 16.0);
	float leaf = abs(edge - abs(sin(t)) * 0.54);
	float line = 1.0 - smoothstep(0.055, 0.16, leaf);
	float bead = 1.0 - smoothstep(0.12, 0.235, length(vec2(cos(t), edge)));
	float cut = line * detail;
	pigment = mix(pigment, TINT[1], 0.72 * wire + bead * detail);
	pigment *= 1.0 - 0.61 * cut;
	roughness += 0.19 * cut - 0.06 * wire;
	height_mm += 0.24 * wire + 0.18 * (bead * detail - cut);
}

#define KNIGHT_PLATE
#include "res://assets/shaders/armor_finish.gdshaderinc"
