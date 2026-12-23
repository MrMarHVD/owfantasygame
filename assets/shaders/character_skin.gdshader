shader_type spatial;
// Player skin (tools/player/bake_player.gd): CC0 MakeHuman photo skin texture in the
// base mesh's UVs, tinted to the character's tone and multiplied by the baked skin
// paint (vertex colour: stubble shadow under the beard, hair roots, lip line). Vertex
// alpha is the skin's oiliness (lower = glossier T-zone, lips). A tiling detail normal
// map adds pores and the fine crease network; screen-space subsurface scattering
// softens the light like real skin.

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D face_texture : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D face_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D face_detail : hint_default_black, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float freckles : hint_range(-1.0, 1.0) = 0.0;
uniform float wrinkles : hint_range(-1.0, 1.0) = 0.0;
uniform sampler2D stubble_texture : hint_default_black, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float stubble_strength : hint_range(0.0, 1.0) = 1.0;
uniform sampler2D detail_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
// The photo texture is quite pink; under warm sun it reads sunburnt without this.
uniform float saturation : hint_range(0.0, 1.0) = 1.0;
uniform float roughness : hint_range(0.0, 1.0) = 0.5;
uniform float specular : hint_range(0.0, 1.0) = 0.4;
uniform float sss_strength : hint_range(0.0, 1.0) = 0.5;
// Detail normal: strength and tiling (repeats per UV unit; ~1.7 m of head per UV unit).
uniform float detail_strength : hint_range(0.0, 2.0) = 0.5;
uniform float detail_scale = 60.0;

void fragment() {
	vec3 photo = texture(albedo_texture, UV).rgb;
	// Portrait tile from pad_skin_texture.py. Feather into the underlying body atlas.
	vec2 face_uv = UV * 4.0 - vec2(368.0, 200.0) / 128.0;
	vec2 edge = min(face_uv, 1.0 - face_uv);
	float coverage = smoothstep(0.0, 0.06, min(edge.x, edge.y));
	vec2 dx = dFdx(face_uv);
	vec2 dy = dFdy(face_uv);
	vec2 folds = vec2(0.0);
	float surface = 0.0;
	float roots = 0.0;
	if (coverage > 0.0) {
		// Keep one extra half mip of detail before temporal filtering. Bring
		// out local pigmentation without sharpening the lips or hairline.
		vec4 portrait = textureGrad(face_texture, face_uv, dx * 0.72, dy * 0.72);
		vec3 average = textureGrad(face_texture, face_uv, dx * 3.0, dy * 3.0).rgb;
		vec3 contrast = clamp(portrait.rgb - average, -0.18 * portrait.rgb, 0.18 * portrait.rgb);
		portrait.rgb += 0.45 * contrast;
		folds = (textureGrad(face_normal, face_uv, dx * 0.72, dy * 0.72).rg * 2.0 - 1.0) * coverage;
		// Neutral values use the baked portrait directly. Only the affected
		// areas change colour, with a warmer falloff for sun spots.
		if (freckles != 0.0 || wrinkles != 0.0) {
			vec3 marks = textureGrad(face_detail, face_uv, dx * 0.72, dy * 0.72).rgb;
			float cavities = marks.g * wrinkles;
			float pigment_shift = marks.r * freckles + 0.84 * cavities;
			portrait.rgb *= exp2(-vec3(0.8, 1.6, 1.95) * pigment_shift);
			portrait.a = clamp(portrait.a + 0.36 * cavities, 0.08, 0.92);
			folds *= 1.0 + 0.85 * marks.b * wrinkles;
		}
		photo = mix(photo, portrait.rgb, coverage);
		surface = (portrait.a - 0.5) * coverage;
		roots = textureGrad(stubble_texture, face_uv, dx, dy).r * coverage * stubble_strength;
	}
	float luma = dot(photo, vec3(0.2126, 0.7152, 0.0722));
	float chroma = mix(saturation * 0.86, saturation, coverage);
	vec3 skin = mix(vec3(luma), photo, chroma) * tint * COLOR.rgb;
	// Break up the broad, smooth colour of the body atlas at portrait range.
	// Use a second scale of the pore texture so pigment and relief differ.
	vec2 pigment = texture(detail_normal, UV * (detail_scale * 0.19)).rg - 0.5;
	skin *= vec3(0.96, 0.97, 0.93) + pigment.x * vec3(0.33, 0.51, 0.57);
	// Keep short hairs visible between the beard cards as the shells thin out.
	ALBEDO = skin * (1.0 - 0.78 * roots);
	float oiliness = 1.0 - COLOR.a;
	// Use the two stored normal channels. GPU normal compression may drop
	// blue entirely, so it cannot describe pore depth or skin darkness.
	vec2 slope = texture(detail_normal, UV * detail_scale).rg * 2.0 - 1.0;
	float crease = min(dot(slope, slope), 1.0);
	float dry = clamp(0.5 + surface + 0.22 * roots - 0.48 * oiliness + 0.27 * crease, 0.0, 1.0);
	ROUGHNESS = clamp(roughness + 0.35 * (dry - 0.5) + 0.18 * pigment.y, 0.29, 0.76);
	SPECULAR = specular * mix(1.10, 0.85, dry);
	NORMAL_MAP = vec3(clamp(slope + 1.65 * folds, vec2(-0.98), vec2(0.98)) * 0.5 + 0.5, 1.0);
	ALBEDO *= 1.0 - 0.21 * detail_strength * crease;
	// Soften the relief on the oily T-zone. Fade microstructure at distance
	// with filtered normals instead of undersampling the pore map.
	NORMAL_MAP_DEPTH = detail_strength * mix(0.37, 0.90, dry);
	// Preserve the lip line and stubble in the diffusion pass.
	SSS_STRENGTH = sss_strength * mix(0.48, 1.0, smoothstep(0.06, 0.42, luma)) * (1.0 - 0.38 * coverage);
	// Thin parts (ears, nostrils) glow faintly red when back-lit.
	BACKLIGHT = vec3(0.12, 0.035, 0.018) * (0.45 + 0.55 * oiliness);
}
