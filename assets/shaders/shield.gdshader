shader_type spatial;

// Use hand-local coordinates even while the shield is tumbling on the ground.
uniform sampler2D grain : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 board;

void vertex() {
	board = VERTEX;
}

void fragment() {
	// Seven planks. Slightly misaligned fibres and narrow seams read from behind.
	float plank = board.x * 12.0 + 3.5;
	float id = floor(plank);
	float joint = min(fract(plank), 1.0-fract(plank));
	float aa = clamp(fwidth(plank), 0.002, 0.25);
	float seam = (1.0-smoothstep(0.0, 0.012+aa, joint)) * (0.012/(0.012+aa));
	float cloud = texture(grain, board.xy * 0.51).r - 0.5;
	vec2 uv = board.xy * vec2(4.0,0.33) + id*0.37;
	uv.x += cloud*0.09;
	float fibre = texture(grain, uv).r - 0.5;
	float pore = texture(grain, uv*6.9).r - 0.5;
	vec3 oak = vec3(0.215,0.083,0.037) * (1.0 + 0.14*sin(id*4.0) + 0.39*cloud + 0.64*fibre + 0.33*pore);

	// A continuous hide covers the face. The rolled edge darkens where
	// the rim presses against it, as does the seat of the steel boss.
	float x = abs(board.x);
	float top = 0.319 - 0.24*x;
	float bottom = -0.434 + 0.75*x + 1.44*x*x + 0.18*pow(x/0.285, 9.0);
	float margin = min(0.285-x, min(top-board.y, board.y-bottom));
	float rim = 1.0 - smoothstep(0.0, 0.032, margin);
	float seat = 1.0 - smoothstep(0.093, 0.117, length(board.xy));
	float pebble = texture(grain, board.xy * 23.0).r - 0.5;
	float patina = texture(grain, board.xy * 1.7).r - 0.5;
	float wear = smoothstep(0.24, 0.44, patina + pebble * 0.22);
	vec3 hide = mix(vec3(0.258, 0.086, 0.031), vec3(0.39, 0.175, 0.069), wear);
	hide *= (1.0 + cloud*0.42 + patina*0.49 + pebble*0.27) * (1.0 - 0.46*rim - 0.52*seat);

	float front = step(0.10 - 0.57*board.x*board.x, board.z);
	ALBEDO = mix(oak * (1.0-seam*0.88), hide, front);
	ROUGHNESS = mix(0.76 + pore*0.16, 0.62 + pebble*0.23 - 0.11*wear, front);
}
