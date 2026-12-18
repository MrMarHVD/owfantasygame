shader_type spatial;
// Player eyeball: CC0 MakeHuman iris/sclera texture (veins, limbal ring) on the fitted
// high-poly eye proxy. Vertex colour R is the eyelid occlusion baked by
// tools/sculta/player/head_detail.py, so the ball darkens under the lids instead of
// staring. The glossy wet layer is the separate cornea shell (character_cornea.gdshader).

uniform sampler2D iris_texture : source_color, filter_linear_mipmap_anisotropic;
uniform float brightness = 1.0;
// The texture's sclera is a neutral grey-white; real sclera is slightly warm and never
// pure white. Low-saturation texels are tinted, the coloured iris gets extra contrast.
uniform vec3 sclera_tint : source_color = vec3(0.93, 0.88, 0.83);
uniform float iris_contrast = 1.35;
// Transparent keeps the original eye. Pigment preserves the photographed
// radial striations and limbal ring, without colouring the sclera.
uniform vec4 iris_pigment : source_color = vec4(0.0);

void fragment() {
	vec3 eye = texture(iris_texture, UV).rgb;
	float saturation = max(eye.r, max(eye.g, eye.b)) - min(eye.r, min(eye.g, eye.b));
	float iris = smoothstep(0.06, 0.18, saturation);
	vec3 iris_color = pow(eye, vec3(iris_contrast)) * 0.9;
	float detail = dot(iris_color, vec3(0.2126, 0.7152, 0.0722));
	iris_color = mix(iris_color, detail * iris_pigment.rgb * 5.0, iris_pigment.a);
	eye = mix(eye * sclera_tint, iris_color, iris) * brightness;
	float occlusion = COLOR.r;
	ALBEDO = eye * mix(0.55, 1.0, occlusion);
	AO = occlusion;
	AO_LIGHT_AFFECT = 0.6;
	ROUGHNESS = 0.35;
	SPECULAR = 0.25;
	SSS_STRENGTH = 0.25;
}
