#include "res://assets/shaders/coat_surface.gdshaderinc"

uniform vec3 tint = vec3(1.0);
uniform float marking = 0.0;
uniform float seed_offset = 0.0;

vec3 pigment(vec2 coords, vec3 color) {
	// The ewe's dark face and legs retain their pigment across fleece variants.
	if (color.r < .08) { return color; }
	if (marking <= 0.) { return color * tint; }
	vec2 p = coords + vec2(seed_offset, 0.);
	float patch = smoothstep(.44, .62, spots(p * 4.) + .18 * (spots(p * 26.) - .5));
	return color * mix(tint, vec3(.092, .077, .064), patch * marking);
}
