shader_type spatial;
render_mode diffuse_burley;

#include "res://assets/shaders/sheep_fleece.gdshaderinc"

void fragment() {
	ALBEDO = pigment(UV, COLOR.rgb);
	ROUGHNESS = .91;
	RIM = .38;
	RIM_TINT = .81;
	SPECULAR = .17;
}
