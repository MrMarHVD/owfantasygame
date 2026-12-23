#include "res://assets/shaders/coat_surface.gdshaderinc"

uniform vec3 tint = vec3(1.);
uniform float lightness = 0.;
uniform float seed_offset = 0.;

vec3 pigment(vec2 coords, vec3 color) {
	float mask = spots((coords + seed_offset) * vec2(11., 8.));
	vec3 base = color * tint * (.7 + .6 * mask);
	return mix(base, vec3(.76, .733, .69), lightness * (.7 + .3 * mask));
}
