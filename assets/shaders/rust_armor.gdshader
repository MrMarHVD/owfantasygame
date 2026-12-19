shader_type spatial;
render_mode cull_disabled;

#include "res://assets/shaders/equipment_relief.gdshaderinc"

// COLOR.r = material code / 4, g = edge polish, b = contact light, a = batch variation.
// The two UV sets carry rest coordinates and the fourth component is reserved.
uniform sampler2D detail_noise : filter_linear_mipmap, repeat_enable;
uniform vec3 cloth_dye = vec3(0.177, 0.016, 0.015);
uniform vec3 lining_dye = vec3(0.026, 0.024, 0.023);
varying vec3 rest_position;
varying vec3 projection;

void vertex() {
	rest_position = vec3(UV, UV2.x);
	projection = CUSTOM0.xyz;
}

float grain(vec3 p, vec3 w) {
	return texture(detail_noise, p.yz).r * w.x
		+ texture(detail_noise, p.zx).r * w.y
		+ texture(detail_noise, p.xy).r * w.z;
}

void fragment() {
	vec3 w = projection * projection;
	w = w * w;
	w /= max(dot(w, vec3(1.0)), 0.00001);
	vec3 p = rest_position;
	float mottle = grain(p * 1.38, w);
	float fleck = grain(p * 7.9, w);
	float grit = grain(p * 28.3, w);
	float edge = min(COLOR.g * (0.44 + grit), 1.0);
	float weather = mottle * 0.40 + fleck * 0.36 + grit * 0.24 + (COLOR.a - 0.5) * 0.14;
	float oxide = smoothstep(0.393, 0.535, weather - edge * 0.21);
	float pit = smoothstep(0.62, 0.78, grit) * (0.36 + 0.64 * oxide);
	// Crumbling scales stand above the exposed metal at the corrosion front.
	float scale = oxide * (1.0 - oxide) * 4.0;
	float relief = 1.02 * mottle + 0.39 * fleck + 0.13 * grit;
	float kind = round(COLOR.r * 4.0);
	vec3 light = vec3(0.38, 0.34, 0.29);
	vec3 pigment = mix(vec3(0.065, 0.074, 0.085), light, edge * 0.79);
	vec3 rust = mix(vec3(0.064, 0.020, 0.011), vec3(0.350, 0.102, 0.023),
		smoothstep(0.43, 0.73, weather + 0.12 * (fleck - 0.5)));
	pigment = mix(pigment, rust, oxide);
	float rough = mix(0.48 - edge * 0.23, 0.88, oxide);
	float metal = mix(0.86, 0.04, oxide);

	if (kind == 0.0) {
		pigment += vec3(0.088, 0.032, 0.007) * scale * (1.0 - pit);
		relief += oxide * 0.38 + scale * 0.12 - pit * 0.36;
		rough -= edge * (1.0 - oxide) * 0.04;
	} else if (kind == 1.0) { // Copper alloy fittings with islands of verdigris.
		float stain = smoothstep(0.54, 0.64, weather - edge * 0.18);
		pigment = mix(vec3(0.235, 0.105, 0.031), vec3(0.66, 0.42, 0.17), edge);
		pigment = mix(pigment, vec3(0.03, 0.106, 0.076), stain);
		rough = 0.48 - edge * 0.15 + stain * 0.36;
		metal = 0.82 - 0.75 * stain;
		relief += 0.18 * stain - pit * 0.12;
	} else if (kind > 1.5) {
		pigment = vec3(0.040, 0.019, 0.013); // Hide
		if (kind == 3.0) {
			pigment = cloth_dye;
		} else if (kind == 4.0) {
			pigment = lining_dye;
		}
		pigment = mix(pigment, vec3(0.283, 0.158, 0.074), edge * smoothstep(0.32, 0.75, fleck));
		rough = (kind == 2.0 ? 0.66 : 0.9) - 0.17 * edge;
		metal = 0.0;
		relief *= 0.42;
	}

	NORMAL = equipment_normal(VERTEX, NORMAL, relief);
	ALBEDO = pigment * COLOR.b * (0.32 + 0.6 * fleck + 0.76 * grit) * (1.0 - pit * 0.67);
	METALLIC = metal;
	ROUGHNESS = clamp(rough + (grit - 0.5) * 0.24, 0.18, 1.0);
}
