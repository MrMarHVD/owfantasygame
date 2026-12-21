shader_type spatial;
render_mode cull_disabled;

#include "res://assets/shaders/ocopton_flow.gdshaderinc"

uniform sampler2D weave : source_color, hint_default_white, filter_linear_mipmap_anisotropic;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic;
uniform vec4 dye : source_color;
uniform float roughness;
uniform float metal;
uniform float specular;
uniform bool strands;
varying float shade;
uniform bool tassels;

void vertex() {
	vec3 p = VERTEX;
	float t = air.w;
	float charge = pulse.x;
	float life = 1.0 - pulse.y;
	shade = 0.;
	if (strands) {
		float loose = smoothstep(.07, .57, length(p - vec3(0., 1.975, .02)));
		float wave = sin(t * 3.5 + p.x * 8.6 - p.y * 9. + p.z * 5.);
		float ripple = sin(t * 5.6 - p.x * 13. - p.z * 14. + p.y * 11.);
		VERTEX.xz += loose * life * (air.xz * .024 + vec2(wave, ripple) * (.038 + .04 * charge));
		VERTEX.y += loose * life * (.028 * ripple + .039 * charge + .025 * wave);
	} else {
		// Stitched edges and the train share a single distortion field,
		// with the weight of the sash pinning the front of the robe.
		float drop = smoothstep(0., 1.2, 1.14 - p.y);
		float edge = smoothstep(.22, .76, length(p.xz)) * smoothstep(0., .65, 1.65 - p.y);
		float free = max(drop, edge) * life;
		float mantle = smoothstep(.12, .55, length(p.xz) - .45 * p.z);
		shade = nightfall(p) * max(drop, mantle) * smoothstep(0., .41, 1.7 - p.y);
		float gust = sin(t * 2.5 - drop * 3.9 + p.x * 4.6 + p.z * 4.4);
		float ripple = sin(t * 4.27 + p.x * 9.3 - p.y * 7.1 - p.z * 2.2);
		float twist = free * (.13 * gust + .052 * ripple);
		mat2 turn = mat2(vec2(cos(twist), sin(twist)), vec2(-sin(twist), cos(twist)));
		VERTEX.xz = turn * p.xz + free * (.049 * air.xz + .084 * charge * p.xz);
		VERTEX.y += free * (.026 * ripple + .035 * gust + .008 * length(air.xz) + .068 * charge);
		NORMAL.xz = turn * NORMAL.xz;
		TANGENT.xz = turn * TANGENT.xz;
		BINORMAL.xz = turn * BINORMAL.xz;
		if (tassels) {
			float length_free = smoothstep(.0, .33, 1.11 - p.y);
			VERTEX.xz += length_free * life * vec2(.031 * gust, .023 * (1. + ripple));
		}
	}
}

void fragment() {
	vec3 cloth = dye.rgb * texture(weave, UV).rgb;
	if (strands) {
		cloth *= COLOR.rgb;
		RIM = .27;
		RIM_TINT = .85;
	} else {
		NORMAL_MAP = texture(relief, UV).rgb;
	}
	ALBEDO = cloth * mix(vec3(1.), vec3(.12, .1, .23), shade);
	ROUGHNESS = roughness;
	METALLIC = metal;
	SPECULAR = specular;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
