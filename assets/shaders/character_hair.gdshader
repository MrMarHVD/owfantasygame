shader_type spatial;
// Hair, beard, brow and lash cards, opaque pass: alpha-tested (writes depth, casts
// shadows, never mis-sorts). Its next_pass is character_hair_fringe.gdshader, which
// blends the soft strand ends that fall below the threshold. See character_hair.gdshaderinc.
render_mode cull_disabled;

#include "res://assets/shaders/character_hair.gdshaderinc"

void fragment() {
	HairSample hair = hair_sample(UV, UV2, COLOR);
	// Card normals come from the scalp; they are kept on back faces too (HAIR_FRAGMENT_COMMON).
	HAIR_FRAGMENT_COMMON(hair)
	ALPHA = hair.alpha;
	ALPHA_SCISSOR_THRESHOLD = alpha_threshold;
}
