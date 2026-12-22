shader_type spatial;
render_mode specular_disabled, cull_disabled;
#include "res://assets/shaders/crown_crowd.gdshaderinc"

uniform sampler2D silhouettes : filter_linear_mipmap, repeat_disable;
uniform vec4 detail_sphere;
varying vec3 light_normal;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	vec3 toward_eye = MAIN_CAM_INV_VIEW_MATRIX[3].xyz - origin;
	vec3 up = vec3(0.0, 1.0, 0.0);
	vec3 face = normalize(vec3(toward_eye.x, 0.0, toward_eye.z) + vec3(0.00001, 0.0, 0.0));
	vec3 right = cross(up, face);
	float azimuth = atan(dot(face, MODEL_MATRIX[0].xyz), dot(face, MODEL_MATRIX[2].xyz));
	float cell = mod(round(azimuth * (8.0 / TAU)), 8.0);
	float pose = floor(INSTANCE_CUSTOM.w);
	vec3 cloth_color, skin_color, trim_color;
	vec2 motion = crowd_motion(INSTANCE_CUSTOM, TIME, cloth_color, skin_color, trim_color);
	dye = cloth_color;
	skin = skin_color;
	trim = trim_color;
	VERTEX.xy += motion * (1.0 - UV.y) * 1.5;
	if (distance(detail_sphere.xyz, origin) < detail_sphere.w) {
		VERTEX = vec3(0.0);
	}
	light_normal = mat3(VIEW_MATRIX) * (face * 0.40 + up * 0.76 + right * (UV.x - 0.5) * 2.0);
	UV = (UV + vec2(cell, pose)) / vec2(8.0, 3.0);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(right * length(MODEL_MATRIX[0].xyz), 0.0),
		vec4(up * length(MODEL_MATRIX[1].xyz), 0.0), vec4(face, 0.0), MODEL_MATRIX[3]);
}

void fragment() {
	// Premultiplied dye masks. Cap filtering before it spills into other views.
	vec4 mask = textureLod(silhouettes, UV, clamp(log2(fwidth(UV.y) * 384.0), 0.0, 4.0));
	ALPHA = mask.a;
	ALPHA_SCISSOR_THRESHOLD = 0.31;
	ALBEDO = (0.60 * mask.r * dye + 0.53 * mask.g * skin + 0.66 * mask.b * trim) / max(0.50, mask.a);
	NORMAL = normalize(light_normal);
	ROUGHNESS = 1.0;
}
