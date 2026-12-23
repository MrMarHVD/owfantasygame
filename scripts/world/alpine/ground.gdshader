shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec2 terrain_shadow_fade = vec2(210.0, 262.0);
#define ALPINE_BANKS
#include "res://assets/shaders/mountain_ground.gdshaderinc"
