// Meadow and forest floor with triplanar rock on slopes.
// Vertex COLOR carries WorldGen data baked by TerrainMesher:
//   r = moisture (0 dry .. 1 lush), g = bare dirt, b = canopy (TerrainSurface),
//   a = distance above still lake water in [-2, 2] m, 1 outside basins.
// Tiling is broken up by sampling every layer at two rotated scales blended by
// a macro noise, plus large-scale brightness/hue variation. Beyond the grass
// blade range the ground is tinted toward the grass blade colour so the
// transition from real grass to terrain is not visible.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D grass_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_roughness : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_roughness : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_roughness : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
// Seamless tiling value noise used for macro variation and blend break-up.
uniform sampler2D macro_noise : filter_linear_mipmap, repeat_enable;

// Texture repeats per metre.
uniform float grass_scale = 0.3;
uniform float dirt_scale = 0.25;
uniform float rock_scale = 0.12;

uniform vec3 grass_tint_lush : source_color = vec3(0.55, 0.85, 0.3);
uniform vec3 grass_tint_dry : source_color = vec3(0.8, 0.85, 0.45);
uniform vec3 dirt_tint : source_color = vec3(0.78, 0.74, 0.64);
uniform vec3 moss_tint : source_color = vec3(0.49, 0.73, 0.36);
uniform vec3 duff_tint : source_color = vec3(0.65, 0.55, 0.38);
uniform vec3 rock_tint : source_color = vec3(0.85, 0.85, 0.82);
// Average colour of the grass blades; distant grassy ground fades to it.
uniform vec3 grass_field_color : source_color = vec3(0.16, 0.25, 0.07);
uniform float grass_field_start = 20.0;
uniform float grass_field_end = 110.0;
uniform float grass_field_strength = 0.75;

// Slope expressed as 1 - normal.y.
uniform float rock_slope_start = 0.16;
uniform float rock_slope_end = 0.26;
uniform float erosion_slope_start = 0.07;
uniform float erosion_slope_end = 0.17;
uniform float normal_strength = 1.0;

// TerrainStreamer sets these from the same rules used to place grass.
uniform float sea_level = -32.0;
uniform vec2 ocean_sand = vec2(0.45, 1.30);
uniform vec2 lake_sand = vec2(0.25, 0.85);

varying vec3 v_world_position;
varying vec3 v_world_normal;
varying vec4 v_cover;

void vertex() {
	v_world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_cover = COLOR;
}

vec3 unpack_normal(vec4 texel) {
	vec2 xy = texel.rg * 2.0 - 1.0;
	return vec3(xy, sqrt(max(1.0 - dot(xy, xy), 0.0)));
}

vec2 rotate2(vec2 v, float angle) {
	float c = cos(angle);
	float s = sin(angle);
	return vec2(c * v.x - s * v.y, s * v.x + c * v.y);
}

// Samples a top-projected layer at two scales/rotations and blends them.
// Returns albedo in .rgb and roughness in .a; tangent normal through out param.
vec4 sample_top_layer(sampler2D albedo_tex, sampler2D normal_tex, sampler2D rough_tex,
		vec2 world_xz, float scale, float blend, out vec3 tangent_normal) {
	const float angle = 1.17;
	vec2 uv_a = world_xz * scale;
	vec2 uv_b = rotate2(world_xz * scale * 0.43, angle) + vec2(0.37, 0.71);
	vec3 albedo = mix(texture(albedo_tex, uv_a).rgb, texture(albedo_tex, uv_b).rgb, blend);
	float rough = mix(texture(rough_tex, uv_a).r, texture(rough_tex, uv_b).r, blend);
	vec3 normal_a = unpack_normal(texture(normal_tex, uv_a));
	vec3 normal_b = unpack_normal(texture(normal_tex, uv_b));
	normal_b.xy = rotate2(normal_b.xy, -angle);
	tangent_normal = normalize(mix(normal_a, normal_b, blend));
	return vec4(albedo, rough);
}

// Height-aware blend weight of layer B over layer A.
float height_blend(float height_a, float height_b, float weight_b, float sharpness) {
	float value = weight_b + (height_b - height_a) * 0.5;
	return smoothstep(0.5 - sharpness, 0.5 + sharpness, value);
}

float luminance(vec3 c) {
	return dot(c, vec3(0.299, 0.587, 0.114));
}

void fragment() {
	vec3 geometry_normal = normalize(v_world_normal);
	vec2 world_xz = v_world_position.xz;
	float camera_distance = length(v_world_position - CAMERA_POSITION_WORLD);

	float macro_large = texture(macro_noise, world_xz / 420.0).r;
	float macro_medium = texture(macro_noise, world_xz / 75.0 + vec2(0.31, 0.17)).r;
	float macro_small = texture(macro_noise, world_xz / 9.0 + vec2(0.63, 0.29)).r;
	float tiling_blend = smoothstep(0.3, 0.7, texture(macro_noise, world_xz / 23.0).r);

	float moisture = clamp(v_cover.r + (macro_medium - 0.5) * 0.5, 0.0, 1.0);
	float slope = 1.0 - geometry_normal.y;
	float canopy = v_cover.b;

	// --- Grass ground ---
	vec3 grass_tangent;
	vec4 grass = sample_top_layer(grass_albedo, grass_normal, grass_roughness, world_xz, grass_scale, tiling_blend, grass_tangent);
	vec3 grass_tint = mix(grass_tint_dry, grass_tint_lush, smoothstep(0.2, 0.8, moisture));
	// The leafy layer includes both fallen leaves and live ground cover.
	// Keep its warm hues on drier ground, with green cushions in damp hollows.
	// Break up moss at leaf scale with the existing leafy-grass texture.
	float leaf_green = grass.g - grass.r;
	float moss = smoothstep(0.26, 0.63, moisture + (macro_small - 0.5) * 0.68 + leaf_green);
	vec3 forest_tint = mix(duff_tint, moss_tint, moss);
	grass.rgb *= mix(grass_tint, forest_tint, canopy) * mix(0.85, 1.12, macro_large);

	// --- Dirt ---
	vec3 dirt_tangent;
	vec4 dirt = sample_top_layer(dirt_albedo, dirt_normal, dirt_roughness, world_xz, dirt_scale, tiling_blend, dirt_tangent);
	dirt.rgb = mix(dirt.rgb, vec3(luminance(dirt.rgb)), 0.3) * dirt_tint * mix(0.9, 1.1, macro_medium);
	dirt.rgb *= 1.0 - 0.25 * canopy;

	float dirt_mask = mix(v_cover.g, 1.0, canopy * (0.38 - 0.32 * moss));
	dirt_mask += smoothstep(erosion_slope_start, erosion_slope_end, slope) * 0.6;
	dirt_mask += (macro_small - 0.5) * 0.35;
	float dirt_weight = height_blend(luminance(grass.rgb), luminance(dirt.rgb), clamp(dirt_mask, 0.0, 1.0), 0.12);

	vec3 albedo = mix(grass.rgb, dirt.rgb, dirt_weight);
	float roughness = mix(grass.a, dirt.a, dirt_weight);
	vec3 tangent_top = normalize(mix(grass_tangent, dirt_tangent, dirt_weight));
	// Top projection (u = +x, v = +z): UDN blend into world space.
	vec3 world_normal = normalize(vec3(tangent_top.x + geometry_normal.x, geometry_normal.y * tangent_top.z, tangent_top.y + geometry_normal.z));

	// Distant grassy ground takes on the grass blade colour.
	float grass_presence = (1.0 - canopy) * (1.0 - dirt_weight) * (1.0 - smoothstep(erosion_slope_start, erosion_slope_end, slope));
	float field_fade = smoothstep(grass_field_start, grass_field_end, camera_distance) * grass_field_strength;
	vec3 field_color = grass_field_color * mix(grass_tint_dry, grass_tint_lush, moisture) / grass_tint_lush;
	field_color *= mix(0.8, 1.15, macro_large) * mix(0.9, 1.08, macro_medium);
	albedo = mix(albedo, field_color, field_fade * grass_presence);
	roughness = mix(roughness, 0.9, field_fade * grass_presence);

	// --- Shore sediment ---
	// Reuse the scanned soil's grain, pebbles and normals without additional
	// texture reads. Dry beaches have broad pale sand bars. On the sheltered
	// lake banks the material grades from silt to small stones.
	float sea_height = v_world_position.y - sea_level;
	float lake_height = v_cover.a * 4.0 - 2.0;
	float wet = 0.0;
	if (sea_height < ocean_sand.y || lake_height < lake_sand.y) {
		bool lake = lake_height < sea_height;
		vec2 band = lake ? lake_sand : ocean_sand;
		float h = min(sea_height, lake_height);
		float gravel = smoothstep(0.03, 0.18, luminance(dirt.rgb));
		float drift = (macro_small - 0.5) * 0.42 + (gravel - 0.4) * 0.16;
		float bank = clamp((h - band.x) / (band.y - band.x), 0.0, 1.0);
		float shore = 1.0 - smoothstep(0.0, 1.0, bank + 3.0 * bank * (1.0 - bank) * drift);
		vec3 sand = lake ? vec3(0.28, 0.22, 0.14) : vec3(0.51, 0.40, 0.24);
		sand = mix(sand, vec3(0.29, 0.25, 0.19), macro_medium * 0.54);
		sand *= (0.72 + 0.73 * gravel) * mix(0.79, 1.17, macro_small);
		albedo = mix(albedo, sand, shore);
		roughness = mix(roughness, 0.72 + 0.2 * dirt.a, shore);
		vec3 bed_normal = normalize(geometry_normal + vec3(dirt_tangent.x, 0.0, dirt_tangent.y)
				* (lake ? 0.62 : 0.38));
		world_normal = normalize(mix(world_normal, bed_normal, shore));

		// Wet sand extends past the waterline. The specular film recedes
		// below the lowest troughs, where the water itself reflects the sky.
		float wash = h + drift * 0.6;
		wet = 1.0 - smoothstep(0.03, band.x, wash);
	}

	// --- Rock on steep slopes (triplanar) ---
	float rock_weight = smoothstep(rock_slope_start, rock_slope_end, slope + (macro_small - 0.5) * 0.08);
	if (rock_weight > 0.001) {
		vec3 blend_weights = pow(abs(geometry_normal), vec3(4.0));
		blend_weights /= (blend_weights.x + blend_weights.y + blend_weights.z);
		vec3 rock_position = v_world_position * rock_scale;
		vec2 uv_x = rock_position.zy;
		vec2 uv_y = rock_position.xz;
		vec2 uv_z = rock_position.xy;
		vec3 rock_color = texture(rock_albedo, uv_x).rgb * blend_weights.x
			+ texture(rock_albedo, uv_y).rgb * blend_weights.y
			+ texture(rock_albedo, uv_z).rgb * blend_weights.z;
		float rock_rough = texture(rock_roughness, uv_x).r * blend_weights.x
			+ texture(rock_roughness, uv_y).r * blend_weights.y
			+ texture(rock_roughness, uv_z).r * blend_weights.z;
		vec3 normal_x = unpack_normal(texture(rock_normal, uv_x));
		vec3 normal_y = unpack_normal(texture(rock_normal, uv_y));
		vec3 normal_z = unpack_normal(texture(rock_normal, uv_z));
		normal_x = vec3(normal_x.xy + geometry_normal.zy, abs(normal_x.z) * geometry_normal.x);
		normal_y = vec3(normal_y.xy + geometry_normal.xz, abs(normal_y.z) * geometry_normal.y);
		normal_z = vec3(normal_z.xy + geometry_normal.xy, abs(normal_z.z) * geometry_normal.z);
		vec3 rock_normal_world = normalize(normal_x.zyx * blend_weights.x + normal_y.xzy * blend_weights.y + normal_z.xyz * blend_weights.z);
		rock_color *= rock_tint * mix(0.85, 1.1, macro_medium);

		float rock_mask = height_blend(luminance(albedo), luminance(rock_color), rock_weight, 0.1);
		albedo = mix(albedo, rock_color, rock_mask);
		roughness = mix(roughness, rock_rough, rock_mask);
		world_normal = normalize(mix(world_normal, rock_normal_world, rock_mask));
	}

	// Rock faces darken at the same waterline as the beach.
	if (wet > 0.0) {
		float film = wet * smoothstep(-0.65, -0.08, min(sea_height, lake_height));
		albedo *= mix(vec3(1.0), vec3(0.45, 0.50, 0.55), wet);
		roughness = mix(roughness, 0.28, film * 0.88);
		world_normal = normalize(mix(world_normal, geometry_normal, film * 0.35));
	}

	// Fade normal detail with distance to avoid shimmer.
	float detail_strength = normal_strength * (1.0 - smoothstep(60.0, 250.0, camera_distance) * 0.7);
	world_normal = normalize(mix(geometry_normal, world_normal, detail_strength));

	ALBEDO = albedo;
	ROUGHNESS = clamp(roughness, 0.35, 1.0);
	SPECULAR = 0.35;
	NORMAL = normalize((VIEW_MATRIX * vec4(world_normal, 0.0)).xyz);
}
