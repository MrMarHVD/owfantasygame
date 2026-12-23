// Both the outer shell and interior partitions use the same house dye.
const int PLASTER = 58;
instance uniform float wall_seed = 0.0;

// Stagger each row of woodblock impressions. Small registration errors,
// missing ink and different leaf cuts break up the repeat.
float block_print(vec2 p, float aa, float chalk, float wash) {
	float pitch = .32 + .17 * fract(wall_seed * 13.7);
	vec2 grid = p / vec2(pitch, .36);
	grid.x += .5 * mod(floor(grid.y), 2.0);
	vec2 cell = floor(grid);
	float press = fract(52.982 * fract(dot(cell, vec2(.06711, .00584)) + wall_seed));
	vec2 q = fract(grid) - .5;
	q.x += (press - .5) * (.047 + .19 * q.y) + .045 * (chalk - .26);
	q.y += (press - .5) * .03;
	float stem = max(abs(q.x) - .009, abs(q.y + .039) - .24);
	vec2 leaf = vec2(abs(q.x), q.y);
	leaf.y -= step(-.073, leaf.y) * .166;
	leaf -= vec2(.102, -.132);
	float blade = length(vec2(leaf.x + leaf.y, (leaf.x - leaf.y) * (2.1 + wall_seed))) - .164;
	vec2 bud = vec2(abs(q.x), q.y - .205);
	float flower = min(length(bud * vec2(1.9, .82)) - .099,
			length((bud - vec2(.066, -.023)) * vec2(1.24, 1.0)) - .064);
	float mark = min(min(stem, blade), flower);
	if (wall_seed > .52) {
		float lattice = abs(abs(q.x) + abs(q.y) - .45) - .009;
		mark = min(mark, lattice);
	}
	float ink = smoothstep(.075, .29, wash + .36 * (chalk - .28));
	float filter_width = aa / .36;
	return (1.0 - smoothstep(-filter_width, filter_width, mark)) * ink * (.39 + .43 * press);
}

void limewash(vec2 p, vec2 dx, vec2 dy, sampler2D stains_map, sampler2D pores_map,
		inout vec3 color, out float rough, out vec2 relief) {
	vec2 offset = fract(wall_seed * vec2(7.67, 13.37));
	vec2 scale = vec2(.28, -.255);
	float wash = textureGrad(stains_map, p * scale + offset, dx * scale, dy * scale).g;
	float chalk = textureGrad(stains_map, p * .94 - offset, dx * .94, dy * .94).r;
	relief = (textureGrad(pores_map, p * .72, dx * .72, dy * .72).rg - .5) * .47;
	float flake = 1.0 - smoothstep(.06, .185, wash + .2 * (chalk - .29));
	float height = mod(p.y - .04, 3.35);
	float edge = min(height, abs(3.13 - height));
	float age = (1.0 - smoothstep(0.0, .52, edge)) * (1.15 - wash);
	float drift = .006 * sin(p.x * 2.6) + .004 * (chalk - .25);
	float y = height + drift;
	float aa = clamp(max(length(dx), length(dy)), .001, .04);
	float paint = 1.0 - smoothstep(.722 - aa, .722 + aa, y);
	// Clay, sage, smoke blue and honey grounds echo the colours in the rugs.
	vec3 pigment = vec3(.132, .203, .161);
	if (wall_seed < .25) {
		color = vec3(.501, .261, .163);
		pigment = vec3(.178, .079, .052);
	} else if (wall_seed < .5) {
		color = vec3(.332, .374, .233);
	} else if (wall_seed < .75) {
		color = vec3(.245, .343, .365);
		pigment = vec3(.075, .128, .169);
	}
	if (y > .795 && y < 2.637) {
		float print_mask = block_print(vec2(p.x, y) + offset, aa, chalk, wash);
		color = mix(color, pigment * .56, print_mask * .78);
	} else if (abs(y - 2.783) < .13 || abs(y - .744) < .03) {
		vec2 q = vec2(p.x * 16.0, y - 2.783);
		float stem = abs(q.y - .028 * sin(q.x));
		float leaf = length(vec2((fract(q.x / 3.141593) - .5) * .16,
			(q.y - .049 * sin(q.x)) * 2.6));
		float stripe = min(abs(abs(q.y) - .094), abs(y - .744));
		float line = min(min(stem - .005, stripe - .009), leaf - .044);
		paint = max(paint, 1.0 - smoothstep(-aa, aa, line));
		pigment = mix(pigment * .6, vec3(.396, .183, .075), step(.072, abs(q.y)));
	}
	color = mix(color, pigment, paint * (.91 - .54 * flake));
	color *= (.69 + .84 * wash + .38 * chalk) * (1.0 - .35 * age);
	color = mix(color, vec3(.315, .205, .127), flake * (.39 + age * .29));
	rough = .9 + .065 * flake;
}
