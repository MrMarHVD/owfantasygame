shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// The peduncle stays attached. Wind reaches the hanging tips first.
void vertex() {
	float depth = max(0.0, -VERTEX.y);
	float phase = dot(MODEL_MATRIX[3].xz, vec2(0.86, 0.47));
	float gust = sin(TIME * 1.85 + phase) + 0.34 * sin(TIME * 3.2 + VERTEX.y * 2.0 + phase);
	VERTEX.x += 0.044 * depth * depth * gust;
	VERTEX.z += 0.017 * depth * sin(TIME * 2.4 - phase);
}

void fragment() {
	float edge = smoothstep(0.55, 1.0, UV.y);
	// Pale margins, darker radial veins and an ivory nectar guide.
	float vein = pow(0.5 + 0.5 * cos(UV.x * 23.0 + UV.y), 9.0);
	vec3 pigment = COLOR.rgb * (1.0 - 0.095 * vein);
	float guide = (1.0 - smoothstep(0.2, 0.43, abs(UV.x))) * (1.0 - smoothstep(0.08, 0.4, UV.y));
	ALBEDO = mix(pigment, vec3(1.0, 0.76, 0.4), guide * 0.8 * UV2.x);
	ROUGHNESS = 0.65;
	SPECULAR = 0.21;
	BACKLIGHT = ALBEDO * (0.28 + edge * 0.35);
}
