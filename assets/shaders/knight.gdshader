shader_type spatial;
render_mode cull_disabled;

uniform float polish : hint_range(0.0, 1.0) = 0.68;

// Material IDs match bake_knight.gd. Values are linear. Use the skinned
// piece's unchanging millimetre UVs for both textile and metal detail.
const vec3 TINT[8] = {
	vec3(0.45,0.50,0.57), vec3(0.86,0.51,0.15), vec3(0.019,0.014,0.012),
	vec3(0.018,0.079,0.235), vec3(0.145,0.156,0.18), vec3(0.123,0.043,0.017),
	vec3(0.095,0.126,0.172), vec3(0.014,0.11,0.39)
};
const float LUSTRE[8] = {0.87,0.85,0.03,0.0,0.76,0.02,0.83,0.38};
const float ROUGH[8] = {0.29,0.255,0.74,0.83,0.46,0.54,0.33,0.15};
const int LAST_FINISH = 7;

#include "res://assets/shaders/armor_finish.gdshaderinc"
