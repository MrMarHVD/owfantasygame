shader_type spatial;
// Leaf-cluster cards for trees and bushes: alpha-scissored, double sided,
// bent (canopy-spherical) normals kept on both faces, backlight translucency
// and wind sway.
render_mode cull_disabled, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;

#include "res://assets/shaders/foliage_wind.gdshaderinc"

uniform sampler2D leaf_texture : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 dry_tint : source_color = vec3(0.85, 0.8, 0.45);
uniform float color_variation : hint_range(0.0, 1.0) = 0.35;
uniform float alpha_cutoff : hint_range(0.0, 1.0) = 0.45;
uniform float translucency : hint_range(0.0, 2.0) = 0.5;
uniform float leaf_roughness : hint_range(0.0, 1.0) = 0.85;
uniform float leaf_specular : hint_range(0.0, 1.0) = 0.12;

varying float instance_variation;

void vertex() {
	VERTEX = apply_wind(VERTEX, NORMAL, COLOR, UV2, MODEL_MATRIX, TIME);
	vec3 origin = MODEL_MATRIX[3].xyz;
	instance_variation = fract(sin(dot(origin.xz, vec2(41.31, 17.77))) * 24634.6345);
}

void fragment() {
	vec4 sample = texture(leaf_texture, UV);
	// Keep coverage stable in lower mip levels (otherwise distant canopies thin out).
	vec2 texel = UV * vec2(textureSize(leaf_texture, 0));
	float lod = 0.5 * log2(max(dot(dFdx(texel), dFdx(texel)), dot(dFdy(texel), dFdy(texel))));
	float alpha = sample.a * (1.0 + max(lod, 0.0) * 0.28);

	vec3 albedo = sample.rgb * tint;
	// Per-tree hue shift toward a drier yellow-green, plus per-card brightness.
	float variation = instance_variation * color_variation;
	albedo = mix(albedo, albedo * dry_tint * 1.2, variation);
	albedo *= mix(0.85, 1.1, COLOR.b);

	ALBEDO = albedo;
	ALPHA = alpha;
	ALPHA_SCISSOR_THRESHOLD = alpha_cutoff;
	// Godot flips the normal on back faces of double-sided materials; undo
	// that so both faces use the bent canopy normal and shade softly.
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	ROUGHNESS = leaf_roughness;
	SPECULAR = leaf_specular;
	AO = COLOR.a;
	AO_LIGHT_AFFECT = 0.35;
	BACKLIGHT = albedo * translucency * mix(0.5, 1.0, COLOR.a);
}
