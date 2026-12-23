shader_type spatial;
// Folded, vertex-tinted woodland leaves. UV2 contains branch phase and
// flexibility. The litter material skips wind and light transmission.
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://assets/shaders/foliage_light.gdshaderinc"

#include "res://assets/shaders/foliage_wind.gdshaderinc"

uniform sampler2D leaves : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float fade_end = 94.0;
uniform bool fallen = false;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float distance_to_view = distance(origin, MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
	float hue = fract(sin(dot(origin.xz, vec2(41.31, 17.77))) * 24634.6345);
	float fade = 1.0 - smoothstep(fade_end * 0.72, fade_end, distance_to_view);
	// The upper UV2 phase bands mark fine details. Grow flowers, seed
	// heads and fallen branches only on a subset of clumps near the viewer.
	if (UV2.x >= 2.0) {
		fade *= step(0.61, fract(hue * 7.0)) * (1.0 - smoothstep(18.0, 30.0, distance_to_view));
		if (UV2.x >= 3.0) {
			// Neutralise the green sorrel texture for its pale blossom.
			COLOR.rgb *= vec3(12.0, 3.7, 17.0);
		}
		UV2.x = fract(UV2.x);
	}
	// Collapse each distant instance at the root before rasterization.
	if (fade <= 0.0) {
		VERTEX = vec3(0.0);
	} else {
		if (!fallen) {
			// Even within one patch, plants vary from squat to upright.
			// Apply to the entire clump so forked shoots stay connected.
			VERTEX.y *= mix(0.84, 1.12, fract(hue * 5.3));
			vec4 branch = vec4(UV2.y, 0.0, UV2.x, 1.0);
			vec2 bend = vec2(UV2.y * max(VERTEX.y, 0.0) * 0.16, 0.0);
			// Retain the root-to-tip sway at range, avoiding the four
			// independent twig oscillations as the clump approaches its LOD.
			float detail = 1.0 - smoothstep(9.0, 20.0, distance_to_view);
			VERTEX = wind_position(VERTEX, NORMAL, branch, bend, MODEL_MATRIX, TIME, detail);
		}
		VERTEX *= fade;

		// The atlas supplies the vein detail. Tint fronds independently
		// inside each rosette without changing the hue of the dry litter.
		hue = mix(hue, UV2.x, fallen ? 0.0 : 0.33);
		COLOR.rgb *= mix(vec3(0.79, 0.94, 1.09), vec3(1.19, 1.02, 0.76), hue);
	}
}

void fragment() {
	vec4 leaf = texture(leaves, UV);
	// Recover fine vein relief from the scanned leaves in metres. Take
	// derivatives before discard and suppress cutout-edge gradients.
	float height = dot(leaf.rgb, vec3(0.21, 0.72, 0.07)) * 0.0008;
	vec3 px = dFdx(VERTEX);
	vec3 py = dFdy(VERTEX);
	vec2 gradient = vec2(dFdx(height), dFdy(height));
	float detail = 1.0 - smoothstep(0.04, 0.32, fwidth(leaf.a));
	// Keep these cards in the opaque pass and shade only covered texels.
	if (leaf.a < 0.45) {
		discard;
	}
	vec3 tint = leaf.rgb * COLOR.rgb;
	float luma = dot(tint, vec3(0.299, 0.587, 0.114));
	ALBEDO = mix(vec3(luma), tint, 0.89);
	vec3 u = cross(py, NORMAL);
	vec3 v = cross(NORMAL, px);
	float area = dot(px, u);
	vec3 slope = (u * gradient.x + v * gradient.y) * sign(area) / max(abs(area), 1e-10);
	NORMAL = normalize(NORMAL - slope * (detail * inversesqrt(1.0 + 6.0 * dot(slope, slope))));
	ROUGHNESS = fallen ? 0.94 : 0.85 - 0.22 * COLOR.a;
	SPECULAR = 0.19 * smoothstep(0.0, 0.45, dot(NORMAL, VIEW));
	AO = COLOR.a;
	AO_LIGHT_AFFECT = 0.35;
	leaf_scatter = vec3(0.89, 0.97, 0.46) * (fallen ? 0.0 : COLOR.a);
	leaf_response = fallen ? vec2(0.08, 0.05) : vec2(0.32, 0.24);
}
