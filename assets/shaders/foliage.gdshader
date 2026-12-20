shader_type spatial;
// Leaf-cluster cards for trees and bushes: alpha-tested, double sided,
// bent (canopy-spherical) normals kept on both faces and perturbed per leaf by
// a baked normal map, canopy-depth AO, natural per-tree / per-card colour
// variation, view-dependent translucency, mild waxy sheen and wind sway.
render_mode cull_disabled, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;
#include "res://assets/shaders/foliage_light.gdshaderinc"

#include "res://assets/shaders/foliage_wind.gdshaderinc"
#include "res://assets/shaders/vegetation_lod_fade.gdshaderinc"

uniform sampler2D leaf_texture : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D leaf_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;

#include "res://assets/shaders/foliage_card.gdshaderinc"
