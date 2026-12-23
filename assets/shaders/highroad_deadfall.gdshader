shader_type spatial;
render_mode cull_disabled, diffuse_burley;

uniform vec2 sink_range;
uniform sampler2D bark : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss : source_color, filter_linear_mipmap, repeat_enable;
varying vec3 site;

void vertex() {
	site = vec3(VERTEX.xz, NORMAL.y);
	VERTEX.y -= 1.28 * smoothstep(sink_range.x, sink_range.y, distance(MAIN_CAM_INV_VIEW_MATRIX[3].xyz, VERTEX));
}

void fragment() {
	vec3 wood = texture(bark, UV).rgb;
	if (UV2.x < .5) {
		float wet = UV2.y;
		vec3 pad = texture(moss, site.xy * .89).rgb;
		float cover = smoothstep(.27, .54, .29 * wet + .23 * site.z + pad.g - .54 * wood.g);
		ALBEDO = mix(wood * vec3(.64,.49,.37), pad * vec3(.85,.98,.62), cover) * COLOR.rgb;
		NORMAL_MAP = texture(relief, UV).rgb;
		NORMAL_MAP_DEPTH = 1.26 - .72 * cover;
		ROUGHNESS = mix(.85 - .37 * wet, .95, cover);
		AO = COLOR.r;
	} else {
		float radius = UV2.x < 1.5 ? length(UV) : UV.x;
		ALBEDO = COLOR.rgb * (.69 + .12 * sin(radius * 83. + wood.r * 9.) + wood.r);
		ROUGHNESS = .82;
	}
	SPECULAR = .23;
}
