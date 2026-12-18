shader_type spatial;
// Beard fur shells (tools/sculta/player/hair_cards.py beard_shells): each shell is the
// beard skin pushed out and leaning along the comb direction. Individual hairs are cut
// out of every shell with 3D cell noise around the rest-pose root position stored in
// UV/UV2.x, so hairs line up from shell to shell and there are no UV seams. A hair has a
// random length; it thins toward its tip and stops at shells above it. Far away (cells
// smaller than a pixel) the lower shells turn solid so the beard does not dissolve.
// Lighting is the hair model of character_hair.gdshaderinc (tangent = comb direction).
render_mode cull_disabled;

#include "res://assets/shaders/character_hair.gdshaderinc"

uniform float cell_size = 0.0011;
uniform float hair_radius = 0.34;   // root radius as a fraction of the cell
// Hair cross-sections are stretched along the comb direction so that consecutive
// (leaning) shells join up into continuous strands instead of dotted lines.
uniform float elongation = 3.5;

varying vec3 comb_direction;

void vertex() {
	comb_direction = normalize(TANGENT);  // model space (rest pose for the rigid head)
}

vec3 hash33(vec3 p) {
	p = vec3(dot(p, vec3(127.1, 311.7, 74.7)), dot(p, vec3(269.5, 183.3, 246.1)), dot(p, vec3(113.5, 271.9, 124.6)));
	return fract(sin(p) * 43758.5453123);
}

void fragment() {
	vec3 root = vec3(UV.x, UV.y, UV2.x) / cell_size;
	float height = UV2.y;
	// Vary coverage across neighbouring follicles in rest space, retaining a
	// fuller chin than cheeks. All shells sample the same patch at each root.
	vec3 p = root * cell_size;
	float patch = 0.5 + 0.25 * sin(dot(p, vec3(381.0, 127.0, 151.0)))
			+ 0.25 * sin(dot(p, vec3(-91.0, 434.0, 327.0)));
	float chin = smoothstep(0.4, 0.8, COLOR.r);
	float density = COLOR.g * mix(0.58 + 0.39 * patch, 1.0, chin);
	// Keep hairs at least ~0.42 px wide so they don't alias away at a distance.
	float footprint = length(fwidth(root));
	float min_radius = 0.42 * footprint;
	vec3 cell = floor(root);
	vec3 local = root - cell;
	float best = -1.0;
	// Once a pixel spans the whole follicle, use the correlated patch
	// colour and skip all 27 neighbour tests on every beard shell.
	float far_amount = smoothstep(0.6, 1.6, footprint);
	float best_id = 0.5;
	if (footprint < 1.6) {
		for (int z = -1; z <= 1; z++) {
			for (int y = -1; y <= 1; y++) {
				for (int x = -1; x <= 1; x++) {
					vec3 offset = vec3(float(x), float(y), float(z));
					vec3 random = hash33(cell + offset);
					vec3 random2 = hash33(cell + offset + 17.0);
					if (random2.y > density * 1.15) {
						continue;  // sparser toward the beard edge
					}
					float hair_length = 0.30 + 0.70 * random2.x;
					if (height > hair_length) {
						continue;
					}
					float radius = max(hair_radius * sqrt(1.0 - height / hair_length) + 0.04, min_radius);
					vec3 delta = offset + random - local;
					float along_comb = dot(delta, comb_direction);
					float distance = length(delta - comb_direction * along_comb * (1.0 - 1.0 / elongation));
					float score = 1.0 - distance / radius;
					if (score > best) {
						best = score;
						best_id = random2.z;
					}
				}
			}
		}
	}
	best_id = mix(best_id, 0.32 + patch * 0.36, far_amount);
	// When follicles are unresolved the lower shells turn solid.
	float near_alpha = best > 0.0 ? 1.0 : 0.0;
	float far_alpha = height < 0.55 * density ? 1.0 : 0.0;
	float alpha = mix(near_alpha, far_alpha, far_amount);

	HairSample hair;
	float along = height;
	hair.albedo = mix(hair_color, tip_color, smoothstep(0.43, 1.0, along) * 0.68) * (0.55 + 0.95 * best_id);
	hair.occlusion = mix(0.5, 1.0, smoothstep(0.0, 0.8, height));
	hair.alpha = alpha;
	hair.shift = (best_id - 0.5) * 0.25;
	HAIR_FRAGMENT_COMMON(hair)
	ALPHA = alpha;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
