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
	// Above the root flare, carry the photographed cracks through from
	// the same oak. Below it the scan follows each individual fork.
	float collar = smoothstep(.06, .85, COLOR.r);
	vec3 grain = mix(texture(bark_albedo, UV).rgb, texture(bark_albedo, UV2).rgb, collar);
	vec3 cushion = texture(moss, soil * .93).rgb;
	float moisture = COLOR.g * (1.0 - .67 * COLOR.b);
	float shelter = .23 * moisture + .19 * max(0., top);
	float cover = smoothstep(.30, .55, shelter + .91 * cushion.g - .48 * grain.g);
	cover *= 1.0 - collar * .89;
	float edge = smoothstep(.0, .09, COLOR.b);
	vec3 wood = grain * vec3(.64, .59, .53) * (1. - .35 * moisture);
	ALBEDO = mix(wood, cushion * vec3(.44, .68, .31), cover) * mix(.48, 1., edge);
	vec3 grain_normal = texture(bark_normal, UV).rgb;
	vec3 shoulder_normal = texture(bark_normal, UV2).rgb;
	shoulder_normal.g = 1.0 - shoulder_normal.g;
	NORMAL_MAP = mix(grain_normal, shoulder_normal, collar);
	NORMAL_MAP_DEPTH = 1.46 - .81 * cover;
	ROUGHNESS = mix(.82 - .28 * moisture, .95, cover);
	AO = COLOR.a * mix(.58, 1., edge);
	AO_LIGHT_AFFECT = .36;
	SPECULAR = .27;
}
