shader_type spatial;
render_mode cull_disabled;

uniform float polish : hint_range(0.0, 1.0) = 0.68;

// Finishes follow tools/clothing/soldier/forge.gd. UVs are rest millimetres.
const vec3 TINT[11] = {
	vec3(0.57,0.51,0.46), vec3(0.78,0.43,0.148), vec3(0.035,0.014,0.007),
	vec3(0.076,0.105,0.14), vec3(0.196,0.152,0.112), vec3(0.105,0.047,0.022),
	vec3(0.125,0.097,0.074), vec3(0.82,0.449,0.142), vec3(0.13,0.060,0.029),
	vec3(0.051,0.037,0.033), vec3(0.139,0.062,0.027)
};
const float LUSTRE[11] = {0.82,0.78,0.02,0.53,0.72,0.03,0.78,0.29,0.0,0.0,0.0};
const float ROUGH[11] = {0.33,0.28,0.73,0.43,0.46,0.54,0.36,0.44,0.78,0.9,0.76};
const int LAST_FINISH = 10;

#define SOLDIER_CLOTH
#include "res://assets/shaders/armor_finish.gdshaderinc"
