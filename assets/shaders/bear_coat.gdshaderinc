#include "res://assets/shaders/coat_surface.gdshaderinc"

uniform vec3 tint = vec3(1.);
uniform float weathering = .25;
uniform float seed_offset = 0.;

// The skin and the roots of the groom carry the same rest coordinates.
// Warmer sun-bleached guard hairs on the ridge, cool damp fur at the ankles.
vec3 pigment(vec2 coords, vec3 color) {
	vec2 p = coords + seed_offset;
	float patch = spots(p * vec2(7., 5.));
	float bleach = weathering * smoothstep(.32, .94, patch) * smoothstep(.40, .82, coords.y);
	float mud = 1. - smoothstep(.02, .32, coords.y + .15 * (patch - .5));
	return color * tint * vec3(1.09, 1.17, 1.19) * mix(.85, 1.22, patch) * (1. + vec3(.72, .88, 1.) * bleach)
			* mix(vec3(1.), vec3(.61, .67, .74), mud);
}
