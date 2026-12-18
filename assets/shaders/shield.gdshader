shader_type spatial;

// Use hand-local coordinates even while the shield is tumbling on the ground.
uniform sampler2D emblem : filter_linear_mipmap_anisotropic, repeat_disable;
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

	// Gold leaf and bone-white feathers on two shades of teal lacquer.
	vec3 mark = texture(emblem, vec2(0.5,350.0/840.0) + board.xy/vec2(0.64,-0.84)).rgb;
	float split = smoothstep(-0.001,0.001, board.x);
	vec3 enamel = mix(vec3(0.010,0.054,0.080), vec3(0.013,0.113,0.133), split);
	enamel = mix(enamel, vec3(0.86,0.48,0.118), mark.r);
	enamel = mix(enamel, vec3(0.84,0.79,0.60), mark.g);
	enamel = mix(enamel, vec3(0.007,0.014,0.022), mark.b);
	enamel *= 1.0 + 0.34*cloud + 0.23*fibre + 0.25*pore;

	// The crown of the curved field is 100 mm ahead of the grip.
	float front = step(0.10 - 0.57*board.x*board.x, board.z);
	float wear = smoothstep(0.37,0.52,abs(pore + cloud*0.35 + fibre*0.24));
	float paint = front * (1.0-wear);
	ALBEDO = mix(oak,enamel,paint) * (1.0-seam*(0.88-0.60*paint));
	ROUGHNESS = mix(0.76,0.52 - 0.20*mark.r,paint) + pore*0.16;
	METALLIC = 0.67 * mark.r * paint;
}
