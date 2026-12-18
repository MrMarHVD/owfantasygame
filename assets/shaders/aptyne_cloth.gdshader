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
		// A stationary waist with increasing freedom below the knot. The same
		// equations keep the metal vine, stitching and torn edge on the fabric.
		vec3 p = VERTEX;
		float drop = clamp((1.22 - p.y) / 1.2, 0.0, 1.0);
		float weight = drop * drop;
		float clock = cloth_flow.w;
		float speed = cloth_cast.w;
		float pulse = cloth_cast.x * 0.09 + cloth_cast.y * 0.20;
		float phase = 2.25 * clock - 4.3 * drop;
		float wave = sin(phase + p.x * 6.2 + p.z * 4.4);
		float flutter = sin(phase * 1.73 + p.z * 8.8 - 10.5 * p.x);
		float wind = 0.026 * cloth_cast.z + 0.067 * speed;
		float swelling = weight * (pulse + wind * (0.67 * wave + 0.33 * flutter));
		mat2 twist = cloth_yaw(weight * (cloth_flow.z + 0.046 * sin(phase) * cloth_cast.z));
		vec2 trail = cloth_flow.xy + vec2(0.018 * sin(phase), 0.012 * wave) * cloth_cast.z;
		trail.y -= pulse * 0.27;
		VERTEX.xz = twist * (p.xz * (1.0 + swelling)) + trail * weight;
		// A gliding hem rises on the trailing edge and dips against the wind.
		float lift = 0.056 * speed + 0.32 * dot(p.xz, trail) + pulse * 0.39;
		VERTEX.y += weight * (lift + wind * (0.24 * wave + 0.15 * flutter));
		NORMAL.xz = twist * NORMAL.xz;
		TANGENT.xz = twist * TANGENT.xz;
		BINORMAL.xz = twist * BINORMAL.xz;
		// Approximate the bend of the vertical folds under drag.
		vec2 slope = 1.67 * drop * trail;
		NORMAL.y += dot(NORMAL.xz, slope);
		TANGENT.xz -= TANGENT.y * slope;
		BINORMAL.xz -= BINORMAL.y * slope;
		NORMAL = normalize(NORMAL);

		if (tassels) {
			float swing = sin(2.94 * clock - 6.4 * drop + 11.0 * p.x);
			float loose = smoothstep(0.0, 0.56, drop);
			VERTEX.x += loose * (0.014 * swing * cloth_cast.z + 0.18 * trail.x);
			VERTEX.z += loose * (0.012 * (1.0 + swing) * cloth_cast.z
					+ 0.2 * max(0.0, trail.y) + pulse * 0.10);
		}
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
