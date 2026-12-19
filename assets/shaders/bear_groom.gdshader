shader_type spatial;
render_mode depth_draw_never, cull_disabled, diffuse_burley;
#include "res://assets/shaders/bear_coat.gdshaderinc"

// UV2 runs from the end (0) into the down (1). Each ribbon carries a
// column of the filament atlas, with its own bend and tip pigmentation.
uniform sampler2D locks : filter_linear_mipmap_anisotropic, repeat_disable;

void fragment() {
	float tip = 1. - UV2.y;
	vec4 fiber = texture(locks, UV2, -1.15);
	float fade = 1. - smoothstep(16., 24., length(VERTEX));
	float coverage = smoothstep(.13, .87, fiber.a) * smoothstep(.0, .21, tip);
	// Separate a few long guard hairs, fading to the average tint as the
	// filament spacing falls below a pixel. Compute gradients before discard.
	float strand = nap_detail(UV2, vec2(31., 1.4));
	if (coverage * fade <= 0.) { discard; }

	float light = fiber.r - .76;
	float ridge = smoothstep(.47, .84, UV.y) * tip;
	vec3 dye = pigment(UV, COLOR.rgb);
	ALBEDO = dye * max(.26, .96 + .16 * tip + 1.35 * light + .73 * strand);
	// The hair normals follow the hide, including on reverse-facing folds.
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	ROUGHNESS = .85 - .16 * tip - .09 * light;
	SPECULAR = .22 + .08 * ridge;
	RIM = .11 + .29 * tip + .12 * ridge;
	RIM_TINT = .88;
	BACKLIGHT = ALBEDO * (.32 * tip);
	ALPHA = coverage * fade;
}
