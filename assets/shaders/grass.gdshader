// Instanced grass patches (see GrassField / GrassMeshBuilder).
// INSTANCE_CUSTOM: r = dryness, g = random, b = rank (0..1), a = stalk/weed flags.
// UV.y: 0 at blade root, 1 at tip. UV2.x: signed half-width. TANGENT: blade side.
// COLOR: r = per-blade random, g = type (0 grass, 0.5 seed stalk, 1 weed leaf),
//        b = root distance from patch centre.
//
// Look: clumps (CPU-side noise per instance) vary height, hue and dryness; a few
// blades are dead straw; tips dry out; roots are dark (contact shadow / AO);
// rounded mesh normals bent toward up for soft, volumetric shading; backlight
// translucency; blades widen with distance and fade toward the terrain's far
// field colour so the meadow stays a continuous carpet.
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, diffuse_burley, specular_schlick_ggx, world_vertex_coords;
#include "res://assets/shaders/foliage_light.gdshaderinc"

uniform vec3 color_lush : source_color = vec3(0.23, 0.34, 0.145);
uniform vec3 color_dry : source_color = vec3(0.395, 0.365, 0.205);
uniform vec3 color_tip : source_color = vec3(0.58, 0.51, 0.31);
uniform vec3 color_straw : source_color = vec3(0.48, 0.44, 0.28);
uniform vec3 color_root : source_color = vec3(0.1, 0.12, 0.05);
uniform vec3 color_weed : source_color = vec3(0.18, 0.31, 0.09);
uniform vec3 color_seed : source_color = vec3(0.54, 0.435, 0.255);
// Matches the terrain's grass_field_color so distant grass melts into it.
uniform vec3 far_color : source_color = vec3(0.16, 0.25, 0.07);
uniform float tip_amount = 0.45;
uniform float dead_blade_fraction = 0.04;
uniform sampler2D macro_noise : filter_linear_mipmap, repeat_enable;

uniform vec2 wind_direction = vec2(0.8, 0.6);
uniform float wind_strength = 0.22;
uniform float wind_speed = 0.06;
uniform float wind_scale = 0.018;

uniform vec3 player_position = vec3(0.0, -1000.0, 0.0);
uniform float player_push_radius = 0.9;

// Must match GrassField.density_at().
uniform float density_falloff_start = 24.0;
uniform float far_density_fraction = 0.1;
uniform float density_falloff_end = 1e9;
uniform float fade_start = 84.0;
uniform float fade_end = 148.0;
// Blades widen with distance (sub-pixel blades would shimmer and thin out).
uniform float widen_start = 6.0;
uniform float widen_per_metre = 0.09;
uniform float widen_max = 3.0;

varying vec3 v_color;
varying float v_height;
varying float v_ao;
varying float v_far;
varying vec3 v_world_normal;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	vec3 camera_position = MAIN_CAM_INV_VIEW_MATRIX[3].xyz;
	float distance_to_camera = length(root.xz - camera_position.xz);
	float height = UV.y;
	float blade_type = COLOR.g;
	float blade_random = COLOR.r;
	float dryness = INSTANCE_CUSTOM.r;

	// Seed stalks and weed rosettes only appear in flagged patches (clustered
	// on the CPU by noise, see GrassField._clump_attributes()).
	float flags = INSTANCE_CUSTOM.a;
	float stalks_on = step(0.49, flags);
	float weeds_on = step(0.24, flags - stalks_on * 0.5);
	float type_visible = 1.0;
	float height_scale = 1.0;
	if (blade_type > 0.25 && blade_type < 0.75) {
		type_visible = stalks_on;
	} else if (blade_type > 0.75) {
		type_visible = weeds_on;
		// Weeds keep their size regardless of the clump's grass height.
		height_scale = length(MODEL_MATRIX[0].xyz) / max(length(MODEL_MATRIX[1].xyz), 0.01);
	}

	// Distance-based thinning (by instance rank) and final fade-out by shrinking.
	float thinning = max(0.01, min(density_falloff_end, fade_end) - density_falloff_start);
	float t = smoothstep(0.0, thinning, distance_to_camera - density_falloff_start);
	float density = mix(1.0, far_density_fraction, t);
	float rank = INSTANCE_CUSTOM.b;
	float visibility = 1.0 - smoothstep(density - 0.06, density, rank);
	visibility *= 1.0 - smoothstep(fade_start, fade_end, distance_to_camera);
	visibility *= type_visible;

	// All vertices of a faded clump or disabled blade already land at
	// the same root. Skip wind, the noise fetch, bending and lighting.
	if (visibility == 0.0) {
		VERTEX = root;
		v_color = vec3(0.0);
		v_height = 0.0;
		v_ao = 0.0;
		v_far = 0.0;
		v_world_normal = vec3(0.0, 1.0, 0.0);
	} else {
		vec3 offset = VERTEX - root;
		vec3 side = normalize(TANGENT);
		// Widen with distance so far blades still cover the ground.
		float widen = min(1.0 + max(distance_to_camera - widen_start, 0.0) * widen_per_metre, widen_max);
		float instance_scale = length(MODEL_MATRIX[0].xyz);
		offset += side * UV2.x * instance_scale * (widen - 1.0);
		// Clump height: scale the vertical, keep blade roots in place.
		offset.y *= height_scale;
		offset *= visibility;

		// Wind: large travelling gusts plus a faster per-instance flutter.
		vec2 wind_dir = normalize(wind_direction);
		float gust = texture(macro_noise, root.xz * wind_scale - wind_dir * TIME * wind_speed).r;
		gust = smoothstep(0.25, 0.85, gust);
		// A wave travels along the wind. Finer crosswind motion separates
		// neighbouring tips, fading before it can shimmer on distant triangles.
		float wave = sin(dot(root.xz, wind_dir) * 0.92 - TIME * 2.6 + INSTANCE_CUSTOM.g * 1.7);
		float flutter = sin(TIME * 4.3 + root.z * 0.6 + blade_random * 5.1);
		float breeze = gust * 0.88 + 0.18 + wave * (0.05 + gust * 0.25);
		float crosswind = flutter * (0.04 + gust * 0.14) * (1.0 - smoothstep(7.0, 23.0, distance_to_camera));
		vec2 drift = (wind_dir * breeze + vec2(-wind_dir.y, wind_dir.x) * crosswind) * wind_strength;
		vec3 wind_offset = vec3(drift.x, 0.0, drift.y);
		// Low weed leaves barely move; tall stalks swing more.
		wind_offset *= blade_type > 0.75 ? 0.15 : (blade_type > 0.25 ? 1.3 : 1.0 - UV2.y);

		// Push grass away from the player.
		vec2 away = root.xz - player_position.xz;
		float away_length = length(away);
		float push = (1.0 - smoothstep(player_push_radius * 0.3, player_push_radius, away_length)) * step(abs(root.y - player_position.y), 2.0);
		vec3 push_offset = vec3(away / max(away_length, 0.001), 0.0).xzy * 0.5 * push;
		push_offset.y = 0.0;

		float clump_scale = length(MODEL_MATRIX[1].xyz) * visibility * height_scale;
		vec3 horizontal = (wind_offset + push_offset) * height * height * clump_scale;
		vec3 displaced = offset + horizontal;
		// Lower the tip as it bends so the blade keeps roughly its length.
		float vertex_height = max(offset.y, 0.02);
		displaced.y -= min(dot(horizontal, horizontal) / (2.0 * vertex_height), vertex_height * 0.7);
		VERTEX = root + displaced;

		// Colour: clump dryness picks between lush and dry; per-instance and
		// per-blade brightness jitter.
		vec3 base = mix(color_lush, color_dry, dryness * 0.85);
		base *= mix(0.86, 1.08, INSTANCE_CUSTOM.g) * mix(0.84, 1.12, blade_random);
		// A few dead straw blades, more where it is dry.
		if (blade_type < 0.25 && fract(blade_random * 7.13) < dead_blade_fraction * (0.5 + dryness * 1.5)) {
			base = color_straw * mix(0.8, 1.1, blade_random);
		}
		if (blade_type > 0.75) {
			base = color_weed * mix(0.8, 1.15, blade_random) * mix(1.0, 1.2, dryness);
		}
		v_color = base;
		v_height = blade_type > 0.75 ? 0.5 + height * 0.5 : height;
		// Patch-centre blades and roots sit in each other's shade.
		v_ao = mix(0.5, 1.0, smoothstep(0.0, 0.6, v_height)) * mix(0.85, 1.0, COLOR.b);
		// Reuse the root-distance channel for bleached tips. Exposed
		// outer blades cure earlier than sheltered inner ones.
		COLOR.b = mix(dryness, COLOR.b, 0.32);
		v_far = smoothstep(18.0, fade_end * 0.85, distance_to_camera);
		// Rounded normals bent toward up: soft canopy-like shading, and fully up at
		// distance to match the terrain's lighting.
		vec3 bent_normal = NORMAL;
		bent_normal.y -= dot(NORMAL.xz, wind_offset.xz + push_offset.xz) * height;
		v_world_normal = normalize(mix(bent_normal, vec3(0.0, 1.0, 0.0), mix(0.56, 0.96, v_far)));
	}
}

void fragment() {
	bool is_stalk = COLOR.g > 0.25 && COLOR.g < 0.75;
	vec3 albedo = mix(color_root, v_color, smoothstep(0.0, 0.4, v_height));
	// Sun-bleached, drier tips.
	float tip = smoothstep(0.78 - COLOR.b * 0.36, 1.0, v_height) * tip_amount * (0.40 + COLOR.b);
	albedo = mix(albedo, color_tip * mix(0.8, 1.05, COLOR.r), tip * (COLOR.g > 0.75 ? 0.0 : 1.0));
	// Only resolve the blade fold and lighter margins at close range.
	float fold = abs(UV.x * 2.0 - 1.0);
	float detail = 1.0 - smoothstep(0.08, 0.52, 2.0 * fwidth(UV.x));
	float ridge = 1.0 - smoothstep(0.0, 0.24, fold);
	albedo *= 1.0 + detail * (0.16 * ridge + 0.12 * smoothstep(0.76, 1.0, fold) - 0.03);
	if (is_stalk) {
		vec3 grain = color_seed * mix(0.84, 1.25, COLOR.r) * (1.12 - 0.25 * fold);
		albedo = mix(albedo, grain, smoothstep(0.72, 0.84, v_height));
	}
	albedo = mix(albedo, far_color, v_far * 0.6);
	ALBEDO = albedo;
	// The central vein and rolled edges change the surface slope. Fade
	// these to the rounded blade normal before they become subpixel.
	float side = UV.x * 2.0 - 1.0;
	float roll = side * (0.24 + 0.46 * ridge) * detail;
	NORMAL = normalize(mat3(VIEW_MATRIX) * v_world_normal + TANGENT * roll);
	float wax = (is_stalk ? 0.06 : 0.21) * (1.0 - v_far) * (1.0 - 0.55 * COLOR.b);
	ROUGHNESS = mix(0.84, 0.62, detail * (1.0 - COLOR.b));
	SPECULAR = wax * smoothstep(0.0, 0.35, dot(NORMAL, VIEW));
	AO = v_ao;
	AO_LIGHT_AFFECT = 0.3;
	// Thin green tips transmit much more than dry seed heads or roots.
	float thin = (is_stalk ? 0.36 : 1.0) * (0.24 + 0.76 * v_height) * v_ao;
	leaf_scatter = mix(vec3(0.88, 1.0, 0.45), vec3(0.85, 0.72, 0.4), COLOR.b)
		* thin * (1.0 - v_far) * (1.0 - 0.24 * detail * ridge);
	leaf_response = vec2(0.23 * (1.0 - v_far), wax);
}
