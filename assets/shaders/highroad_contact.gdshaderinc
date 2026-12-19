// One linear sample shared by road and ground. R contact occlusion, G leaf
// mould, B mineral margins, A available moisture. The border fades to zero.
uniform sampler2D contact_map : hint_default_black, filter_linear_mipmap, repeat_disable;

vec4 highroad_contact(vec2 xz) {
	vec2 uv = (xz + vec2(96.0, 96.0)) / vec2(192.0, 432.0);
	vec2 rim = min(uv, 1.0 - uv) * vec2(192.0, 432.0);
	return texture(contact_map, uv) * smoothstep(0.0, 5.0, min(rim.x, rim.y));
}
