#include "res://assets/shaders/coat_surface.gdshaderinc"

uniform vec3 coat_tint = vec3(1.);
uniform float patch_seed = 0.;
uniform float paint_amount = 0.;

vec3 pigment(vec2 coords, vec3 color) {
	float markings = smoothstep(.34, .48, color.g);
	vec3 base = color * mix(coat_tint, vec3(1.), markings);
	if (paint_amount <= 0.) { return base; }
	vec2 patch = coords * vec2(4., 2.5) * 2.8 + patch_seed;
	float pattern = spots(patch) + .20 * (spots(patch * 4.) - .5);
	float white = smoothstep(.61, .68, pattern) * paint_amount;
	return mix(base, vec3(.69, .64, .56), white);
}
