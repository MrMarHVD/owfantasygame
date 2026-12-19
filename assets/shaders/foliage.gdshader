shader_type spatial;
// Leaf-cluster cards for trees and bushes: alpha-tested, double sided,
// bent (canopy-spherical) normals kept on both faces and perturbed per leaf by
// a baked normal map, canopy-depth AO, natural per-tree / per-card colour
// variation, view-dependent translucency, mild waxy sheen and wind sway.
render_mode cull_disabled, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;
#include "res://assets/shaders/foliage_light.gdshaderinc"

#include "res://assets/shaders/foliage_wind.gdshaderinc"
#include "res://assets/shaders/vegetation_lod_fade.gdshaderinc"

uniform sampler2D leaf_texture : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D leaf_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float normal_strength : hint_range(0.0, 2.0) = 0.6;
uniform vec3 tint : source_color = vec3(1.0);
// Per-tree variation pulls the hue toward these two ends.
uniform vec3 warm_tint : source_color = vec3(1.08, 1.0, 0.7);
uniform vec3 cool_tint : source_color = vec3(0.88, 0.97, 0.9);
uniform float color_variation : hint_range(0.0, 1.0) = 0.6;
uniform float saturation : hint_range(0.0, 1.5) = 0.92;
uniform float alpha_cutoff : hint_range(0.0, 1.0) = 0.45;
uniform float translucency : hint_range(0.0, 4.0) = 1.15;
uniform vec3 translucency_tint : source_color = vec3(0.95, 1.0, 0.55);
uniform float diffuse_wrap : hint_range(0.0, 1.0) = 0.45;
const float LEAF_ROUGHNESS = 0.6;
uniform float leaf_specular : hint_range(0.0, 1.0) = 0.25;

void vertex() {
	vec3 camera = MAIN_CAM_INV_VIEW_MATRIX[3].xyz;
	vec2 fade = lod_fade_amounts(MODEL_MATRIX, camera);
	lod_fade_in = fade.x;
	lod_fade_out = fade.y;
	if (fade.x <= 0.0 || fade.y >= 1.0) {
		// CPU batching leaves a margin for movement. Collapse the remaining
		// invisible cards before wind, rasterisation and shadow passes.
		VERTEX = vec3(0.0);
	} else {
		VERTEX = apply_tree_wind(VERTEX, NORMAL, COLOR, UV2, MODEL_MATRIX, TIME, camera);
		// Wind consumed COLOR.rgb. Reuse the flutter weight as a stem-to-tip
		// gradient. Outer, sunlit shoots are warmer than shaded old leaves.
		float variation = fract(sin(dot(MODEL_MATRIX[3].xz, vec2(41.31, 17.77))) * 24634.6345);
		float hue = (variation - 0.5) * 2.0 * color_variation;
		vec3 tree = mix(vec3(1.0), hue > 0.0 ? warm_tint : cool_tint, abs(hue));
		float brightness = mix(0.82, 1.1, UV2.y) * mix(0.9, 1.06, COLOR.b);
		float exposure = COLOR.a * (0.55 * COLOR.g + 0.45 * UV2.y);
		vec3 shoot = mix(vec3(0.89, 0.96, 1.06), vec3(1.23, 1.1, 0.73), exposure);
		COLOR.rgb = tint * tree * shoot * (brightness * mix(0.8, 1.0, COLOR.a));
	}
}

void fragment() {
	// Take derivatives before either discard so dithered edges select the
	// same mip levels as intact leaves. Cut empty texels before fetching
	// normals or shading. Keep this material in the opaque depth pass.
	vec2 dx = dFdx(UV);
	vec2 dy = dFdy(UV);
	lod_fade_fragment(FRAGCOORD.xy);
	vec4 leaf = textureGrad(leaf_texture, UV, dx, dy);
	vec2 footprint = abs(dx) + abs(dy);
	float pixel_size = min(footprint.x, footprint.y);
	float coverage = smoothstep(0.018, 0.13, pixel_size);
	if (leaf.a < alpha_cutoff * mix(1.0, 0.55, coverage)) {
		discard;
	}

	vec3 albedo = leaf.rgb * COLOR.rgb;
	float luma = dot(albedo, vec3(0.299, 0.587, 0.114));
	ALBEDO = mix(vec3(luma), albedo, saturation);
	// Godot flips the normal on back faces of double-sided materials; undo
	// that so both faces use the bent canopy normal and shade softly.
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	// When even the wider axis spans fewer than 20 pixels, leaf veins
	// disappear into the mipmap. Keep the bent crown normal in this band.
	float detail = 1.0 - smoothstep(0.025, 0.05, pixel_size);
	NORMAL_MAP = vec3(0.5, 0.5, 1.0);
	if (detail > 0.0) {
		NORMAL_MAP = textureGrad(leaf_normal, UV, dx, dy).rgb;
	}
	NORMAL_MAP_DEPTH = normal_strength * detail;
	ROUGHNESS = LEAF_ROUGHNESS;
	// Bent normals often point away from the camera. Godot's sky reflection
	// Fresnel then goes to 1 and those cards turned mirror-white, so the
	// specular fades out as the normal turns away from the view.
	SPECULAR = leaf_specular * smoothstep(-0.05, 0.35, dot(NORMAL, VIEW));
	AO = COLOR.a;
	AO_LIGHT_AFFECT = 0.3;
	// Thick veins scatter less light. Average their response away with
	// the normal detail so the crown keeps a stable colour at distance.
	float thickness = mix(1.0, 0.72, detail * smoothstep(0.17, 0.42, luma));
	leaf_scatter = translucency_tint * translucency * thickness * mix(0.44, 1.0, COLOR.a);
	leaf_response = vec2(diffuse_wrap, leaf_specular * mix(0.35, 1.0, detail));
}
