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

// The atlas puts local water in UV.x. Its alpha channel carries unsigned
// distance from the shared trail centreline, saturated at lane_width.
uniform sampler2D ground_profiles : filter_linear_mipmap, repeat_disable;
uniform float lane_width = 0.0;
uniform sampler2D trail : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D trail_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D trail_arm : filter_linear_mipmap, repeat_enable;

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
uniform sampler2D caustics : filter_linear_mipmap, repeat_enable;
// Horizontal offset per metre of water, then daylight reaching the surface.
uniform vec3 bed_light = vec3(0.0);

// Texture repeats per metre.
uniform float grass_scale = 0.3;
uniform float dirt_scale = 0.25;
uniform float rock_scale = 0.21;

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

// The scans use OpenGL normals (+Y up the image), but our projections
// increase V down the image. Reconstruct Z from the two compressed channels.
vec3 unpack_normal(vec4 texel) {
	vec2 xy = (texel.rg - 0.5) * vec2(2.0, -2.0);
	return vec3(xy, sqrt(max(1.0 - dot(xy, xy), 0.0)));
}

float luminance(vec3 c) {
	return dot(c, vec3(0.299, 0.587, 0.114));
}

// Keep twigs and gravel at a consistent physical scale between patches.
// Bias the transition around bright features so they stay whole where the
// two projections meet. Both the grain and relief follow the same edges.
const mat2 TURN = mat2(vec2(0.39015, 0.92075), vec2(-0.92075, 0.39015));

vec2 second_projection(vec2 uv) {
	return TURN * uv * 0.81 + vec2(0.37, 0.71);
}

vec3 sample_top_color(sampler2D albedo_tex, vec2 uv, float blend, out float amount) {
	vec3 a = texture(albedo_tex, uv).rgb;
	vec3 b = texture(albedo_tex, second_projection(uv)).rgb;
	amount = smoothstep(0.06, 0.94, blend + clamp(luminance(b - a), -0.22, 0.22));
	return mix(a, b, amount);
}

// Only colour contributes to the height blend. Wait for the weights before
// sampling relief, but take both gradients before any divergent branches.
float sample_top_detail(sampler2D normal_tex, sampler2D rough_tex, vec2 uv, float amount,
		float detail, float distant_roughness, out vec3 tangent_normal) {
	vec2 dx = dFdx(uv);
	vec2 dy = dFdy(uv);
	tangent_normal = vec3(0.0, 0.0, 1.0);
	if (detail <= 0.0) {
		return distant_roughness;
	}
	vec3 normal_a = vec3(0.0);
	vec3 normal_b = vec3(0.0);
	float ra = 0.0;
	float rb = 0.0;
	if (amount < 1.0) {
		normal_a = unpack_normal(textureGrad(normal_tex, uv, dx, dy));
		ra = textureGrad(rough_tex, uv, dx, dy).r;
	}
	if (amount > 0.0) {
		vec2 uv_b = second_projection(uv);
		vec2 dx_b = TURN * dx * 0.81;
		vec2 dy_b = TURN * dy * 0.81;
		normal_b = unpack_normal(textureGrad(normal_tex, uv_b, dx_b, dy_b));
		normal_b.xy = normal_b.xy * TURN;
		rb = textureGrad(rough_tex, uv_b, dx_b, dy_b).r;
	}
	tangent_normal = normalize(mix(normal_a, normal_b, amount));
	return mix(distant_roughness, mix(ra, rb, amount), detail);
}

// Height-aware blend weight of layer B over layer A.
float height_blend(float height_a, float height_b, float weight_b, float sharpness) {
	float value = weight_b + (height_b - height_a) * 0.5;
	return smoothstep(0.5 - sharpness, 0.5 + sharpness, value);
}

void fragment() {
	vec3 geometry_normal = normalize(v_world_normal);
	vec2 world_xz = v_world_position.xz;
	float camera_distance = length(v_world_position - CAMERA_POSITION_WORLD);
	float detail = 1.0 - smoothstep(35.0, 110.0, camera_distance);

	float macro_large = texture(macro_noise, world_xz / 420.0).r;
	float macro_medium = texture(macro_noise, world_xz / 75.0 + vec2(0.31, 0.17)).r;
	float macro_small = texture(macro_noise, world_xz / 9.0 + vec2(0.63, 0.29)).r;
	float tiling_blend = smoothstep(0.3, 0.7, texture(macro_noise, world_xz / 23.0).r);

	float moisture = clamp(v_cover.r + (macro_medium - 0.5) * 0.5, 0.0, 1.0);
	// World sheet coordinates are independent of the quadtree. Roughen the
	// filtered edges with the same variation as the stands of grass.
	vec4 region = vec4(0.0, 0.0, 0.5, 0.0);
	if (lane_width > 0.0) {
		vec2 drift = (vec2(macro_medium, macro_small) - 0.5) * vec2(19.0, 8.0);
		region = texture(ground_profiles, (world_xz + drift) / 10000.0 + 0.5);
		moisture = clamp(moisture + (region.b - 0.5) * 0.78, 0.0, 1.0);
	}
	float slope = 1.0 - geometry_normal.y;
	float canopy = v_cover.b;

	// --- Grass ground ---
	vec2 grass_uv = world_xz * grass_scale;
	float grass_amount;
	vec3 grass = sample_top_color(grass_albedo, grass_uv, tiling_blend, grass_amount);
	vec3 grass_tint = mix(grass_tint_dry, grass_tint_lush, smoothstep(0.2, 0.8, moisture));
	// The leafy layer includes both fallen leaves and live ground cover.
	// Keep its warm hues on drier ground, with green cushions in damp hollows.
	// Break up moss at leaf scale with the existing leafy-grass texture.
	float leaf_green = grass.g - grass.r;
	float moss = smoothstep(0.26, 0.63, moisture + (macro_small - 0.5) * 0.68 + leaf_green);
	vec3 forest_tint = mix(duff_tint, moss_tint, moss);
	// Warm curled leaves protrude above the moss. Preserve leaf colour
	// and a slightly glossier cuticle on the raised parts of the scan.
	float litter = canopy * smoothstep(0.07, 0.20, -leaf_green);
	forest_tint = mix(forest_tint, vec3(0.62, 0.39, 0.18), litter);
	grass *= mix(grass_tint, forest_tint, canopy) * mix(0.85, 1.12, macro_large);

	// --- Dirt ---
	vec2 dirt_uv = world_xz * dirt_scale;
	float dirt_amount;
	vec3 dirt = sample_top_color(dirt_albedo, dirt_uv, 1.0 - tiling_blend, dirt_amount);
	// Water collects between raised stones in sheltered hollows. Keep
	// exposed chips pale, matte and crisp against the darker damp earth.
	float grit = smoothstep(0.095, 0.215, luminance(dirt));
	float damp = smoothstep(0.45, 0.9, moisture + canopy * 0.14 - slope + (macro_small - 0.5) * 0.43);
	float mud = damp * (1.0 - grit);
	dirt = mix(dirt, vec3(luminance(dirt)), 0.13 + 0.33 * grit) * dirt_tint;
	dirt *= mix(0.86, 1.13, macro_medium) * (1.0 - 0.18 * canopy) * (1.0 + grit * 0.15 - mud * 0.35);

	float dirt_mask = mix(v_cover.g, 1.0, canopy * (0.38 - 0.32 * moss));
	dirt_mask += smoothstep(erosion_slope_start, erosion_slope_end, slope) * 0.6;
	dirt_mask += (macro_small - 0.5) * 0.35 + (grit - 0.3) * 0.13 - litter * 0.14;
	float dry_scrub = 1.0 - smoothstep(0.0, 0.4, region.b);
	float peat = smoothstep(0.85, 1.0, region.b);
	dirt_mask += dry_scrub * 0.61 + peat * (0.15 + 0.47 * macro_medium);
	dirt_mask = max(dirt_mask, smoothstep(0.0, 0.62, region.g));
	float dirt_weight = height_blend(luminance(grass), luminance(dirt), clamp(dirt_mask, 0.0, 1.0), 0.12);

	// The shore uses the soil relief even on grass. Below the inner
	// sand line its weight is exactly one and hides all grass relief.
	float sea_height = v_world_position.y - sea_level;
	float lake_height = lane_width > 0.0 ? 2.0 - UV.x : v_cover.a * 4.0 - 2.0;
	bool bank_region = sea_height < ocean_sand.y || lake_height < lake_sand.y;
	bool lake = lake_height < sea_height;
	vec2 band = lake ? lake_sand : ocean_sand;
	bool grass_visible = dirt_weight < 1.0 && min(sea_height, lake_height) > band.x;
	bool dirt_visible = dirt_weight > 0.0 || bank_region;
	vec3 grass_tangent;
	vec3 dirt_tangent;
	float grass_rough = sample_top_detail(grass_normal, grass_roughness, grass_uv, grass_amount,
			grass_visible ? detail : 0.0, 0.69, grass_tangent);
	float dirt_rough = sample_top_detail(dirt_normal, dirt_roughness, dirt_uv, dirt_amount,
			dirt_visible ? detail : 0.0, 0.90, dirt_tangent);
	grass_rough += 0.13 * canopy * moss - 0.12 * litter;
	dirt_rough = mix(dirt_rough, 0.49, mud);

	vec3 albedo = mix(grass, dirt, dirt_weight);
	float roughness = mix(grass_rough, dirt_rough, dirt_weight);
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
	float water_depth = -min(sea_height, lake_height);
	vec2 surface_hit = world_xz + bed_light.xy * clamp(water_depth, 0.0, 2.0);
	vec2 hit_dx = dFdx(surface_hit);
	vec2 hit_dy = dFdy(surface_hit);
	float wet = 0.0;
	if (bank_region) {
		float h = min(sea_height, lake_height);
		float drift = (macro_small - 0.5) * 0.42 + (grit - 0.4) * 0.16;
		float bank = clamp((h - band.x) / (band.y - band.x), 0.0, 1.0);
		float shore = 1.0 - smoothstep(0.0, 1.0, bank + 3.0 * bank * (1.0 - bank) * drift);
		vec3 sand = lake ? vec3(0.28, 0.22, 0.14) : vec3(0.51, 0.40, 0.24);
		sand = mix(sand, vec3(0.29, 0.25, 0.19), macro_medium * 0.54);
		sand *= (0.72 + 0.73 * grit) * mix(0.79, 1.17, macro_small);
		// Coarser stone accumulates along broken strands on the bank.
		float wrack = smoothstep(0.34, 0.71, macro_small + (macro_medium - 0.5) * 0.34);
		float pebbles = wrack * grit * (lake ? 0.76 : 0.46);
		sand = mix(sand, dirt * vec3(1.32, 1.38, 1.46), pebbles);
		albedo = mix(albedo, sand, shore);
		roughness = mix(roughness, 0.72 + 0.2 * dirt_rough, shore);
		vec3 bed_normal = normalize(geometry_normal + vec3(dirt_tangent.x, 0.0, dirt_tangent.y)
				* ((lake ? 0.62 : 0.38) + pebbles * 0.41));
		world_normal = normalize(mix(world_normal, bed_normal, shore));

		// Wet sand extends past the waterline. The specular film recedes
		// below the lowest troughs, where the water itself reflects the sky.
		float wash = h + drift * 0.6 + grit * 0.06;
		wet = 1.0 - smoothstep(0.03, band.x, wash);
	}

	// --- Rock on steep slopes (triplanar) ---
	float rock_weight = smoothstep(rock_slope_start, rock_slope_end, slope + (macro_small - 0.5) * 0.08);
	vec3 dx = dFdx(v_world_position) * rock_scale;
	vec3 dy = dFdy(v_world_position) * rock_scale;
	if (rock_weight > 0.001) {
		vec3 w = geometry_normal * geometry_normal;
		w *= w;
		w /= w.x + w.y + w.z;
		vec3 p = v_world_position * rock_scale;
		vec3 stone = textureGrad(rock_albedo, p.zy, dx.zy, dy.zy).rgb * w.x
			+ textureGrad(rock_albedo, p.xz, dx.xz, dy.xz).rgb * w.y
			+ textureGrad(rock_albedo, p.xy, dx.xy, dy.xy).rgb * w.z;
		// Tilted strata run continuously through neighbouring chunks.
		// The weathered seams hold moisture and break along scanned fissures.
		float joints = 1.0 - smoothstep(0.026, 0.145, luminance(stone));
		float bed = dot(v_world_position, vec3(0.034, 0.34, -0.059)) + macro_medium * 0.77;
		bed += macro_small * 0.23 + joints * 0.038;
		float seam = 1.0 - smoothstep(0.018, 0.095, abs(fract(bed) - 0.5));
		seam *= detail * (0.23 + 0.77 * joints);
		vec3 rock_color = stone * rock_tint * mix(0.85, 1.10, macro_medium);
		rock_color *= mix(vec3(0.87, 0.95, 1.04), vec3(1.12, 1.01, 0.90), macro_large);
		rock_color *= 1.0 - seam * 0.42 - damp * joints * 0.21;
		float rock_mask = height_blend(luminance(albedo), luminance(rock_color), rock_weight, 0.1);
		float rock_rough = 0.81;
		vec3 rock_normal_world = geometry_normal;
		if (detail > 0.0 && rock_mask > 0.0) {
			float rough = textureGrad(rock_roughness, p.zy, dx.zy, dy.zy).r * w.x
				+ textureGrad(rock_roughness, p.xz, dx.xz, dy.xz).r * w.y
				+ textureGrad(rock_roughness, p.xy, dx.xy, dy.xy).r * w.z;
			rock_rough = mix(rock_rough, rough, detail);
			vec3 nx = unpack_normal(textureGrad(rock_normal, p.zy, dx.zy, dy.zy));
			vec3 ny = unpack_normal(textureGrad(rock_normal, p.xz, dx.xz, dy.xz));
			vec3 nz = unpack_normal(textureGrad(rock_normal, p.xy, dx.xy, dy.xy));
			nx = vec3(nx.xy + geometry_normal.zy, nx.z * geometry_normal.x);
			ny = vec3(ny.xy + geometry_normal.xz, ny.z * geometry_normal.y);
			nz = vec3(nz.xy + geometry_normal.xy, nz.z * geometry_normal.z);
			rock_normal_world = normalize(nx.zyx * w.x + ny.xzy * w.y + nz.xyz * w.z);
		}
		rock_rough -= damp * (seam * 0.16 + joints * 0.13);
		albedo = mix(albedo, rock_color, rock_mask);
		roughness = mix(roughness, rock_rough, rock_mask);
		world_normal = normalize(mix(world_normal, rock_normal_world, rock_mask));
	}

	// Local soil horizons continue beneath the wheel ruts. Exposed heath
	// bleaches towards straw while the bog pools darken to saturated peat.
	float pack = 0.0;
	if (lane_width > 0.0) {
		float exposure = smoothstep(0.42, 2.1, sea_height);
		float drained = dry_scrub * exposure;
		vec3 straw = vec3(1.30, 0.93, 0.62) * luminance(albedo);
		albedo = mix(albedo, straw, drained * (0.72 + 0.27 * macro_medium));
		float wet_moss = smoothstep(0.55, 0.78, region.b) * exposure;
		albedo *= mix(vec3(1.0), vec3(0.76, 1.06, 0.89), wet_moss * moss);
		float bog = peat * exposure * smoothstep(0.26, 0.77, macro_medium + 0.29 * (1.0 - grit) - slope);
		albedo *= 1.0 - 0.57 * bog;
		roughness = mix(roughness, 0.37 + 0.33 * grit, bog);

		// Loose pyroclastic gravel runs down to black volcanic beaches.
		// In the mountains exposed scree grades into wind-packed snow.
		float ash = smoothstep(0.06, 0.6, region.g) * smoothstep(-1.4, 0.3, sea_height);
		float ice = smoothstep(0.8, 0.98, region.r);
		float upland = smoothstep(0.55, 0.74, region.r);
		float line = mix(165.0, 184.0, upland);
		float height = sea_height + 53.0 * (macro_medium - 0.5) + 19.0 * (macro_small - 0.5);
		float mountain = smoothstep(0.05, 0.48, region.r) * exposure;
		float ridge = smoothstep(line - 75.0, line - 6.0, height + slope * 89.0);
		float scree = mountain * max(ridge, max(ice, upland * 0.66));
		if (ash + scree > 0.001) {
			// The same glacial till as Frostfall, with higher abrasion on
			// ridges and softer, windblown deposits in low places.
			vec2 uv = world_xz * 0.38;
			vec2 gx = dx.xz * (0.38 / rock_scale);
			vec2 gy = dy.xz * (0.38 / rock_scale);
			vec3 stones = textureGrad(trail, uv, gx, gy).rgb;
			float chips = luminance(stones);
			float bars = smoothstep(0.28, 0.77, macro_small + 0.9 * (chips - 0.17));
			float grey = mix(luminance(albedo), chips, 0.35 + 0.45 * bars);
			vec3 talus = grey * mix(vec3(0.51, 0.61, 0.74), vec3(0.98, 0.91, 0.84), macro_large);
			vec3 scoria = grey * mix(vec3(0.21, 0.24, 0.29), vec3(0.64, 0.31, 0.17),
					smoothstep(0.64, 1.0, region.g) * bars);
			albedo = mix(albedo, talus, scree);
			albedo = mix(albedo, scoria, ash);
			if (detail > 0.0) {
				vec3 n = unpack_normal(textureGrad(trail_normal, uv, gx, gy));
				vec3 relief = normalize(geometry_normal + vec3(n.x, 0.0, n.y));
				world_normal = normalize(mix(world_normal, relief, max(scree, ash) * (0.38 + 0.55 * bars)));
			}
			float flakes = smoothstep(line - 4.0, line + 39.0, height - 46.0 * slope - 14.0 * chips);
			float crust = smoothstep(0.20, 0.58, 0.52 * macro_medium + 0.44 * macro_small
					+ 0.15 * grit - 0.36 * chips);
			pack = mountain * mix(flakes, 0.36 + 0.64 * crust, ice) * smoothstep(0.56, 0.92, geometry_normal.y);
			float glaze = ice * (1.0 - crust);
			vec3 firn = mix(vec3(0.69, 0.80, 0.89), vec3(0.11, 0.36, 0.52), glaze);
			albedo = mix(albedo, firn * (0.81 + 0.23 * macro_small + 0.085 * grit), pack);
			roughness = mix(roughness, 0.79 - 0.48 * glaze, pack);
			world_normal = normalize(mix(world_normal, geometry_normal, 0.79 * pack));
		}
	}

	// The same compacted gravel as Highroad, in the terrain surface itself.
	// Axle tracks collect water below the crown. Let the verges close over
	// them where the coarse terrain no longer resolves individual ruts.
	vec2 trail_uv = world_xz * 0.5;
	vec2 trail_dx = dFdx(trail_uv);
	vec2 trail_dy = dFdy(trail_uv);
	if (lane_width > 0.0 && v_cover.a < 0.76 && camera_distance < 420.0) {
		float side = lane_width * v_cover.a;
		float wander = (macro_small - 0.5) * 0.31;
		float rut = abs(side - 0.96 + wander);
		float wheel = (1.0 - smoothstep(0.042, 0.22, rut)) * detail;
		float hardpan = 1.0 - smoothstep(0.12, 0.79, rut + 0.09 * (grit - 0.5));
		float verge = 0.5 * lane_width - side + 2.0 * wander + (grit - 0.45) * 0.22;
		float cover = smoothstep(-0.39, 0.42, verge) * (1.0 - smoothstep(220.0, 420.0, camera_distance));
		vec3 gravel = textureGrad(trail, trail_uv, trail_dx, trail_dy).rgb;
		vec2 arm = textureGrad(trail_arm, trail_uv, trail_dx, trail_dy).rg;
		float compact = smoothstep(0.13, 0.88, hardpan * 0.57 + macro_small * 0.62 + gravel.g - dirt.g);
		float damp_rut = damp * (0.24 + 0.76 * wheel);
		vec3 clay = mix(dirt * vec3(1.54, 1.51, 1.42), gravel * (0.62 + 0.38 * arm.r), compact);
		clay *= (0.76 + 0.45 * macro_medium) * (1.0 - 0.43 * damp_rut - 0.13 * wheel);
		// Passing feet and wheels expose gravel through the drifts.
		float frost = pack * (0.24 + 0.39 * macro_small) * (1.0 - hardpan * 0.86);
		clay = mix(clay, vec3(0.60, 0.73, 0.84), frost);
		clay = mix(clay, vec3(luminance(clay)) * vec3(0.75, 0.70, 0.65), region.g * 0.85);
		albedo = mix(albedo, clay, cover);
		roughness = mix(roughness, mix(0.89, arm.g, compact) - 0.4 * damp_rut, cover);
		if (detail > 0.0) {
			vec3 n = unpack_normal(textureGrad(trail_normal, trail_uv, trail_dx, trail_dy));
			vec3 bed = normalize(geometry_normal + vec3(n.x, 0.0, n.y) * (0.82 - 0.43 * wheel));
			world_normal = normalize(mix(world_normal, bed, cover));
		}
	}

	// Wisteria petals catch in damp hollows and on the sheltered verges.
	// Random centres, orientation and folds belong to world-space cells.
	if (region.a > 0.01 && camera_distance < 14.0) {
		vec2 cell = world_xz * 6.5;
		vec3 hash = fract(floor(cell).xyx * vec3(0.1031, 0.11369, 0.13787));
		hash += dot(hash, hash.yzx + 19.19);
		vec3 seeds = fract((hash.xxy + hash.yzz) * hash.zyx);
		vec2 p = fract(cell) - 0.5 - (seeds.xy - 0.5) * 0.54;
		vec2 axis = normalize(seeds.yz - vec2(0.501, 0.5));
		vec2 q = vec2(dot(p, axis), dot(p, vec2(axis.y, -axis.x)));
		q.y *= 1.6 + q.x * 3.0;
		float bloom = 1.0 - smoothstep(0.13, 0.18, length(q));
		bloom *= smoothstep(0.53, 0.64, macro_small + 0.32 * (seeds.z - 0.5));
		bloom *= region.a * (1.0 - smoothstep(6.0, 14.0, camera_distance)) * smoothstep(0.6, 1.7, sea_height);
		vec3 petal = mix(vec3(0.24, 0.076, 0.30), vec3(0.62, 0.37, 0.70), seeds.x);
		albedo = mix(albedo, petal * (0.67 + 2.9 * abs(q.y)), bloom);
		roughness = mix(roughness, 0.54, bloom);
	}

	// Rock faces darken at the same waterline as the beach.
	if (wet > 0.0) {
		float film = wet * (1.0 - smoothstep(0.08, 0.65, water_depth));
		albedo *= mix(vec3(1.0), vec3(0.45, 0.50, 0.55), wet);
		roughness = mix(roughness, 0.18 + 0.17 * grit, film * 0.93);
		world_normal = normalize(mix(world_normal, geometry_normal, film * 0.35));

		// Focus the light on the actual bed, so it stays put as the camera moves.
		// The two wave trains shear each other and dissolve into deeper water.
		float focus = bed_light.z * smoothstep(0.02, 0.28, water_depth)
				* (1.0 - smoothstep(0.65, 1.92, water_depth))
				* (1.0 - smoothstep(18.0, 44.0, camera_distance));
		if (focus > 0.001) {
			vec4 wave = textureGrad(caustics, surface_hit * 0.039 + TIME * vec2(-0.008, 0.003),
					hit_dx * 0.039, hit_dy * 0.039);
			vec2 bend = (wave.rg - 0.5) * 0.012;
			float cross_wave = textureGrad(caustics, surface_hit.yx * 0.053 + bend + TIME * vec2(0.004, -0.006),
					hit_dx.yx * 0.053, hit_dy.yx * 0.053).a;
			vec3 incident = normalize(vec3(bed_light.x, 1.0, bed_light.y));
			float lace = smoothstep(0.52, 1.92, wave.a + cross_wave);
			albedo *= 1.0 + focus * max(dot(geometry_normal, incident), 0.0) * (lace * 0.95 - 0.12);
		}
	}

	// Fade normal detail with distance to avoid shimmer.
	float detail_strength = normal_strength * detail;
	world_normal = normalize(mix(geometry_normal, world_normal, detail_strength));

	ALBEDO = albedo;
	ROUGHNESS = clamp(roughness, mix(0.35, 0.18, wet), 1.0);
	SPECULAR = 0.35;
	NORMAL = normalize((VIEW_MATRIX * vec4(world_normal, 0.0)).xyz);
}
