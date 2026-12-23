shader_type spatial;
render_mode cull_disabled, diffuse_burley;

// UV is the turn around the stem and the distance along the profile.
// Each colony has a local clock. UV2 stores delay and luminous tissue.
uniform float age = 0.0;
varying vec3 site;

void vertex() {
	site = VERTEX;
}

void fragment() {
	float fine = sin(UV.x * 289.0265 + 2.2 * sin(UV.y * 7.0));
	float veins = sin(UV.x * 119.3805 + 2.6 * sin(UV.y * 3.5));
	float grain = sin(dot(site, vec3(384.7, 510.9, 628.8)) + 5.0 * fine);
	float striation = (fine * 0.021 + veins * 0.048) * (1.0 - smoothstep(0.005, 0.022, fwidth(UV.x)));
	float wave = age - UV2.x;
	float glow = smoothstep(0.0, 0.32, wave) * (1.0 - smoothstep(1.0, 3.8, wave));
	float tissue = UV2.y * glow;
	ALBEDO = COLOR.rgb * (1.0 + striation + grain * 0.036) * mix(vec3(1.0), vec3(0.42, 1.0, 0.77), tissue);
	ROUGHNESS = 0.6 + veins * 0.04 - 0.19 * smoothstep(0.67, 0.84, UV.y);
	SPECULAR = 0.36;
	EMISSION = vec3(0.33, 1.0, 0.51) * (0.019 + tissue * (1.55 + striation));
}
