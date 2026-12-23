shader_type spatial;
// Boulders and stones: world-space triplanar PBR (no UV seams on scaled or
// rotated instances), a moss/lichen cap on upward faces and a darker damp
// band where the rock enters the soil.
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D rock_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_roughness : hint_roughness_r, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float texture_scale = 0.35; // repeats per metre
uniform vec3 tint : source_color = vec3(0.92, 0.92, 0.9);
uniform float blend_sharpness = 4.0;
uniform vec3 moss_color : source_color = vec3(0.26, 0.31, 0.12);
uniform float moss_amount : hint_range(0.0, 1.0) = 0.45;

varying vec3 world_position;
varying vec3 world_normal;
varying float ground_height;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	ground_height = MODEL_MATRIX[3].y;
}

vec4 triplanar(sampler2D tex, vec3 position, vec3 weights) {
	return texture(tex, position.zy) * weights.x
		+ texture(tex, position.xz) * weights.y
		+ texture(tex, position.xy) * weights.z;
}

// The compressed OpenGL maps only store RG. Account for V increasing
// down the image before rotating the three projections into world space.
vec3 unpack_normal(vec4 texel) {
	vec2 xy = (texel.rg - 0.5) * vec2(2.0, -2.0);
	return vec3(xy, sqrt(max(1.0 - dot(xy, xy), 0.0)));
}

void fragment() {
	vec3 n = normalize(world_normal);
	vec3 weights = pow(abs(n), vec3(blend_sharpness));
	weights /= (weights.x + weights.y + weights.z);
	vec3 p = world_position * texture_scale;
	vec3 stone = triplanar(rock_albedo, p, weights).rgb;
	vec3 dx = dFdx(p);
	vec3 dy = dFdy(p);
	float detail = 1.0 - smoothstep(30.0, 84.0, length(world_position - CAMERA_POSITION_WORLD));
	vec3 normal_world = n;
	float roughness = 0.81;
	if (detail > 0.0) {
		float grain = textureGrad(rock_roughness, p.zy, dx.zy, dy.zy).r * weights.x
			+ textureGrad(rock_roughness, p.xz, dx.xz, dy.xz).r * weights.y
			+ textureGrad(rock_roughness, p.xy, dx.xy, dy.xy).r * weights.z;
		roughness = mix(roughness, grain, detail);
		vec3 nx = unpack_normal(textureGrad(rock_normal, p.zy, dx.zy, dy.zy));
		vec3 ny = unpack_normal(textureGrad(rock_normal, p.xz, dx.xz, dy.xz));
		vec3 nz = unpack_normal(textureGrad(rock_normal, p.xy, dx.xy, dy.xy));
		nx = vec3(nx.xy + n.zy, nx.z * n.x);
		ny = vec3(ny.xy + n.xz, ny.z * n.y);
		nz = vec3(nz.xy + n.xy, nz.z * n.z);
		vec3 relief = nx.zyx * weights.x + ny.xzy * weights.y + nz.xyz * weights.z;
		normal_world = normalize(mix(n, relief, detail));
	}

	// A single oblique projection gives each outcrop its own weathering.
	// The scan is in linear space: its green channel has a median of 0.14.
	vec2 site = p.xz + p.y * vec2(0.48, -0.72);
	float weathering = smoothstep(0.045, 0.27, texture(rock_albedo, site * 0.27).g);
	float joints = 1.0 - smoothstep(0.026, 0.145, stone.g);
	float above_ground = world_position.y - ground_height;
	float damp = 1.0 - smoothstep(-0.08, 0.38, above_ground + weathering * 0.18 - joints * 0.12);
	vec3 albedo = stone * tint * mix(vec3(0.86, 0.91, 0.98), vec3(1.09, 1.02, 0.94), weathering);
	albedo *= 1.0 - damp * (0.24 + joints * 0.21);
	roughness -= damp * (0.10 + joints * 0.13);

	// Pale lichen follows yellow-green islands in the scan. Deeper moss
	// takes hold on ledges and along the sheltered, damp foot of the rock.
	float lichen = smoothstep(0.045, 0.14, stone.g - stone.b);
	float shelter = mix(n.y, normal_world.y, 0.28) + damp * 0.28 + (weathering - 0.5) * 0.68;
	float moss = smoothstep(0.48, 0.94, shelter + 0.33 * lichen) * moss_amount;
	albedo += vec3(0.033, 0.046, 0.015) * lichen;
	albedo = mix(albedo, moss_color * (0.57 + weathering * 0.61 + lichen * 0.42), moss);
	roughness = mix(roughness, 0.95, moss);

	ALBEDO = albedo;
	ROUGHNESS = clamp(roughness, 0.4, 1.0);
	SPECULAR = 0.35;
	NORMAL = normalize((VIEW_MATRIX * vec4(normal_world, 0.0)).xyz);
}
