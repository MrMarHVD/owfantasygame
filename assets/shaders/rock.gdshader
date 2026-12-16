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
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	ground_height = MODEL_MATRIX[3].y;
}

vec4 triplanar(sampler2D tex, vec3 position, vec3 weights) {
	return texture(tex, position.zy) * weights.x
		+ texture(tex, position.xz) * weights.y
		+ texture(tex, position.xy) * weights.z;
}

// Whiteout-blended triplanar normal mapping, returned in world space.
vec3 triplanar_normal(vec3 position, vec3 weights, vec3 n) {
	vec3 tangent_x = texture(rock_normal, position.zy).rgb * 2.0 - 1.0;
	vec3 tangent_y = texture(rock_normal, position.xz).rgb * 2.0 - 1.0;
	vec3 tangent_z = texture(rock_normal, position.xy).rgb * 2.0 - 1.0;
	tangent_x = vec3(tangent_x.xy + n.zy, abs(tangent_x.z) * n.x);
	tangent_y = vec3(tangent_y.xy + n.xz, abs(tangent_y.z) * n.y);
	tangent_z = vec3(tangent_z.xy + n.xy, abs(tangent_z.z) * n.z);
	return normalize(tangent_x.zyx * weights.x + tangent_y.xzy * weights.y + tangent_z.xyz * weights.z);
}

void fragment() {
	vec3 weights = pow(abs(world_normal), vec3(blend_sharpness));
	weights /= (weights.x + weights.y + weights.z);
	vec3 position = world_position * texture_scale;

	vec3 albedo = triplanar(rock_albedo, position, weights).rgb * tint;
	float roughness = triplanar(rock_roughness, position, weights).r;
	vec3 normal_world = triplanar_normal(position, weights, world_normal);

	// Moss cap: upward faces, broken up by a low-frequency texture lookup.
	float breakup = triplanar(rock_albedo, position * 0.17, weights).g;
	float moss = smoothstep(0.45, 0.85, normal_world.y + (breakup - 0.5) * 0.6) * moss_amount;
	albedo = mix(albedo, moss_color * (0.75 + breakup * 0.5), moss);
	roughness = mix(roughness, 0.95, moss);
	// Damp, darker band just above the soil line.
	float above_ground = world_position.y - ground_height;
	albedo *= mix(0.7, 1.0, smoothstep(-0.1, 0.35, above_ground));

	ALBEDO = albedo;
	ROUGHNESS = clamp(roughness, 0.4, 1.0);
	SPECULAR = 0.35;
	NORMAL = normalize((VIEW_MATRIX * vec4(normal_world, 0.0)).xyz);
}
