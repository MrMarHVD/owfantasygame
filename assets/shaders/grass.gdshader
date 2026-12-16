// Instanced grass clumps (see GrassField / GrassMeshBuilder).
// INSTANCE_CUSTOM: r = moisture, g = random, b = rank (0..1), a = dirt amount.
// UV.y: 0 at blade root, 1 at tip. COLOR.r: per-blade random.
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, diffuse_burley, specular_schlick_ggx, world_vertex_coords;

uniform vec3 color_lush : source_color = vec3(0.14, 0.3, 0.05);
uniform vec3 color_dry : source_color = vec3(0.3, 0.33, 0.12);
uniform vec3 color_tip : source_color = vec3(0.45, 0.5, 0.22);
uniform vec3 color_root : source_color = vec3(0.07, 0.1, 0.03);
uniform float tip_amount = 0.35;
uniform sampler2D macro_noise : filter_linear_mipmap, repeat_enable;

uniform vec2 wind_direction = vec2(0.8, 0.6);
uniform float wind_strength = 0.22;
uniform float wind_speed = 0.06;
uniform float wind_scale = 0.018;

uniform vec3 player_position = vec3(0.0, -1000.0, 0.0);
uniform float player_push_radius = 0.9;

// Must match GrassField.density_at().
uniform float density_falloff_start = 14.0;
uniform float far_density_fraction = 0.18;
uniform float fade_start = 55.0;
uniform float fade_end = 74.0;

varying vec3 v_color;
varying float v_height;
varying vec3 v_world_normal;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	vec3 camera_position = INV_VIEW_MATRIX[3].xyz;
	float distance_to_camera = length(root.xz - camera_position.xz);
	float height = UV.y;

	// Distance-based thinning (by instance rank) and final fade-out by shrinking.
	float t = clamp((distance_to_camera - density_falloff_start) / (fade_end - density_falloff_start), 0.0, 1.0);
	float density = mix(1.0, far_density_fraction, sqrt(t));
	float rank = INSTANCE_CUSTOM.b;
	float visibility = 1.0 - smoothstep(density - 0.06, density, rank);
	visibility *= 1.0 - smoothstep(fade_start, fade_end, distance_to_camera);
	vec3 offset = (VERTEX - root) * visibility;

	// Wind: large travelling gusts plus a faster per-instance flutter.
	vec2 wind_dir = normalize(wind_direction);
	float gust = texture(macro_noise, root.xz * wind_scale - wind_dir * TIME * wind_speed).r;
	gust = smoothstep(0.25, 0.85, gust);
	float flutter = sin(TIME * 2.6 + INSTANCE_CUSTOM.g * 6.2831 + root.x * 0.35) * 0.25 + sin(TIME * 4.3 + root.z * 0.6) * 0.1;
	float bend = (gust * 1.2 + 0.25 + flutter * (0.4 + gust)) * wind_strength;
	vec3 wind_offset = vec3(wind_dir.x, 0.0, wind_dir.y) * bend;

	// Push grass away from the player.
	vec2 away = root.xz - player_position.xz;
	float away_length = length(away);
	float push = (1.0 - smoothstep(player_push_radius * 0.3, player_push_radius, away_length)) * step(abs(root.y - player_position.y), 2.0);
	vec3 push_offset = vec3(away / max(away_length, 0.001), 0.0).xzy * 0.5 * push;
	push_offset.y = 0.0;

	float clump_scale = length(MODEL_MATRIX[1].xyz) * visibility;
	vec3 horizontal = (wind_offset + push_offset) * height * height * clump_scale;
	vec3 displaced = offset + horizontal;
	// Lower the tip as it bends so the blade keeps roughly its length.
	float vertex_height = max(offset.y, 0.02);
	displaced.y -= min(dot(horizontal, horizontal) / (2.0 * vertex_height), vertex_height * 0.7);
	VERTEX = root + displaced;

	float moisture = clamp(INSTANCE_CUSTOM.r + (texture(macro_noise, root.xz / 75.0 + vec2(0.31, 0.17)).r - 0.5) * 0.5, 0.0, 1.0);
	vec3 base = mix(color_dry, color_lush, smoothstep(0.2, 0.8, moisture));
	base *= mix(0.8, 1.15, texture(macro_noise, root.xz / 420.0).r);
	base *= mix(0.82, 1.12, INSTANCE_CUSTOM.g) * mix(0.9, 1.08, COLOR.r);
	base = mix(base, color_dry, INSTANCE_CUSTOM.a * 0.5);
	v_color = base;
	v_height = height;
	// Normals lean strongly upward so clumps shade like a soft canopy.
	v_world_normal = normalize(mix(NORMAL, vec3(0.0, 1.0, 0.0), 0.7));
}

void fragment() {
	vec3 albedo = mix(color_root, v_color, smoothstep(0.0, 0.55, v_height));
	albedo = mix(albedo, color_tip * (v_color / color_lush) * 0.6 + color_tip * 0.4, smoothstep(0.65, 1.0, v_height) * tip_amount);
	ALBEDO = albedo;
	ROUGHNESS = 0.75;
	SPECULAR = 0.12;
	BACKLIGHT = albedo * 0.6;
	AO = mix(0.4, 1.0, v_height);
	AO_LIGHT_AFFECT = 0.4;
	NORMAL = normalize((VIEW_MATRIX * vec4(v_world_normal, 0.0)).xyz);
}
