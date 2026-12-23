shader_type spatial;
#include "res://assets/shaders/coat_surface.gdshaderinc"

void fragment() {
	// Broad wet highlights break into small patches across the nasal leather.
	vec4 grain = coat_clumps(UV * 385., .00085, VERTEX, NORMAL);
	float mottling = spots(UV * 64.) - .5;
	NORMAL = grain.xyz;
	ALBEDO = vec3(.014, .010, .008) * (1. + .47 * mottling + .38 * grain.w);
	ROUGHNESS = .44 + .16 * mottling - .22 * grain.w;
	SPECULAR = .37;
}
