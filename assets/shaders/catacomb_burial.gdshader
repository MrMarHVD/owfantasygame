shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

#include "res://assets/shaders/catacomb_stone.gdshaderinc"
uniform bool carved = false;
varying vec3 world;
varying vec3 point;
varying vec3 axis;

void vertex() {
	point = VERTEX;
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	axis = NORMAL;
}

vec3 mineral(vec3 p, vec3 w) {
	return texture(rock, p.xy).rgb * w.z + texture(rock, p.zy).rgb * w.x + texture(rock, p.xz).rgb * w.y;
}

void fragment() {
	int id = int(round(COLOR.a * 255.0));
	vec3 dye = pow(max(COLOR.rgb, vec3(0.001)), vec3(2.2));
	// Cloth and bone share the draw with funerary stone. The winding
	// sheets reuse some of these palette entries on uncarved batches.
	if (carved && (id == 5 || id == 6 || id == 8 || id == 31)) {
		vec3 n = normalize(MODEL_NORMAL_MATRIX * axis);
		Limestone surface = limestone(world, n, dye, point.y, 0.52);
		NORMAL = normalize(mat3(VIEW_MATRIX) * surface.normal);
		ALBEDO = surface.colour;
		ROUGHNESS = surface.rough;
		AO = surface.visibility;
	} else {
		vec3 w = axis * axis;
		w /= max(dot(w, vec3(1.0)), 0.001);
		vec3 vein = mineral(point * 0.78, w);
		float grain = dot(vein, vec3(0.3, 0.6, 0.1));
		vec2 streak = point.xz + vec2(0.36, -0.50) * point.y;
		float lime = texture(noise_field, streak * 0.56).r;
		float pit = texture(noise_field, streak * 5.5).r;
		float stain = smoothstep(0.45, 0.73, lime * 0.72 + pit * 0.28);
		float height = grain * 0.003 + pit * 0.00035;
		float dust = smoothstep(0.4, 0.68, lime) * max(axis.y, 0.0) * 0.38;
		float wet = (1.0 - smoothstep(0.01, 0.32, point.y + (pit - 0.5) * 0.15));
		float rough = 0.78 + 0.2 * pit;
		if (id == 255) {
			// The skull mesh carries the original socket occlusion in its dye.
			dye *= (0.74 + pit * 0.28) * (1.0 - stain * 0.56);
			height *= 0.22;
		} else {
			// Silt collects along the foot of rough-hewn stone and old clay.
			float luma = dot(dye, vec3(0.33, 0.55, 0.12));
			dye = mix(dye, luma * vec3(1.0, 0.95, 0.89), 0.43);
			dye *= 0.36 + 2.11 * vein;
			dye *= mix(vec3(1.0), vec3(0.41, 0.34, 0.27), stain);
		}
		// Screen-space derivative of the same mineral vein avoids tangent seams.
		vec3 a = cross(dFdy(VERTEX), NORMAL);
		vec3 b = cross(NORMAL, dFdx(VERTEX));
		float area = dot(dFdx(VERTEX), a);
		vec3 gradient = sign(area) * (a * dFdx(height) + b * dFdy(height));
		NORMAL = normalize(max(abs(area), 1e-10) * NORMAL - gradient);
		ALBEDO = mix(dye, vec3(0.22, 0.18, 0.143), dust) * (1.0 - 0.46 * wet);
		ROUGHNESS = mix(rough, 0.97, dust) - 0.16 * wet;
	}
}
