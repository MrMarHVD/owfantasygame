shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec2 sink_range;
uniform sampler2D bark_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bark_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform sampler2D moss : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D duff : source_color, filter_linear_mipmap, repeat_enable;
varying vec2 soil;
varying float top;

void vertex() {
	soil = VERTEX.xz;
	top = NORMAL.y;
	// Sink the tips first, leaving the main buttress until the last few metres.
	float distance_to_eye = distance(VERTEX, MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
	VERTEX.y -= 1.9 * smoothstep(sink_range.x, sink_range.y, distance_to_eye);
}

void fragment() {
	// Above the root flare, carry the photographed cracks through from
	// the same tree. Below it the scan follows each individual fork.
	float collar = smoothstep(.06, .85, COLOR.r);
	vec3 grain = mix(texture(bark_albedo, UV).rgb, texture(bark_albedo, UV2).rgb, collar);
	vec3 cushion = texture(moss, soil * .93).rgb;
	float moisture = COLOR.g * (1.0 - .67 * COLOR.b);
	float shelter = .23 * moisture + .19 * max(0., top);
	float cover = smoothstep(.30, .55, shelter + .91 * cushion.g - .48 * grain.g);
	cover *= 1.0 - collar * .89;
	// Project the same bed of fallen leaves as the terrain over the buried
	// edges. Small fragments of leaf litter break the line of root and soil.
	vec3 litter = texture(duff, soil * .244).rgb;
	float edge = smoothstep(.0, .075, COLOR.b + .055 * (grain.g - litter.g));
	vec3 wood = grain * tint * (1.0 - .35 * moisture);
	vec3 bark = mix(wood, cushion * vec3(.44, .68, .31), cover);
	ALBEDO = mix(litter * vec3(.48, .39, .31), bark, edge);
	vec3 grain_normal = texture(bark_normal, UV).rgb;
	vec3 shoulder_normal = texture(bark_normal, UV2).rgb;
	shoulder_normal.g = 1.0 - shoulder_normal.g;
	NORMAL_MAP = mix(grain_normal, shoulder_normal, collar);
	NORMAL_MAP_DEPTH = (1.46 - .81 * cover) * mix(.45, 1., edge);
	ROUGHNESS = mix(.82 - .28 * moisture, .95, cover);
	AO = COLOR.a * mix(.58, 1., edge);
	AO_LIGHT_AFFECT = .36;
	SPECULAR = .27;
}
