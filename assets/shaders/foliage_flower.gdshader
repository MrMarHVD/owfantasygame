shader_type spatial;
// Small wildflowers: vertex-coloured petals and stems (no textures), wind
// sway increasing with height, translucent petals, and a per-vertex distance
// fade that shrinks flowers into the grass instead of popping.
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

#include "res://assets/shaders/foliage_wind.gdshaderinc"

uniform float fade_start = 40.0;
uniform float fade_end = 65.0;
uniform float translucency : hint_range(0.0, 2.0) = 0.35;

void vertex() {
	// Flowers keep their colour in COLOR, so the wind weights come from UVs:
	// UV2.x = bend in metres, UV2.y = sway weight, UV.x = phase.
	vec4 wind_data = vec4(UV2.y, 0.0, UV.x, 1.0);
	VERTEX = apply_wind(VERTEX, NORMAL, wind_data, UV2, MODEL_MATRIX, TIME);
	vec3 world_vertex = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float distance_to_camera = length(world_vertex - CAMERA_POSITION_WORLD);
	float fade = 1.0 - smoothstep(fade_start, fade_end, distance_to_camera);
	VERTEX.y *= fade;
}

void fragment() {
	ALBEDO = COLOR.rgb;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	ROUGHNESS = 0.7;
	SPECULAR = 0.25;
	AO = COLOR.a;
	AO_LIGHT_AFFECT = 0.3;
	BACKLIGHT = COLOR.rgb * translucency;
}
