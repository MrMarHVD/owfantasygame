shader_type spatial;
// Hair cards, soft-edge pass (next_pass of character_hair.gdshader): alpha-blends only
// the faint strand ends below the opaque pass's threshold, behind the opaque hair in
// front of them (depth test against the opaque pass, no depth writes).
render_mode cull_disabled, blend_mix, depth_draw_never, shadows_disabled;

#include "res://assets/shaders/character_hair.gdshaderinc"

void fragment() {
	HairSample hair = hair_sample(UV, UV2, COLOR);
	// Card normals come from the scalp; they are kept on back faces too (HAIR_FRAGMENT_COMMON).
	HAIR_FRAGMENT_COMMON(hair)
	if (hair.alpha >= alpha_threshold || hair.alpha < 0.03) {
		discard;
	}
	ALPHA = hair.alpha;
}
