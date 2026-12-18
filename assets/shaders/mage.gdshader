shader_type spatial;
render_mode cull_disabled;

#include "res://assets/shaders/equipment_relief.gdshaderinc"

// Material swatches in linear light. UVs are distances along the cut in
// millimetres. UV2 stores the distance to the nearest embroidered selvedge.
uniform sampler2D detail_noise : filter_linear_mipmap, repeat_enable;
const vec3 PIGMENT[8] = {
	vec3(0.021, 0.018, 0.053), vec3(0.094, 0.036, 0.188), vec3(0.407, 0.205, 0.049),
	vec3(0.019, 0.012, 0.025), vec3(0.006, 0.004, 0.013), vec3(0.79, 0.48, 0.16),
	vec3(0.43, 0.084, 0.95), vec3(0.042, 0.034, 0.112)
};

// A braid of mirrored lozenges, knots and two narrow couched threads.
float embroidery(vec2 p, float span) {
	float lozenge = abs(fract(p.x/24.0) - 0.5) * 12.0 + abs(p.y - 10.0);
	float thread = min(abs(lozenge-5.7), min(lozenge-0.6, abs(abs(p.y-10.0)-8.0)));
	float tolerance = max(0.25, span*0.37);
	return (1.0-smoothstep(0.45-tolerance, 0.83+tolerance, thread))
			* (1.0-smoothstep(2.0, 10.0, span));
}

void fragment() {
	int kind = clamp(int(round(COLOR.r*10.0)), 0, 7);
	vec3 base = PIGMENT[kind];
	float broad = texture(detail_noise, UV*0.0027).r;
	float grit = texture(detail_noise, UV*0.026).r;
	float span = length(fwidth(UV));
	float weave = sin(UV.x*4.7)*sin(UV.y*4.5)*(1.0-smoothstep(0.3, 1.6, span));
	float raised = embroidery(UV2, span);
	float relief = 0.0;
	float patina = smoothstep(0.52, 0.72, broad*0.6+grit*0.4);
	float metal = (kind == 2 || kind == 5) ? 1.0 : 0.0;
	if (kind == 6) {
		EMISSION = base * (0.22 + 0.26*grit);
		ROUGHNESS = 0.16;
	} else {
		float rim = 1.0 - abs(dot(NORMAL, VIEW));
		float sheen = rim * rim * rim;
		// The thread stands proud of the cloth but settles into the old
		// oxidised gold. Keep a woven highlight between embroidered bands.
		relief = raised * 0.44 + (0.061 * weave + 0.12 * grit) * (1.0 - metal)
				+ broad * 0.39 - patina * metal * 0.16;
		base = mix(base*(1.0+sheen*0.56+weave*0.12), PIGMENT[5]*0.78, raised);
		metal = max(metal, raised);
		base = mix(base, vec3(0.118, 0.082, 0.045), metal*patina*0.65);
		ROUGHNESS = mix(kind == 3 ? 0.56 : 0.84, 0.32 + patina*0.33, metal)
				+ (grit - 0.5) * 0.13 - raised * 0.06;
	}
	METALLIC = metal*0.75;
	AO = COLOR.g;
	ALBEDO = base * COLOR.g * (0.61+broad*0.42+grit*0.36);
	NORMAL = equipment_normal(VERTEX, NORMAL, relief);
	if (!FRONT_FACING) {
		ALBEDO *= 0.44;
	}
}
