shader_type canvas_item;
render_mode unshaded;

// Sample a softer mip only while the encounter result is visible.
uniform sampler2D world : hint_screen_texture, repeat_disable, filter_linear_mipmap;

void fragment() {
	float lod = max(0.0, log2(1.0 / (270.0 * SCREEN_PIXEL_SIZE.y)));
	vec3 scene = textureLod(world, SCREEN_UV, lod).rgb;
	vec2 p = SCREEN_UV - vec2(0.5);
	float edge = mix(0.29, p.y < 0.0 ? 0.8 : 0.92, abs(p.y) * 2.0);
	vec3 shade = mix(scene, vec3(0.01, 0.03, 0.04), edge);
	float center = 0.62 * max(0.0, 1.0 - length(p) / 0.39);
	COLOR = vec4(mix(shade, vec3(0.016, 0.035, 0.059), center), 1.0);
}
