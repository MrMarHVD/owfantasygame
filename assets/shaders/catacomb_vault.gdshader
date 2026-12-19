shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

#include "res://assets/shaders/catacomb_stone.gdshaderinc"
#include "res://assets/shaders/catacomb_seep.gdshaderinc"
uniform sampler2D gravel : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
instance uniform int passages = 15;
instance uniform vec4 fires = vec4(0.0);
varying vec3 point;
varying vec3 world;
varying vec3 face;

void vertex() {
	point = VERTEX;
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec3 n = normalize(FRONT_FACING ? face : -face);
	vec2 span = abs(point.xz);
	float wide = max(span.x, span.y);
	float narrow = min(span.x, span.y);
	float edge = smoothstep(4.62, 6.08, wide);
	// Darken the backs of cut graves without shading through a doorway.
	int side = span.x > span.y ? (point.x > 0.0 ? 1 : 3) : (point.z > 0.0 ? 2 : 0);
	bool closed = (passages & (1 << side)) == 0;
	float recess = closed ? smoothstep(6.02, 6.93, wide) : 0.0;
	if (!closed && wide > 6.08 && narrow < 1.75) {
		edge = smoothstep(1.05, 1.71, narrow);
	}
	vec3 tint = pow(COLOR.rgb, vec3(2.2));
	tint = mix(tint, vec3(dot(tint, vec3(0.3333))), 0.6);
	Limestone surface = limestone(world, n, tint, point.y, edge);
	float m = surface.mottling;
	// Loose soil fills deep joints and spills out from the walls.
	float dirt = 1.0 - smoothstep(-0.054, -0.003, point.y - (m - 0.5) * 0.058);
	dirt = max(dirt, edge * smoothstep(0.47, 0.73, m) * (1.0 - smoothstep(0.0, 0.15, point.y)));
	vec3 fines = texture(gravel, world.xz * 0.72).rgb;
	vec3 base = mix(surface.colour, fines * vec3(0.54, 0.49, 0.43), dirt * 0.91);
	// Paired soot plumes grow wider above the actual fire bowls.
	float d = min(distance(point.xz, fires.xy), distance(point.xz, fires.zw));
	float smoke = 1.0 - smoothstep(0.28, 1.0, d / (0.48 + 0.51 * max(0.0, point.y)) + (m - 0.5) * 0.61);
	smoke *= step(0.1, dot(fires, fires)) * smoothstep(1.05, 2.6, point.y);
	float damp = seep_margin(point, noise_field);
	ALBEDO = base * (1.0 - 0.82 * recess) * (1.0 - 0.64 * smoke) * (1.0 - 0.47 * damp);
	ROUGHNESS = mix(surface.rough, 0.25, damp);
	AO = surface.visibility * (1.0 - 0.52 * recess);
	NORMAL = normalize(mat3(VIEW_MATRIX) * surface.normal);
}
