shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D stone : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rough : hint_roughness_r, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass : source_color, filter_linear_mipmap_anisotropic, repeat_enable;

// The masonry is in world metres. Each block has its own mineral tint,
// exposure at its bed joint, and capillary moisture at the foot of the wall.
varying vec3 pos;
varying flat vec3 axis;
void vertex() {
	pos = VERTEX;
	axis = NORMAL;
}

void fragment() {
	vec3 n = normalize(axis);
	// Use a planar projection per cut face. The broken corners get a
	// different direction of rock grain from the broad faces.
	vec3 u = abs(n.y) > 0.78 ? normalize(cross(n, vec3(0., 0., 1.))) :
			normalize(cross(n, vec3(0., 1., 0.)));
	vec3 v = cross(n, u);
	vec2 uv = vec2(dot(pos, u), dot(pos, v)) * 0.56 + COLOR.r * vec2(17., -6.);
	vec3 granite = texture(stone, uv).rgb;
	vec3 film = texture(grass, pos.xz * 0.82 + vec2(1.1, -0.68) * pos.y).rgb;
	vec2 relief = (texture(normal_map, uv).rg * 2.0 - 1.0) * vec2(0.64, -0.64);
	vec3 surface = normalize(n + relief.x * u + relief.y * v);
	float weather = texture(stone, vec2(pos.x + pos.z, pos.y) * 0.18).g;
	float wet = COLOR.b;
	float recess = 1.0 - COLOR.g;
	float stain = smoothstep(0.035, 0.23, weather);
	float moss = smoothstep(0.68, 1.16, surface.y * 0.65 + stain * 0.85 +
			recess * 0.24 + wet * 0.28 + (film.g - 0.18) * 1.7);
	vec3 rock = granite * mix(vec3(0.61,0.68,0.78), vec3(1.39,1.25,1.07), COLOR.r);
	float lichen = smoothstep(0.055, 0.12, granite.g - granite.b) * stain;
	rock += vec3(0.12,0.13,0.088) * lichen;
	ALBEDO = mix(rock, film * vec3(0.57,0.74,0.40), moss)
			* (1.0 - recess * 0.72) * (1.0 - wet * 0.27);
	ROUGHNESS = mix(texture(rough, uv).r * (1.0 - 0.26 * wet), 0.96, moss);
	SPECULAR = 0.26;
	NORMAL = normalize((VIEW_MATRIX * vec4(surface, 0.0)).xyz);
}
