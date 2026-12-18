shader_type spatial;
// Leaf-cluster cards for trees and bushes: alpha-tested, double sided,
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
const float LEAF_ROUGHNESS = 0.6;
uniform float leaf_specular : hint_range(0.0, 1.0) = 0.25;

varying float v_ao;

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
	v_ao = COLOR.a;
}

void light() {
	float n_dot_l = dot(NORMAL, LIGHT);
	float wrapped = clamp((n_dot_l + diffuse_wrap) / (1.0 + diffuse_wrap), 0.0, 1.0);

	// Transmission: strongest looking straight into the light through a leaf.
	float view_into_light = clamp(dot(-VIEW, LIGHT), 0.0, 1.0);
	float transmission = (view_into_light * view_into_light * view_into_light) * 0.8 + 0.2 * clamp(-n_dot_l, 0.0, 1.0);
	// Local lights must fall off to zero even through a translucent leaf.
	float shadow = LIGHT_IS_DIRECTIONAL ? mix(shadowed_translucency, 1.0, ATTENUATION) : ATTENUATION;
	vec3 scatter = transmission * translucency * shadow * mix(0.5, 1.0, v_ao) * translucency_tint;
	DIFFUSE_LIGHT += (wrapped * ATTENUATION + scatter) * LIGHT_COLOR / PI;

	// Waxy sheen: normalised Blinn-Phong at leaf-like reflectance. The bent
	// canopy normals are smooth, so a whole cluster can sit in the highlight
	// at once; a strong boost turned such clusters paper-white (specular is
	// not tinted by albedo). Fresnel is capped and the sheen fades where the
	// card is seen edge-on or from behind.
	vec3 half_vector = normalize(VIEW + LIGHT);
	// All leaf materials share roughness 0.6 (shininess 32). Evaluate
	// the fixed powers with multiplies, including the fifth-power Fresnel.
	float h = clamp(dot(NORMAL, half_vector), 0.0, 1.0);
	float h4 = (h * h) * (h * h);
	float h16 = (h4 * h4) * (h4 * h4);
	float highlight = h16 * h16 * (5.0 / PI);
	float f = 1.0 - clamp(dot(VIEW, half_vector), 0.0, 1.0);
	float fresnel = 0.04 + 0.96 * (f * f) * (f * f) * f;
	fresnel = min(fresnel, 0.15);
	float facing_view = smoothstep(0.05, 0.4, dot(NORMAL, VIEW));
	SPECULAR_LIGHT += highlight * fresnel * facing_view * leaf_specular * clamp(n_dot_l, 0.0, 1.0) * ATTENUATION * LIGHT_COLOR;
}
