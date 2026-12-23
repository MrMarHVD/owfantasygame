shader_type spatial;
render_mode cull_disabled;

#include "res://assets/shaders/aptyne_foot.gdshaderinc"

uniform vec4 dye : source_color;
uniform sampler2D weave : source_color, hint_default_white, filter_linear_mipmap_anisotropic;
uniform sampler2D fibers : hint_normal, filter_linear_mipmap_anisotropic;
uniform float metallic;
uniform float roughness;
uniform float specular;
uniform bool tassels;

void vertex() {
	if (VERTEX.y < 0.2 && abs(VERTEX.x) > 0.10 && UV2.x > 0.5) {
		aptyne_foot(VERTEX, NORMAL, TANGENT, BINORMAL);
	} else if (VERTEX.y < 1.22) {
		// A planted waist and two moving fabric guides. Sampling the same
		// displacement field keeps the metallic vine and stitching in place.
		vec3 p = VERTEX;
		float drop = clamp((1.22 - p.y) / 1.2, 0.0, 1.0);
		float weight = drop * drop;
		float clock = cloth_flow.w;
		float alive = cloth_cast.z;
		float pulse = cloth_cast.x * 0.09 + cloth_cast.y * 0.20;
		vec2 trail = mix(cloth_gust.xy, cloth_gust.zw, smoothstep(0.34, 1.0, drop));
		float force = min(length(trail) * 2.65 + 0.32 * cloth_cast.w, 1.0);
		float lee = clamp(dot(p.xz, trail) * 8.0, -1.0, 1.0);

		// Broad waves travel down the train. Shorter ripples move obliquely
		// around its folds and lift exposed corners at different times.
		float phase = clock * 3.2 - 5.7 * drop - 2.4 * lee;
		float crest = sin(phase + p.x * 6.5 + p.z * 3.6);
		float ripple = sin(1.83 * phase + p.z * 10.7 - p.x * 8.9);
		float arc = sin(clock * 2.47 - 4.5 * drop + 0.55 * sin(phase));
		float wave = 0.68 * crest + 0.32 * ripple;
		float billow = 0.047 * alive + 0.12 * force;
		float flare = pulse + 0.13 * force + billow * wave;
		mat2 twist = cloth_yaw(weight * (cloth_flow.z + arc * (0.094 * alive + 0.12 * force)));
		trail += vec2(arc, 0.68 * crest) * (0.032 * alive + 0.041 * force);
		trail.y -= pulse * 0.19;
		VERTEX.xz = twist * (p.xz * (1.0 + weight * flare)) + trail * weight;

		// Lift the trailing side rather than sliding the whole hem sideways.
		float lift = 0.43 * dot(trail, trail) + 0.034 * force + 0.40 * pulse;
		lift += 0.087 * lee + (0.024 * alive + 0.038 * force) * wave;
		VERTEX.y += weight * lift;
		NORMAL.xz = twist * NORMAL.xz;
		TANGENT.xz = twist * TANGENT.xz;
		BINORMAL.xz = twist * BINORMAL.xz;
		vec2 slope = 1.67 * drop * (trail + flare * p.xz);
		NORMAL.y += dot(NORMAL.xz, slope);
		TANGENT.xz -= TANGENT.y * slope;
		BINORMAL.xz -= BINORMAL.y * slope;
		NORMAL = normalize(NORMAL);

		if (tassels) {
			float swing = sin(3.65 * clock - 7.6 * drop + 9.0 * p.x);
			float loose = smoothstep(0.0, 0.56, drop);
			VERTEX.x += loose * (0.038 * swing * alive + 0.30 * trail.x);
			VERTEX.z += loose * (0.025 * (1.0 + swing) * alive
					+ 0.27 * max(0.0, trail.y) + pulse * 0.10);
		}
		seated_pose(VERTEX, NORMAL, TANGENT, BINORMAL, false);
	} else if (VERTEX.y < 1.73) {
		// Mantle points are free below the shoulders. Keep the collar,
		// chest medallion and belt anchored while the outer leaves flick up.
		float edge = max(smoothstep(0.19, 0.36, abs(VERTEX.x)), smoothstep(0.12, 0.19, -VERTEX.z));
		edge *= smoothstep(1.26, 1.41, VERTEX.y) * (1.0 - smoothstep(1.5, 1.73, VERTEX.y));
		float flick = sin(5.8 * cloth_flow.w + 12.0 * VERTEX.x + 9.0 * VERTEX.z);
		float lift = 0.012 * cloth_cast.z + 0.052 * length(cloth_gust.xy);
		VERTEX.xz += edge * (0.10 * cloth_gust.xy + VERTEX.xz * (1.0 + flick) * lift);
		VERTEX.y += edge * lift * (0.66 + flick);
	}
}

void fragment() {
	ALBEDO = dye.rgb * texture(weave, UV).rgb;
	NORMAL_MAP = texture(fibers, UV).rgb;
	METALLIC = metallic;
	SPECULAR = specular;
	ROUGHNESS = roughness;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
