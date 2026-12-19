shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D bark_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bark_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss : source_color, filter_linear_mipmap, repeat_enable;
varying vec2 soil;
varying float top;

void vertex() {
	soil = VERTEX.xz;
	top = NORMAL.y;
	// Sink the tips first, leaving the main buttress until the last few metres.
	float distance_to_eye = distance(VERTEX, MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
	VERTEX.y -= 1.9 * smoothstep(24.0, 39.0, distance_to_eye);
}

void fragment() {
	vec3 grain = texture(bark_albedo, UV).rgb;
	vec3 cushion = texture(moss, soil * .93).rgb;
	float moisture = COLOR.g * (1.0 - .67 * COLOR.b);
	float shelter = .23 * moisture + .19 * max(0., top);
	float cover = smoothstep(.31, .55, shelter + 1.45 * cushion.g - .49 * grain.g);
	float edge = smoothstep(.0, .09, COLOR.b);
	vec3 wood = grain * vec3(.64, .59, .53) * (1. - .35 * moisture);
	ALBEDO = mix(wood, cushion * vec3(.74, .85, .54), cover) * mix(.48, 1., edge);
	NORMAL_MAP = texture(bark_normal, UV).rgb;
	NORMAL_MAP_DEPTH = 1.46 - .81 * cover;
	ROUGHNESS = mix(.82 - .28 * moisture, .95, cover);
	AO = COLOR.a * mix(.58, 1., edge);
	AO_LIGHT_AFFECT = .36;
	SPECULAR = .27;
}
