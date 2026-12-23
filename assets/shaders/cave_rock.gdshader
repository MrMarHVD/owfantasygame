shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Keep stone grain locked to the outcrop outside. Vertex red holds baked
// crevice shading, green distinguishes much smoother flowstone and straws.
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_roughness : hint_roughness_r, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 world_position;
varying vec3 world_normal;
varying float elevation;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	elevation = VERTEX.y + 10.0;
}

vec3 triplanar(sampler2D tex, vec3 p, vec3 w) {
	return texture(tex, p.zy).rgb * w.x
		+ texture(tex, p.xz).rgb * w.y
		+ texture(tex, p.xy).rgb * w.z;
}

vec3 unpack_normal(vec2 rg) {
	vec2 xy = (rg - 0.5) * vec2(2.0, -2.0);
	return vec3(xy, sqrt(max(1.0 - dot(xy, xy), 0.0)));
}

void fragment() {
	vec3 n = normalize(world_normal);
	vec3 w = pow(abs(n), vec3(4.0));
	w /= w.x + w.y + w.z;
	vec3 p = world_position * 0.35;
	float calcite = COLOR.g;
	vec3 stone = triplanar(rock_albedo, p, w);
	float luminance = dot(stone, vec3(0.2126, 0.7152, 0.0722));
	float roughness = triplanar(rock_roughness, p, w).r;
	vec3 nx = unpack_normal(texture(rock_normal, p.zy).rg);
	vec3 ny = unpack_normal(texture(rock_normal, p.xz).rg);
	vec3 nz = unpack_normal(texture(rock_normal, p.xy).rg);
	nx = vec3(nx.xy + n.zy, nx.z * n.x);
	ny = vec3(ny.xy + n.xz, ny.z * n.y);
	nz = vec3(nz.xy + n.xy, nz.z * n.z);
	vec3 relief = nx.zyx * w.x + ny.xzy * w.y + nz.xyz * w.z;

	// Long dipping rust beds cut through the shale. The same major joints
	// guide seepage into darker pools at the foot of each rock face.
	vec2 fault = p.xz + p.y * vec2(0.46, -0.31);
	float variation = texture(rock_albedo, fault * 0.32).g;
	float dip = p.y + dot(p.xz, vec2(0.055, -0.087)) + variation * 0.24;
	float band = texture(rock_albedo, vec2((p.x + p.z) * 0.19, dip * 2.7)).r;
	float vein = smoothstep(0.18, 0.39, band) * (1.0 - abs(n.y));
	float foot = 1.0 - smoothstep(0.0, 0.51, elevation);
	float damp = 1.0 - smoothstep(0.058, 0.14 + 0.07 * foot, variation + 0.26 * luminance);
	damp = mix(damp, 0.95, calcite);
	vec3 shale = mix(stone, vec3(luminance), 0.87);
	shale *= mix(vec3(0.75, 0.83, 0.95), vec3(1.09, 0.94, 0.79), smoothstep(0.05, 0.24, variation));
	shale = mix(shale, vec3(1.32, 0.85, 0.53) * luminance, vein * 0.66);
	vec3 spar = vec3(1.15, 1.03, 0.88) * (0.16 + luminance * 0.62);
	ALBEDO = mix(shale, spar, calcite) * COLOR.r * (1.0 - damp * 0.23);
	ROUGHNESS = clamp(roughness - damp * 0.37 - calcite * 0.12, 0.20, 0.95);
	SPECULAR = 0.35 + 0.14 * damp;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(mix(n, relief, 1.0 - 0.68 * calcite)), 0.0)).xyz);
}
