shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

// One card batch carries tumbling splinters, embers and billows of fine ash.
uniform float age;
uniform float burn_time;
uniform float height;
uniform float ground_y;
varying flat vec3 tint;
varying flat float opacity;
varying flat float grain;
varying flat float haze;

void vertex() {
	float id = float(INSTANCE_ID);
	float seed = fract(0.618034 * id + 0.021);
	float spin = fract(id * 0.31737 + 0.23);
	grain = fract(id * 0.13713);
	haze = step(0.92, grain);
	float shard = step(0.75, grain) - haze;
	vec3 source = MODEL_MATRIX[3].xyz;
	float zone = clamp((source.y - ground_y + 0.21) / (height + 0.42), 0.0, 1.0);
	float start = zone * burn_time + 0.095 * (spin - 0.5);
	float t = clamp((age - start) / (0.67 + 0.37 * seed), 0.0, 1.0);
	float angle = TAU * seed + t * (0.8 + spin * 1.34);
	float drift = (1.0 - exp(-t * 2.8)) * (0.28 + spin * 0.61);
	vec3 shift = vec3(cos(angle)*drift, (0.18 + 0.54*seed)*t, sin(angle)*drift);
	shift.y -= t*t * (0.96 + spin * 1.3 + 0.8*shard - haze);
	shift.xz += t * vec2(0.22, -0.12);
	vec3 center = (VIEW_MATRIX * vec4(source + shift, 1.0)).xyz;
	float size = 0.009 + spin*0.026 + shard*0.055 + haze*(0.15+0.26*t);
	vec2 card = VERTEX.xy * size * (1.0 - 0.64*t);
	float roll = TAU * (grain + t * (0.5 + 1.6*seed));
	card.x *= mix(0.15 + 0.7*abs(sin(roll)), 1.0, haze);
	center.xy += mat2(vec2(cos(roll),sin(roll)), vec2(-sin(roll),cos(roll))) * card;
	POSITION = PROJECTION_MATRIX * vec4(center, 1.0);
	opacity = smoothstep(0.0, 0.05, t) * (1.0 - smoothstep(0.48, 1.0, t));
	tint = mix(vec3(0.009,0.006,0.014),vec3(0.16,0.13,0.19),spin*spin);
	tint += vec3(1.25,0.36,2.0) * exp(-t * 12.0) * (0.1 + 1.7*seed);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float broken = 0.84 + 0.13*sin(5.0*p.x + 7.0*grain) + 0.08*sin(7.0*p.y);
	ALBEDO = tint;
	ALPHA = opacity * mix(1.0 - smoothstep(broken-0.09, broken, r), exp(-4.0*r*r)*0.18, haze);
}
