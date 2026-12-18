shader_type spatial;
render_mode cull_disabled;

uniform sampler2D detail_noise : filter_linear_mipmap, repeat_enable;
uniform vec3 dye : source_color;
uniform bool shorts;
uniform float pattern;

void fragment() {
	// PlayerRig stores rest positions in the two UV channels. Cut the
	// sleeves, knees and loose fibres there so the silhouette follows IK.
	vec3 p = vec3(UV, UV2.x);
	vec2 panel = vec2(p.x + 0.66 * p.z, p.y + 0.18 * p.z) + pattern;
	float dirt = texture(detail_noise, panel * 2.7).r;
	float warp = texture(detail_noise, panel * vec2(14.0, 1.6)).r;
	float fleck = texture(detail_noise, panel * 28.0).r;
	float edge = shorts ? p.y - 0.58 : min(p.y - 0.85, 0.36 - abs(p.x));
	float wear = edge + (dirt - 0.5) * 0.17 + (warp - 0.5) * 0.09 + (fleck - 0.5) * 0.018;
	float split = smoothstep(0.65, 0.85, warp) * 0.076;
	if (wear < split) {
		discard;
	}
	float threads = sin(panel.x * 2230.0) * sin(panel.y * 1950.0);
	threads *= 1.0 - smoothstep(0.001, 0.004, length(fwidth(panel)));
	float fray = 1.0 - smoothstep(0.0, 0.015, wear - split);
	vec3 stain = mix(vec3(0.22, 0.18, 0.14), vec3(1.12), smoothstep(0.18, 0.66, dirt));
	ALBEDO = dye * stain * (0.7 + 0.58 * fleck + 0.15 * threads) + vec3(0.11, 0.086, 0.05) * fray;
	ROUGHNESS = 0.94;
	SPECULAR = 0.19;
}
