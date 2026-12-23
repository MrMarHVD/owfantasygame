// CityPaint.WOOL follows the ceramic swatches. Each house's dye selects
// the repeat and yarn spacing. Mesh coordinates keep wear on the fabric.
const int INDIGO = 52, OCHRE = 57;

void woven_cloth(int id, vec2 p, vec2 dx, vec2 dy, inout vec3 color, out float rough, out vec2 relief) {
	float footprint = max(length(dx), length(dy));
	vec2 offset = fract(float(id) * vec2(.618034, .414214));
	float dye = textureGrad(stains, p * .83 + offset, dx * .83, dy * .83).g;
	float nap = textureGrad(stains, p * 3.7 - offset, dx * 3.7, dy * 3.7).g;
	float stain = 1.0 - smoothstep(.043, .146, dye + .33 * (nap - .23));
	float worn = smoothstep(.23, .41, dye + .35 * (nap - .23));
	float thread = sin(p.x * 1910.0) * sin(p.y * 1520.0)
		* (1.0 - smoothstep(.0007, .0019, footprint));
	float twill = 0.0;
	if (id >= INDIGO) {
		// Stepped lozenges and little contrasting knots, broken up where
		// the pile has worn down. Resolve the weave only at arm's length.
		vec2 pitch = vec2(.136, .175) + .069 * offset;
		vec2 repeat_pos = p / pitch + offset + .043 * (nap - .23);
		repeat_pos.x += mod(floor(repeat_pos.y), 2.0) * .5;
		vec2 d = abs(fract(repeat_pos) - .5);
		float band = d.x + d.y;
		float aa = clamp(footprint / pitch.x, .005, .08);
		float knot = band - .086;
		if (offset.x > .66) {
			knot = max(min(d.x, d.y) - .028, max(d.x, d.y) - .17);
		} else if (offset.x > .33) {
			knot = abs(band - .165) - .023;
		}
		float line = min(abs(band - .342) - .026, knot);
		float ink = (1.0 - smoothstep(-aa, aa, line)) * (1.0 - smoothstep(.006, .03, footprint));
		color = mix(color, vec3(.73, .52, .29), ink * (.25 - .15 * worn));
		float warp = sin(p.x * 128.0);
		twill = sin(p.y * 404.0 + 4.5 * asin(clamp(warp, -.999, .999)))
			* (1.0 - smoothstep(.002, .007, footprint));
		color *= .82 + .75 * nap + .094 * twill;
	}
	color *= 1.0 + .16 * thread + .22 * worn;
	color *= mix(vec3(1.0), vec3(.77, .675, .58), stain);
	relief = vec2(.064 * thread, .055 * twill) * (1.0 - .65 * worn);
	rough = .95 - .12 * worn;
}
