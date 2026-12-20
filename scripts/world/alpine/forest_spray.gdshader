shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;
#include "res://assets/shaders/foliage_light.gdshaderinc"

#include "res://assets/shaders/foliage_wind.gdshaderinc"
#include "res://assets/shaders/vegetation_lod_fade.gdshaderinc"

uniform sampler2D leaf_texture : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D leaf_normal : hint_normal, filter_linear_mipmap, repeat_disable;

#define CONIFER_SPRAY
#include "res://assets/shaders/foliage_card.gdshaderinc"
