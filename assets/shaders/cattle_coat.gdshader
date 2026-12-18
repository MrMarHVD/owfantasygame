shader_type spatial;
render_mode diffuse_burley;
#include "res://assets/shaders/cattle_coat.gdshaderinc"
#include "res://assets/shaders/short_hair.gdshaderinc"

void fragment() {
	vec4 nap = short_hair(UV * vec2(4., 2.5), VERTEX, NORMAL);
	NORMAL = nap.xyz;
	ALBEDO = pigment(UV, COLOR.rgb) * (1. + nap.w * .38);
	ROUGHNESS = .63 - nap.w * .14;
	SPECULAR = .31;
	RIM = .15;
	RIM_TINT = .81;
}
