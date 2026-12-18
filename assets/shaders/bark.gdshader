shader_type spatial;
// Tree bark: PBR textures on generator UVs (u around the stem, v along it),
// a darker damp band at the root flare, and the same wind sway as the leaves
// so branches and leaf cards stay attached.
render_mode diffuse_burley, specular_schlick_ggx;

#include "res://assets/shaders/foliage_wind.gdshaderinc"
#include "res://assets/shaders/vegetation_lod_fade.gdshaderinc"

uniform sampler2D bark_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bark_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bark_roughness : hint_roughness_r, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float normal_strength : hint_range(0.0, 3.0) = 1.3;
uniform vec3 moss_color : source_color = vec3(0.23, 0.29, 0.10);
uniform float moss_amount : hint_range(0.0, 1.0) = 0.35;

varying float height_above_ground;
varying vec3 world_normal;

void vertex() {
	height_above_ground = VERTEX.y;
	VERTEX = apply_wind(VERTEX, NORMAL, COLOR, UV2, MODEL_MATRIX, TIME);
	vec2 lod_fade = lod_fade_amounts(MODEL_MATRIX);
	lod_fade_in = lod_fade.x;
	lod_fade_out = lod_fade.y;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	lod_fade_fragment(FRAGCOORD.xy);
	vec3 albedo = texture(bark_albedo, UV).rgb * tint;
	// Moss on upward-facing bark and near the ground on the trunk.
	float moss_up = smoothstep(0.35, 0.9, world_normal.y);
	float moss_base = 1.0 - smoothstep(0.0, 1.2, height_above_ground);
	float moss_noise = texture(bark_albedo, UV * 0.23).g;
	float moss = clamp((moss_up * 0.8 + moss_base * 0.6) * moss_amount * 1.6 * smoothstep(0.25, 0.6, moss_noise), 0.0, 1.0);
	albedo = mix(albedo, moss_color * (0.7 + moss_noise * 0.6), moss);
	// Damp, darker bark where the trunk meets the soil.
	albedo *= mix(0.65, 1.0, smoothstep(0.0, 0.5, height_above_ground));

	ALBEDO = albedo;
	NORMAL_MAP = texture(bark_normal, UV).rgb;
	NORMAL_MAP_DEPTH = normal_strength;
	ROUGHNESS = clamp(texture(bark_roughness, UV).r * 0.3 + 0.7, 0.0, 1.0);
	SPECULAR = 0.3;
	AO = mix(1.0, COLOR.a, 0.7);
}
