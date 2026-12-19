shader_type spatial;
render_mode depth_draw_never, cull_disabled, diffuse_burley;
#include "res://assets/shaders/bear_coat.gdshaderinc"

// Long, narrow guard hairs catch low sun along the ridge. UV2 runs from
// the tip (0) into the undercoat (1), with one atlas column per lock.
uniform sampler2D locks : filter_linear_mipmap_anisotropic, repeat_disable;

void fragment() {
	vec4 fiber = texture(locks, UV2, -1.25);
	float fade = 1. - smoothstep(16., 24., length(VERTEX));
	float coverage = smoothstep(.19, .84, fiber.a);
	if (coverage * fade <= 0.) { discard; }

	float tip = 1. - UV2.y;
	float light = fiber.r - .72;
	float guard = smoothstep(.47, .84, UV.y) * tip;
	float split = nap_detail(UV2, vec2(88., 1.5));
	vec3 dye = pigment(UV, COLOR.rgb);
	ALBEDO = dye * max(.25, .92 + .35 * tip + 1.1 * light + .92 * split)
			* (1. + vec3(.34, .43, .48) * guard);
	ROUGHNESS = .86 - .19 * tip - .12 * light;
	SPECULAR = .24;
	RIM = .16 + .35 * tip;
	RIM_TINT = .9;
	BACKLIGHT = ALBEDO * (.27 * tip);
	ALPHA = coverage * fade * smoothstep(0., .24, tip);
}
