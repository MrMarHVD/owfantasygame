shader_type spatial;
render_mode cull_disabled, diffuse_burley;
uniform sampler2D bark : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D split : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 site;
void vertex() {
	site = vec3(VERTEX.xz, NORMAL.y);
}
void fragment() {
	vec3 wood = texture(bark, UV).rgb;
	vec3 weather = texture(bark, site.xy * .72 + UV * .4).rgb;
	vec3 pad = texture(moss, site.xy * 1.51).rgb;
	vec3 grain = texture(split, UV * vec2(2.3, 1.05)).rgb;
	if (UV2.x < .5) {
		float cover = smoothstep(.23, .41, .27 * site.z + .94 * pad.g - .68 * weather.g + .06 * UV2.y);
		vec3 fiber = wood * vec3(.61, .47, .36) * (.55 + 1.65 * weather.r);
		ALBEDO = mix(fiber, pad * vec3(.41,.52,.26), cover) * COLOR.rgb;
		NORMAL_MAP = texture(relief, UV).rgb;
		NORMAL_MAP_DEPTH = 1.45 - .55 * cover;
		ROUGHNESS = mix(.49 + weather.r * .43, .95, cover);
		AO = COLOR.r;
	} else {
		ALBEDO = COLOR.rgb * (vec3(.18) + grain * 1.4 + .74 * wood.r);
		ROUGHNESS = .83;
		NORMAL_MAP = texture(relief, UV * 2.0).rgb;
		NORMAL_MAP_DEPTH = .81;
	}
	SPECULAR = .26;
}
