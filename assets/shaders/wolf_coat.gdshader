shader_type spatial;
render_mode diffuse_burley, cull_disabled;

#include "res://assets/shaders/wolf_coat.gdshaderinc"

void fragment() {
	vec2 p = UV + seed_offset;
	vec2 swept = vec2(p.x, p.y - .61 * p.x);
	vec4 tuft = coat_clumps(swept * vec2(34., 106.), .003, VERTEX, NORMAL);
	NORMAL = tuft.xyz;
	float fleck = nap_detail(swept, vec2(270., 680.));
	ALBEDO = pigment(UV, COLOR.rgb) * (1. + .32 * tuft.w + .42 * fleck);
	ROUGHNESS = .77 - .12 * tuft.w;
	SPECULAR = .22;
	RIM = .18;
	RIM_TINT = .88;
}
