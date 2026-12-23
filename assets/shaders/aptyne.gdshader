shader_type spatial;
render_mode cull_disabled;

#include "res://assets/shaders/aptyne_foot.gdshaderinc"
instance uniform vec4 gaze = vec4(1.0, 0.0, 1.0, 0.0);
instance uniform vec4 contour = vec4(0.0);
instance uniform vec2 pigment = vec2(0.0, 1.0);
instance uniform vec3 strand_tint = vec3(1.0);
instance uniform vec2 breath = vec2(1.4, 0.0);

uniform bool is_skin;
uniform bool is_hair;
uniform bool has_color;
uniform vec4 base_color : source_color;
uniform sampler2D base_map : source_color, hint_default_white, filter_linear_mipmap_anisotropic;
uniform sampler2D grain_map : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D roughness_map : hint_default_white, filter_linear_mipmap_anisotropic;
uniform sampler2D light_map : source_color, hint_default_white;
uniform vec3 radiance;
uniform float roughness;
uniform float metallic;
uniform float specular;

float band(float x, float center, float radius) {
	return 1.0 - smoothstep(0.0, radius, abs(x - center));
}

varying float eye_bounce;

vec3 neck_turn(vec3 v) {
	v.yz = mat2(vec2(gaze.z, gaze.w), vec2(-gaze.w, gaze.z)) * v.yz;
	v.xz = mat2(vec2(gaze.x, -gaze.y), vec2(gaze.y, gaze.x)) * v.xz;
	return v;
}

void vertex() {
	// All surfaces, including the petals, eyes and cleft, follow the same
	// continuous field in model space. Displacements are in metres.
	vec3 p = VERTEX;
	float u = abs(p.x);
	float side = sign(p.x);
	float front = smoothstep(0.02, 0.115, p.z);
	float jaw = band(p.y, 1.819, 0.084) * front;
	VERTEX.x += 0.096 * p.x * jaw * contour.x;
	VERTEX.y += 0.006 * band(p.y, 1.78, 0.071) * front * contour.x;

	float orbital = (1.0 - smoothstep(0.016, 0.056, abs(u - 0.039)))
			* (1.0 - smoothstep(0.019, 0.069, abs(p.y - 1.914)));
	VERTEX.x += 0.003 * side * smoothstep(0.0, 0.019, u) * orbital * front * contour.y;
	float cheek = band(p.y, 1.882, 0.05) * band(u, 0.064, 0.049) * front;
	VERTEX.xz += vec2(side * 0.004, 0.005) * cheek * contour.z;
	float brow = band(p.y, 1.955, 0.042) * band(u, 0.045, 0.06) * front;
	VERTEX.yz += vec2(0.004, 0.005) * brow * contour.w;

	// Blue spill follows the original socket as its orbit deforms. Use
	// interpolated falloff so summoned casters need no extra eye lights.
	vec3 socket = vec3(u, p.yz) - vec3(0.039, 1.914, 0.1645);
	eye_bounce = max(0.0, 1.0 - dot(socket, socket) * 620.0);
	float inhale = sin(TIME * breath.x + breath.y);
	float chest = band(p.y, 1.448, 0.33) * (1.0 - smoothstep(0.14, 0.30, u));
	VERTEX.z += p.z * 0.045 * chest * inhale;
	VERTEX.y += smoothstep(1.12, 1.49, p.y) * 0.004 * inhale;
	if (p.y > 1.70) {
		vec3 neck = vec3(0.0, 1.84, 0.045);
		VERTEX = neck + neck_turn(VERTEX - neck);
		NORMAL = neck_turn(NORMAL);
		TANGENT = neck_turn(TANGENT);
		BINORMAL = neck_turn(BINORMAL);
	} else if (p.y < 0.41) {
		aptyne_foot(VERTEX, NORMAL, TANGENT, BINORMAL);
	}
}

void fragment() {
	vec3 dye = base_color.rgb * texture(base_map, UV).rgb;
	vec3 glow = vec3(0.0);
	if (any(greaterThan(radiance, vec3(0.0)))) {
		glow = radiance * texture(light_map, UV).rgb;
	}
	float finish = roughness;
	NORMAL_MAP = texture(grain_map, UV).rgb;
	if (has_color) {
		dye *= COLOR.rgb;
	}
	if (is_skin) {
		float value = dot(dye, vec3(0.2126, 0.7152, 0.0722));
		vec3 ash = value * vec3(0.98, 1.01, 1.05);
		dye = mix(dye, ash, pigment.x) * pigment.y;
		// Grain, polish and albedo maps share the same creased hide.
		finish *= texture(roughness_map, UV).g;
		float furrow = smoothstep(0.40, 0.59, finish);
		AO = 1.0 - 0.35 * furrow;
		AO_LIGHT_AFFECT = 0.35;
		glow += eye_bounce * eye_bounce * vec3(0.003, 0.012, 0.10) * (1.0 - furrow);
	}
	if (is_hair) {
		// Keep bright silver strands readable on every coat.
		dye = max(dye, vec3(0.0015)) * mix(strand_tint, vec3(1.0), smoothstep(0.04, 0.24, dye.g));
	}
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	ALBEDO = dye;
	ROUGHNESS = finish;
	METALLIC = metallic;
	SPECULAR = specular;
	EMISSION = glow;
}
