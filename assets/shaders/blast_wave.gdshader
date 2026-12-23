shader_type spatial;
render_mode unshaded, fog_disabled, depth_draw_never, shadows_disabled;

uniform sampler2D scene : hint_screen_texture, filter_linear, repeat_disable;
instance uniform float strength = 1.0;

void fragment() {
	// Opposite bends at the leading compression and trailing rarefaction.
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float compression = smoothstep(.02, .2, facing) * (1.0 - smoothstep(.2, .42, facing));
	float wake = smoothstep(.27, .42, facing) * (1.0 - smoothstep(.42, .65, facing));
	vec2 offset = NORMAL.xy * (compression - .58 * wake) * vec2(.008, .013);
	ALBEDO = textureLod(scene, SCREEN_UV + offset, 0.0).rgb + vec3(.45, .38, .21) * compression;
	ALPHA = strength * (.74 * compression + .44 * wake);
}
