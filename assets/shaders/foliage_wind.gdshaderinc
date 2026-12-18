// Shared wind deformation for trees, bushes and flowers.
//
// Vertex data convention (written by the vegetation mesh generators):
//   COLOR.r  branch sway weight (0 at trunk, ~1 at twig tips)
//   COLOR.g  leaf flutter weight (0 on bark, 1 on leaf cards)
//   COLOR.b  per-branch phase in [0, 1]
//   COLOR.a  ambient occlusion (1 = open, lower inside the canopy)
//   UV2.x    whole-plant bend amount in metres at full wind (0 at the base)

uniform vec2 wind_direction = vec2(1.0, 0.35);
uniform float wind_strength : hint_range(0.0, 3.0) = 0.6;
uniform float wind_speed : hint_range(0.0, 4.0) = 1.0;

// Returns the displaced object-space vertex.
vec3 wind_position(vec3 vertex, vec3 normal, vec4 color, vec2 uv2, mat4 model_matrix, float time, float detail) {
	vec3 origin = model_matrix[3].xyz;
	float object_phase = fract(sin(dot(origin.xz, vec2(12.9898, 78.233))) * 43758.5453) * 6.2831;
	float t = time * wind_speed;

	// Wind direction in object space (instances are rotated around Y).
	vec3 world_wind = normalize(vec3(wind_direction.x, 0.0, wind_direction.y));
	mat3 world_to_object = transpose(mat3(model_matrix));
	vec3 wind = normalize(world_to_object * world_wind);

	// Gusts: a slow travelling wave across the world.
	float gust = 0.65 + 0.35 * sin(dot(origin.xz, world_wind.xz) * 0.05 - t * 0.9);
	float strength = wind_strength * gust;

	// 1) Whole plant leans and sways slowly.
	float main_sway = 0.55 + 0.45 * sin(t * 0.7 + object_phase);
	vec3 bend = wind * (uv2.x * strength * main_sway);
	// One decision per plant. Keep the whole crown moving in gusts even
	// when the small twigs and leaf flutter are too distant to resolve.
	if (detail <= 0.0) {
		return vertex + bend;
	}
	// 2) Branches bob independently.
	float branch_phase = color.b * 6.2831 + object_phase;
	vec3 branch = vec3(
		sin(t * 1.7 + branch_phase),
		sin(t * 2.3 + branch_phase * 1.3) * 0.6,
		cos(t * 1.5 + branch_phase * 0.7)) * color.r * 0.07 * strength;
	branch += wind * (color.r * 0.08 * strength * (0.5 + 0.5 * sin(t * 1.2 + branch_phase)));
	// 3) Leaves flutter quickly along their normal.
	float flutter_phase = dot(vertex, vec3(4.1, 3.3, 5.7)) + branch_phase;
	vec3 flutter = normal * (sin(t * 8.0 + flutter_phase) * color.g * 0.035 * (0.3 + strength));

	return vertex + bend + (branch + flutter) * detail;
}

vec3 apply_wind(vec3 vertex, vec3 normal, vec4 color, vec2 uv2, mat4 model_matrix, float time) {
	return wind_position(vertex, normal, color, uv2, model_matrix, time, 1.0);
}

// Bark, leaves and their shadows must use the same camera and detail factor.
vec3 apply_tree_wind(vec3 vertex, vec3 normal, vec4 color, vec2 uv2, mat4 model_matrix, float time, vec3 camera) {
	float detail = 1.0 - smoothstep(30.0, 55.0, distance(model_matrix[3].xyz, camera));
	return wind_position(vertex, normal, color, uv2, model_matrix, time, detail);
}
