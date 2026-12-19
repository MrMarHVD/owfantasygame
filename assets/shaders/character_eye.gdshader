shader_type spatial;
// Player eyeball: CC0 MakeHuman iris/sclera texture (veins, limbal ring) on the fitted
// high-poly eye proxy. Vertex colour R is the eyelid occlusion baked by
// tools/sculta/player/head_detail.py, so the ball darkens under the lids instead of
// staring. The glossy wet layer is the separate cornea shell (character_cornea.gdshader).

uniform sampler2D iris_texture : source_color, filter_linear_mipmap_anisotropic;
uniform float brightness = 1.0;
// The photographed sclera picks up a warmer tint toward the tear line.
uniform vec3 sclera_tint : source_color = vec3(0.93, 0.88, 0.83);
uniform float iris_contrast = 1.35;
// Transparent keeps the original eye. Pigment preserves the photographed
// radial striations and limbal ring, without colouring the sclera.
uniform vec4 iris_pigment : source_color = vec4(0.0);

void fragment() {
	vec3 eye = texture(iris_texture, UV).rgb;
	// Separate the two photographed irises by UV island. A saturation mask
	// misses dark iris fibres and inadvertently dyes blood vessels.
	vec2 center = UV.x > UV.y ? vec2(0.703, 0.297) : vec2(0.297, 0.703);
	float r = distance(UV, center) / 0.115;
	float aa = clamp(0.5 * fwidth(r), 0.025, 0.65);
	float iris = 1.0 - smoothstep(0.97 - aa, 0.97 + aa, r);
	float pupil = 1.0 - smoothstep(0.28 - aa, 0.28 + aa, r);
	float limbus = smoothstep(0.83 - aa, 0.94 + aa, r);
	vec3 iris_color = pow(eye, vec3(iris_contrast)) * 0.9;
	float detail = dot(iris_color, vec3(0.2126, 0.7152, 0.0722));
	iris_color = mix(iris_color, detail * iris_pigment.rgb * 5.0, iris_pigment.a);
	// Let the iris retain light under the tear film. Keep the pupil clear
	// of pigment and soften its boundary as the eye becomes subpixel.
	iris_color *= (1.18 - 0.48 * limbus);
	iris_color = mix(iris_color, vec3(0.0015), pupil);
	float occlusion = COLOR.r;
	vec3 sclera = eye * sclera_tint * mix(vec3(1.0, 0.78, 0.72), vec3(1.0), occlusion);
	// The lid mask already darkens the eye in albedo. Retain some sky
	// reflection in the socket when the whole face is in shadow.
	ALBEDO = mix(sclera, iris_color, iris) * brightness * mix(0.60, 1.0, occlusion);
	AO = mix(0.46, 1.0, occlusion);
	AO_LIGHT_AFFECT = 0.35;
	ROUGHNESS = mix(0.35, 0.59, iris);
	SPECULAR = mix(0.21, 0.08, iris);
	SSS_STRENGTH = 0.23 * (1.0 - iris);
}
