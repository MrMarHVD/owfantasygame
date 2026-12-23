shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

varying float age;
varying flat float seed;

void vertex() {
	seed = COLOR.r;
	bool spark = seed > 0.44;
	float t = fract(TIME * (spark ? 0.78 : 0.49) + seed * 7.71);
	age = t;
	float angle = seed * 127.0 - TIME * 1.8 + t * 2.0;
	vec2 curl = vec2(cos(angle), sin(angle)) * (0.064 + t * 0.075);
	vec3 puff = vec3(curl.x, 0.012 + t * (0.34 + seed * 0.44), curl.y);
	float radius = spark ? 0.009 : 0.062 + t * 0.104;
	vec4 pos = MODELVIEW_MATRIX * vec4(puff, 1.0);
	pos.xy += UV * radius;
	POSITION = PROJECTION_MATRIX * pos;
}

void fragment() {
	float falloff = max(0.0, 1.0 - dot(UV, UV));
	bool spark = seed > 0.44;
	ALBEDO = spark ? vec3(1.3, 0.94, 3.6) : vec3(0.46, 0.33, 1.0);
	ALPHA = falloff * falloff * sin(PI * age) * (spark ? 0.93 : 0.13);
}
