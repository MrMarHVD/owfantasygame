shader_type spatial;
// Leaf-cluster cards for trees and bushes: alpha-scissored, double sided,
// bent (canopy-spherical) normals kept on both faces and perturbed per leaf by
// a baked normal map, canopy-depth AO, natural per-tree / per-card colour
// variation, view-dependent translucency, mild waxy sheen and wind sway.
//
// Custom light(): bent normals point out of the crown, so Godot's BACKLIGHT
// (which needs the light behind the normal) never fires for the underside of
// a canopy. Instead, transmission is driven by how directly the camera looks
// into the light through the leaves, and diffuse is wrapped for a soft,
// volumetric falloff (SpeedTree-style leaf lighting).
render_mode cull_disabled, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;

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
// Fraction of transmission kept where the leaf is shadowed by other leaves.
uniform float shadowed_translucency : hint_range(0.0, 1.0) = 0.3;
uniform float diffuse_wrap : hint_range(0.0, 1.0) = 0.45;
uniform float leaf_roughness : hint_range(0.0, 1.0) = 0.6;
uniform float leaf_specular : hint_range(0.0, 1.0) = 0.25;

varying float v_ao;

varying float instance_variation;

void vertex() {
	VERTEX = apply_wind(VERTEX, NORMAL, COLOR, UV2, MODEL_MATRIX, TIME);
	vec2 lod_fade = lod_fade_amounts(MODEL_MATRIX, MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
	lod_fade_in = lod_fade.x;
	lod_fade_out = lod_fade.y;
	vec3 origin = MODEL_MATRIX[3].xyz;
	instance_variation = fract(sin(dot(origin.xz, vec2(41.31, 17.77))) * 24634.6345);
}

void fragment() {
	lod_fade_fragment(FRAGCOORD.xy);
	vec4 sample = texture(leaf_texture, UV);
	vec3 albedo = sample.rgb * tint;
	// Per-tree hue: some trees warmer / yellower, some cooler / bluer.
	float tree_hue = (instance_variation - 0.5) * 2.0 * color_variation;
	albedo *= tree_hue > 0.0 ? mix(vec3(1.0), warm_tint, tree_hue) : mix(vec3(1.0), cool_tint, -tree_hue);
	// Per-card and per-limb brightness / hue jitter.
	float card_random = UV2.y;
	albedo *= mix(0.82, 1.1, card_random) * mix(0.9, 1.06, COLOR.b);
	albedo = mix(albedo, albedo * vec3(1.06, 1.0, 0.8), step(0.85, card_random) * 0.6);
	// Natural, slightly desaturated palette.
	float luma = dot(albedo, vec3(0.299, 0.587, 0.114));
	albedo = mix(vec3(luma), albedo, saturation);
	// Inner canopy: less light reaches it, also bounce is greener/darker.
	float ao = COLOR.a;
	albedo *= mix(0.8, 1.0, ao);

	ALBEDO = albedo;
	ALPHA = sample.a;
	// Coarse mips average leaf edges with transparent texels. Lower the
	// threshold as the card shrinks to retain subpixel leaves in the crown.
	vec2 footprint = fwidth(UV);
	float coverage = smoothstep(0.018, 0.13, min(footprint.x, footprint.y));
	ALPHA_SCISSOR_THRESHOLD = alpha_cutoff * mix(1.0, 0.55, coverage);
	// Godot flips the normal on back faces of double-sided materials; undo
	// that so both faces use the bent canopy normal and shade softly.
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	NORMAL_MAP = texture(leaf_normal, UV).rgb;
	NORMAL_MAP_DEPTH = normal_strength;
	ROUGHNESS = leaf_roughness;
	// Bent normals often point away from the camera. Godot's sky reflection
	// Fresnel then goes to 1 and those cards turned mirror-white, so the
	// specular fades out as the normal turns away from the view.
	SPECULAR = leaf_specular * smoothstep(-0.05, 0.35, dot(NORMAL, VIEW));
	AO = ao;
	AO_LIGHT_AFFECT = 0.3;
	v_ao = ao;
}

void light() {
	float n_dot_l = dot(NORMAL, LIGHT);
	float wrapped = clamp((n_dot_l + diffuse_wrap) / (1.0 + diffuse_wrap), 0.0, 1.0);
	DIFFUSE_LIGHT += wrapped * ATTENUATION * LIGHT_COLOR / PI;

	// Transmission: strongest looking straight into the light through a leaf.
	float view_into_light = clamp(dot(-VIEW, LIGHT), 0.0, 1.0);
	float transmission = pow(view_into_light, 3.0) * 0.8 + 0.2 * clamp(-n_dot_l, 0.0, 1.0);
	float shadow = mix(shadowed_translucency, 1.0, ATTENUATION);
	DIFFUSE_LIGHT += transmission * translucency * shadow * mix(0.5, 1.0, v_ao) * translucency_tint * LIGHT_COLOR / PI;

	// Waxy sheen: normalised Blinn-Phong at leaf-like reflectance. The bent
	// canopy normals are smooth, so a whole cluster can sit in the highlight
	// at once; a strong boost turned such clusters paper-white (specular is
	// not tinted by albedo). Fresnel is capped and the sheen fades where the
	// card is seen edge-on or from behind.
	vec3 half_vector = normalize(VIEW + LIGHT);
	float shininess = exp2(10.0 * (1.0 - leaf_roughness) + 1.0);
	float highlight = pow(clamp(dot(NORMAL, half_vector), 0.0, 1.0), shininess) * (shininess + 8.0) / (8.0 * PI);
	float fresnel = 0.04 + 0.96 * pow(1.0 - clamp(dot(VIEW, half_vector), 0.0, 1.0), 5.0);
	fresnel = min(fresnel, 0.15);
	float facing_view = smoothstep(0.05, 0.4, dot(NORMAL, VIEW));
	SPECULAR_LIGHT += highlight * fresnel * facing_view * leaf_specular * clamp(n_dot_l, 0.0, 1.0) * ATTENUATION * LIGHT_COLOR;
}
