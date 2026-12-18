shader_type spatial;
// Cornea / tear film over the eyeball: additive, reflection-only shell. ALBEDO is black,
// so only the specular highlights and environment reflections are added on top of the
// eye (the wet glint that makes eyes look alive). Vertex colour does not apply.
// fog_disabled: an additive pass would otherwise add the fog colour and turn the eye milky.
render_mode blend_add, depth_draw_never, cull_back, fog_disabled;

uniform float roughness : hint_range(0.0, 1.0) = 0.04;
uniform float strength : hint_range(0.0, 4.0) = 1.0;

varying float film_visibility;
varying float focus;

void vertex() {
	// The frontal cap rises 0.6 mm above the eye. Its normal bends away
	// from the gaze axis (UV is the projection onto the iris plane).
	vec2 radial = 2.0 * UV - 1.0;
	float bend = 0.30 * (1.0 - smoothstep(0.42, 0.58, UV2.x));
	NORMAL = normalize(NORMAL + bend * vec3(-radial.x, radial.y, 0.0));
}

void fragment() {
	// Use the angular footprint to broaden and dim a subpixel catchlight
	// instead of letting it sparkle when the camera moves.
	vec3 spread = fwidth(NORMAL);
	focus = 1.0 / (1.0 + 24.0 * dot(spread, spread));
	film_visibility = strength * (1.0 - 0.75 * smoothstep(0.60, 0.77, UV.y));
	ALBEDO = vec3(0.0);
	ROUGHNESS = mix(0.20, roughness, focus);
	SPECULAR = 0.5 * film_visibility;
	METALLIC = 0.0;
	ALPHA = 1.0;
}

// A finite highlight remains visible even when the light source projects to
// less than a pixel. Follow the actual light and fade under the upper lid.
void light() {
	vec3 half_vector = normalize(LIGHT + VIEW);
	float alignment = clamp(dot(NORMAL, half_vector), 0.0, 1.0);
	float glint = focus * pow(alignment, 35.0 + 615.0 * focus) + 0.08 * pow(alignment, 90.0);
	SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * film_visibility * glint * max(dot(NORMAL, LIGHT), 0.0);
}
