shader_type spatial;
render_mode depth_draw_never, diffuse_burley, specular_schlick_ggx;

#include "res://assets/shaders/water_optics.gdshaderinc"
uniform sampler2D wind : filter_linear_mipmap, repeat_enable;

varying float tier_height;

void vertex() {
	tier_height = VERTEX.y;
	if (UV2.y >= 3.0) {
		float pulse = 43.0 * UV2.x - 57.0 * TIME + UV2.y;
		VERTEX += NORMAL * (0.0008 + 0.0017 * UV2.x) * (sin(pulse) + 0.52 * cos(1.79 * pulse));
	}
}

void fragment() {
	vec2 p = UV2;
	vec2 dx = dFdx(p);
	vec2 dy = dFdy(p);
	vec3 vertical = mat3(VIEW_MATRIX) * vec3(0.0, 1.0, 0.0);
	SPECULAR = 0.35;
	RADIANCE = vec4(0.0);
	if (p.y >= 3.0) {
		// The jet accelerates along the trajectory. Bright flecks travel
		// with it and break into aerated water just before impact.
		vec2 uv = vec2(p.x * 0.65 - TIME * 0.95, p.y);
		vec4 air = textureGrad(wind, uv, dx * 0.65, dy * 0.65);
		float bubbles = smoothstep(0.69, 0.97, p.x) * air.a;
		NORMAL = normalize(NORMAL + vec3(air.rg - 0.5, 0.0) * 0.69);
		float edge = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		vec2 sample_uv = SCREEN_UV - 0.003 * NORMAL.xy * edge_fade(SCREEN_UV);
		vec3 behind = opaque_point(sample_uv, INV_PROJECTION_MATRIX);
		sample_uv = mix(SCREEN_UV, sample_uv, smoothstep(0.0, 0.08, VERTEX.z - behind.z));
		EMISSION = textureLod(scene_colour, sample_uv, 0.0).rgb * (0.79 - 0.34 * bubbles - 0.42 * edge);
		ALBEDO = vec3(0.04, 0.1, 0.105) + 0.42 * bubbles;
		ROUGHNESS = 0.09 + 0.27 * bubbles;
		ALPHA = 0.77 + 0.2 * edge;
	} else {
		// The eight spouts on each tier land on a common circle. Propagate
		// waves from the two adjacent impacts so sectors join smoothly.
		bool upper = tier_height > 1.3;
		float radius = upper ? 0.60 : 1.265;
		float sector = floor(atan(p.x, p.y) * 8.0 / TAU);
		float footprint = max(length(dx), length(dy));
		float sharp = 1.0 - smoothstep(0.006, 0.044, footprint);
		vec4 churn = textureGrad(wind, p * 0.68 + TIME * vec2(-0.056, 0.038), dx * 0.68, dy * 0.68);
		vec2 slope = (churn.rg - 0.5) * 0.18;
		float foam = 0.0;
		for (int i = 0; i < 2; i++) {
			float angle = (sector + float(i)) * TAU / 8.0;
			vec2 delta = p - radius * vec2(sin(angle), cos(angle));
			float r = length(delta);
			float pulse = 77.0 * r - 26.0 * TIME + sin(3.0 * angle);
			float amount = 1.0 - smoothstep(0.02, radius * 0.52, r);
			slope += delta / max(r, 0.01) * sin(pulse) * amount * 0.16;
			foam += (1.0 - smoothstep(0.028, 0.132, r)) * (0.28 + 0.69 * churn.a);
		}
		NORMAL = mat3(VIEW_MATRIX) * normalize(vec3(slope.x * sharp, 1.0, slope.y * sharp));
		vec3 bed = opaque_point(SCREEN_UV, INV_PROJECTION_MATRIX);
		float depth = max(0.0, dot(VERTEX - bed, vertical));
		float path = length(VERTEX - bed);
		WaterLight light = water_light(SCREEN_UV, VERTEX, NORMAL, vertical, PROJECTION_MATRIX,
				INV_PROJECTION_MATRIX, path, depth, vec3(2.55, 1.09, 0.95), foam);
		RADIANCE = light.reflection;
		EMISSION = light.through;
		ALBEDO = mix(vec3(0.023, 0.23, 0.20) * light.scatter, vec3(0.82, 0.91, 0.93), foam);
		ROUGHNESS = 0.105 + 0.46 * foam;
		ALPHA = smoothstep(0.0, 0.01, path);
	}
}
