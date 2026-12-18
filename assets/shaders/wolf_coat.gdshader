shader_type spatial;
render_mode diffuse_burley, cull_disabled;

#include "res://assets/shaders/wolf_coat.gdshaderinc"

void fragment() {
	ALBEDO = pigment(UV, COLOR.rgb);
	ROUGHNESS = .78;
	SPECULAR = .22;
}
