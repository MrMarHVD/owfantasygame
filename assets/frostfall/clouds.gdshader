shader_type sky;
uniform sampler2D weather : filter_linear_mipmap, repeat_enable;

// A torn front over the icefield. Sample towards the sun a second time
// to separate the illuminated ragged edges from the underside.
float deck(vec2 p) {
	float swell = texture(weather, p).r;
	vec2 q = p * 2.63 + vec2(-0.31, 0.19) * swell;
	float billow = texture(weather, q).r;
	float rag = texture(weather, q * 3.6 + billow * 0.25).r;
	return swell * 0.56 + billow * 0.27 + rag * 0.13 + texture(weather, q * 9.4).r * 0.04;
}

void sky() {
	vec3 ray = EYEDIR;
	float up = max(ray.y, 0.0);
	vec3 cold = mix(vec3(.78,.9,1.12), vec3(.057,.151,.29), 1.0-exp(-up*4.0));
	vec2 p = ray.xz * 0.76 / (up + .56) + vec2(0.34, 0.685);
	float gap = smoothstep(.56,1.,dot(ray,normalize(vec3(-.68,.56,-1.))));
	float storm = deck(p) + .071 - .125 * gap;
	float rim = smoothstep(-.045,.14,storm - deck(p + vec2(-.042,.027)) + .1 * gap);
	float thickness = smoothstep(.368,.59,storm);
	vec3 light = mix(vec3(.86,.91,.98),vec3(1.9,1.29,.84),gap);
	vec3 clouds = mix(light,vec3(.043,.069,.114),thickness) + rim * light * (.51 - .44 * thickness);
	cold += vec3(1.9,1.13,.51)*pow(gap,7.);
	vec3 sky_light = mix(cold,clouds,smoothstep(.34,.44,storm)*smoothstep(.05,.21,up));
	COLOR = mix(vec3(.23,.27,.33),sky_light,smoothstep(-.24,0.,ray.y));
}
