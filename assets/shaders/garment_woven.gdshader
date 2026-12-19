shader_type spatial;
render_mode cull_disabled;

// UV stores metres across and along the band, including the plain cloth beyond it.
uniform sampler2D weave : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
#define WOVEN_BAND
#include "res://assets/shaders/garment.gdshaderinc"
