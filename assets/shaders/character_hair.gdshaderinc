// Shared body of the hair card shaders (character_hair.gdshader = opaque alpha-tested
// pass, character_hair_fringe.gdshader = soft alpha-blended edge pass drawn after it).
//
// Cards come from tools/sculta/player/hair_cards.py: UV = strand atlas coordinate
// (v = root -> tip), UV2 = (layer + per-card random, root -> tip), COLOR.r = layer
// occlusion, TANGENT = strand direction. Lighting is a Kajiya-Kay style hair model:
// wrapped diffuse plus two highlights along the strand, a sharp white primary shifted
// toward the root and a broader hair-coloured secondary shifted toward the tip.

uniform sampler2D strand_texture : hint_default_white, filter_linear_mipmap_anisotropic;
uniform vec3 hair_color : source_color = vec3(0.16, 0.105, 0.065);
uniform vec3 tip_color : source_color = vec3(0.24, 0.17, 0.11);
// true: strand_texture is a plain colour+alpha image (MakeHuman brows/lashes), not the atlas.
uniform bool color_texture = false;
uniform float opacity : hint_range(0.0, 1.0) = 1.0;
uniform float alpha_threshold : hint_range(0.0, 1.0) = 0.5;
// Only compensate for moderate filtering. Large boosts merge brows and
// overlapping locks into a single opaque silhouette at gameplay distance.
uniform float mip_alpha_boost : hint_range(0.0, 1.0) = 0.09;
uniform float primary_shift = 0.12;
uniform float secondary_shift = -0.1;
uniform float primary_exponent = 220.0;
uniform float secondary_exponent = 40.0;
uniform float primary_strength = 0.028;
uniform float secondary_strength = 0.10;
// Fades strands in over the first part of the card so card roots never show as a line.
uniform float root_fade : hint_range(0.0, 0.5) = 0.12;
uniform float roughness : hint_range(0.0, 1.0) = 0.85;

varying vec3 strand_tangent;
varying float strand_shift;
varying vec3 strand_albedo;

struct HairSample {
	vec3 albedo;
	float alpha;
	float occlusion;
	float shift;
};

HairSample hair_sample(vec2 uv, vec2 uv2, vec4 vertex_color) {
	vec4 texel = texture(strand_texture, uv);
	float brightness;
	float strand_id;
	float depth;
	if (color_texture) {
		brightness = 0.7 + 0.6 * texel.r;
		// Keep brow and lash glints attached to the filtered hairs.
		strand_id = texel.r;
		depth = 0.7;
	} else {
		brightness = texel.r / 0.7;
		strand_id = texel.g;
		depth = texel.b;
	}
	float lod = textureQueryLod(strand_texture, uv).y;
	float card_random = fract(uv2.x);
	float along = uv2.y;
	float alpha = clamp(texel.a * (1.0 + clamp(lod, 0.0, 3.0) * mip_alpha_boost), 0.0, 1.0);
	if (root_fade > 0.0) {
		// Taper both sides of each atlas column and stagger where individual
		// strands leave the scalp. A shared fade gives each card a straight edge.
		float across = fract(uv.x * 8.0);
		float edge = min(across, 1.0 - across);
		float start = root_fade * (0.32 * strand_id + 0.45 * (1.0 - smoothstep(0.0, 0.31, edge)));
		alpha *= smoothstep(start, start + root_fade, along) * smoothstep(0.03, 0.14, edge);
	}
	vec3 color = mix(hair_color, tip_color, smoothstep(0.25, 1.0, along));
	color *= brightness * (0.8 + 0.4 * card_random);
	HairSample result;
	result.occlusion = vertex_color.r * mix(0.78, 1.0, depth);
	result.albedo = color;
	result.alpha = alpha * opacity;
	result.shift = (strand_id - 0.5) * 0.38 + (card_random - 0.5) * 0.1
			+ (along - 0.5) * 0.08;
	return result;
}

// Writes the shared fragment outputs (built-ins are only reachable from fragment(), so
// this is a macro rather than a function).
#define HAIR_FRAGMENT_COMMON(hair) \
	ALBEDO = hair.albedo; \
	strand_albedo = hair.albedo; \
	strand_shift = hair.shift; \
	AO = hair.occlusion; \
	AO_LIGHT_AFFECT = 0.5; \
	ROUGHNESS = roughness; \
	SPECULAR = 0.04; \
	if (!FRONT_FACING) { NORMAL = -NORMAL; } \
	strand_tangent = normalize(TANGENT);

float strand_highlight(vec3 tangent, vec3 normal, float shift, vec3 half_vector, float exponent) {
	vec3 shifted = normalize(tangent + normal * shift);
	float t_dot_h = dot(shifted, half_vector);
	float sin_squared = max(1.0 - t_dot_h * t_dot_h, 0.0);
	float direction = smoothstep(-1.0, 0.0, t_dot_h);
	return direction * pow(sin_squared, 0.5 * exponent);
}

void light() {
	vec3 n = NORMAL;
	float n_dot_l = dot(n, LIGHT);
	float wrapped = clamp((n_dot_l + 0.45) / 1.45, 0.0, 1.0);
	vec3 light_energy = ATTENUATION * LIGHT_COLOR / PI;
	// Light transmitted through a lock is warmer toward the silhouette.
	float back = max(-dot(LIGHT, VIEW), 0.0);
	float transmission = back * back * (1.0 - abs(dot(strand_tangent, LIGHT)));
	DIFFUSE_LIGHT += (wrapped + vec3(0.50, 0.32, 0.16) * transmission) * light_energy;
	vec3 half_vector = normalize(LIGHT + VIEW);
	float primary = strand_highlight(strand_tangent, n, primary_shift + strand_shift, half_vector, primary_exponent);
	float secondary = strand_highlight(strand_tangent, n, secondary_shift + strand_shift, half_vector, secondary_exponent);
	vec3 highlight = primary * primary_strength * mix(vec3(1.0, 0.95, 0.88), strand_albedo * 4.0, 0.4)
			+ secondary * secondary_strength * strand_albedo * 2.5;
	SPECULAR_LIGHT += highlight * clamp(n_dot_l * 0.8 + 0.3, 0.0, 1.0) * light_energy;
}
