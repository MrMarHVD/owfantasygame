shader_type spatial;
// Ignore foliage depth. The spell separately tests solid terrain and props.
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, fog_disabled;
const bool marker = true;
#include "res://assets/shaders/magic/second_sight_lens.gdshaderinc"
