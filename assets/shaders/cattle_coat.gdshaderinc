#include "res://assets/shaders/coat_surface.gdshaderinc"

uniform vec3 hide_tint = vec3(1.);
uniform float pattern_seed;
uniform float patch_threshold;

vec3 pigment(vec2 coords, vec3 color) {
	float pale = smoothstep(.10, .24, color.g);
	vec3 dye = color * mix(hide_tint, vec3(1.), pale);
	// Unspotted coats use 1.4, above the maximum three-octave field.
	if (patch_threshold >= 1.2) { return dye; }
	vec2 p = coords * vec2(4., 2.5) * 2.4 + pattern_seed;
	float edge = spots(p) + .27 * (spots(p * 4.) - .5) + .12 * (spots(p * 10.) - .5);
	float white = smoothstep(patch_threshold, patch_threshold + .045, edge);
	return mix(dye, vec3(.69, .64, .56), white);
}
