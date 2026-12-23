shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://assets/shaders/foliage_light.gdshaderinc"

#include "res://assets/shaders/foliage_wind.gdshaderinc"

uniform sampler2D hazel : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D hazel_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D conifer : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D conifer_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D ash_leaf : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D ash_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D herbs : source_color, filter_linear_mipmap_anisotropic, repeat_disable;

const int CANOPY = 38;
const int CYPRESS = 39;
const int SPRIG = 40;
const int FERN = 41;
// Pixel rectangles from ForestFlora in palette order.
const vec4 PATCHES[4] = {
	vec4(2, 0, 252, 1024), vec4(258, 0, 252, 256),
	vec4(514, 0, 252, 512), vec4(514, 512, 508, 512)
};

void vertex() {
	int id = int(round(COLOR.a * 255.0));
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Batched branches share a transform, so sample gusts at each twig.
	float phase = dot(world, vec3(0.113, 0.047, 0.145));
	float tip = 1.0 - UV.y;
	float flex = tip * tip * (id < SPRIG ? 0.38 : 0.11);
	float detail = 1.0 - smoothstep(28.0, 52.0, distance(world, MAIN_CAM_INV_VIEW_MATRIX[3].xyz));
	VERTEX = wind_position(VERTEX, NORMAL, vec4(flex, flex, phase, 1.0), vec2(0.0), MODEL_MATRIX, TIME, detail);
	float tint = 0.5 + 0.5 * sin(phase * 13.5);
	// Shade dense branch bases, cool interior leaves and warm new
	// growth. Keep these weights independent of atlas UV remapping.
	COLOR.rgb *= mix(vec3(0.78, 0.92, 1.05), vec3(1.22, 1.05, 0.77), tint);
	COLOR.rgb *= mix(0.66, 1.12, tip);
	UV2.x = tip;
	if (id >= FERN) {
		vec4 patch_rect = PATCHES[id - FERN];
		UV = (patch_rect.xy + vec2(0.5) + UV * (patch_rect.zw - vec2(1.0))) / 1024.0;
	}
}

void fragment() {
	int id = int(round(COLOR.a * 255.0));
	vec2 dx = dFdx(UV);
	vec2 dy = dFdy(UV);
	vec3 px = dFdx(VERTEX);
	vec3 py = dFdy(VERTEX);
	vec4 leaf;
	if (id == CANOPY) {
		leaf = textureGrad(hazel, UV, dx, dy);
	} else if (id == CYPRESS) {
		leaf = textureGrad(conifer, UV, dx, dy);
	} else if (id == SPRIG) {
		leaf = textureGrad(ash_leaf, UV, dx, dy);
	} else {
		leaf = textureGrad(herbs, UV, dx, dy);
	}
	// Retain distant canopy coverage after mip filtering.
	vec2 footprint = abs(dx) + abs(dy);
	float size = min(footprint.x, footprint.y);
	if (leaf.a < mix(0.45, 0.25, smoothstep(0.018, 0.13, size))) {
		discard;
	}
	// Build a view-space tangent frame only for close leaf clusters.
	float detail = 1.0 - smoothstep(0.025, 0.05, size);
	if (id < FERN && detail > 0.0) {
		vec2 slope;
		if (id == CANOPY) {
			slope = textureGrad(hazel_normal, UV, dx, dy).rg;
		} else if (id == CYPRESS) {
			slope = textureGrad(conifer_normal, UV, dx, dy).rg;
		} else {
			slope = textureGrad(ash_normal, UV, dx, dy).rg;
		}
		vec3 u = px * dy.y - py * dx.y;
		vec3 v = px * dy.x - py * dx.x;
		float inv_scale = inversesqrt(max(1e-20, max(dot(u, u), dot(v, v))));
		slope = (slope * 2.0 - 1.0) * sign(dx.x * dy.y - dx.y * dy.x);
		NORMAL = normalize(NORMAL + (u * slope.x + v * slope.y) * inv_scale * detail * 0.68);
	}

	vec3 tint = leaf.rgb * COLOR.rgb;
	float luma = dot(tint, vec3(0.299, 0.587, 0.114));
	ALBEDO = mix(vec3(luma), tint, 0.89);
	ROUGHNESS = mix(0.79, 0.62, UV2.x);
	SPECULAR = 0.2 * smoothstep(0.0, 0.4, dot(NORMAL, VIEW));
	AO = mix(0.71, 1.0, UV2.x);
	AO_LIGHT_AFFECT = 0.25;
	leaf_scatter = vec3(0.89, 0.97, 0.46) * mix(0.42, 1.0, UV2.x) * (id == CYPRESS ? 0.65 : 1.0);
	leaf_response = vec2(0.4, mix(0.09, 0.23, detail));
}
