shader_type spatial;
render_mode diffuse_burley, cull_disabled;
#include "res://assets/shaders/bear_coat.gdshaderinc"

void fragment() {
	// Locks sweep back from the ruff and hang more vertically on the legs.
	vec2 p = UV + seed_offset;
	float wave = spots(p * vec2(24., 11.)) - .5;
	vec2 nap = vec2(p.x + .39 * min(1. - UV.y, .58) + .027 * wave, p.y);
	vec4 clump = coat_clumps(nap * vec2(72., 18.), .005, VERTEX, NORMAL);
	float shaft = nap_detail(nap, vec2(415., 85.));
	NORMAL = clump.xyz;
	ALBEDO = pigment(UV, COLOR.rgb) * (1. + .44 * clump.w + .46 * shaft);
	ROUGHNESS = .81 - .16 * clump.w - .18 * smoothstep(.72, 1., 1. - UV.y);
	SPECULAR = .23;
	RIM = .2;
	RIM_TINT = .9;
}
