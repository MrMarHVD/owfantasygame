shader_type spatial;
render_mode cull_disabled;

// CityPaint palette indices distinguish the metal, wax, ash and hot cores.
uniform sampler2D scale_map : repeat_enable, filter_linear_mipmap;
varying vec3 point;

void vertex() {
	point = VERTEX;
}

void fragment() {
	int id = int(round(COLOR.a * 255.0));
	vec3 dye = pow(COLOR.rgb,vec3(2.2));
	vec2 p = point.xz + vec2(0.48,-0.67) * point.y;
	float pits = texture(scale_map, p * 5.0).r;
	float patina = texture(scale_map, p * 1.8).r;
	float fire = 1.0 + 0.14 * sin(TIME * 6.0 + p.y * 21.0) + 0.08 * sin(TIME * 13.9 + p.x * 37.0);
	if (id == 15 || id == 16) {
		vec3 metal = id == 15 ? vec3(0.23,0.093,0.03) : vec3(0.051,0.037,0.029);
		float rust = smoothstep(0.49,0.72,mix(patina,pits,0.3));
		dye = mix(metal, vec3(0.046,0.07,0.054),rust);
		METALLIC = 0.79 - 0.58 * rust;
	} else if (id == 23) {
		float heat = smoothstep(0.26, 0.68, mix(patina,pits,0.58));
		dye = vec3(0.036);
		EMISSION = mix(vec3(0.19,0.019,0.003), vec3(2.5,0.48,0.032),heat * heat) * fire;
	} else if (id == 26) {
		EMISSION = vec3(3.6,1.6,0.29) * fire;
	}
	ALBEDO = dye * (0.42 + pits * 0.83);
	ROUGHNESS = 0.54 + pits * 0.38;
	if (!FRONT_FACING) NORMAL = -NORMAL;
}
