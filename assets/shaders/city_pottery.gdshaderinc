// The ceramic swatches follow the foliage cards in CityPaint.COLORS.
const int BISQUE = 45;
const int INK = 51;

// Cross two fixed projections so the glaze wraps the shoulder without a UV seam.
void pottery(int id, vec3 position_m, vec3 n, sampler2D flecks, float neutral,
		inout vec3 color, out float roughness, inout vec2 relief) {
	vec2 clay = position_m.xy + position_m.z * vec2(0.73, -0.39);
	float fleck = texture(flecks, clay * 2.4).g - neutral;
	vec2 flow = vec2(position_m.z - position_m.x * .58, position_m.y);
	float wash = texture(flecks, flow * vec2(1.76, .38)).g - neutral;
	float ridges = sin(590.0 * position_m.y + fleck * 2.0)
		* (1.0 - smoothstep(0.001, 0.005, fwidth(position_m.y)));
	float raw = id == BISQUE ? 1.0 : 0.0;
	// Runny glaze darkens in the grooves. Exposed ridges and upward-facing
	// rims lose their gloss first. Unglazed clay retains the kiln speckles.
	float pool = (1.0 - raw) * smoothstep(.014, .17, -wash - .04 * ridges);
	float rub = (1.0 - raw) * smoothstep(.085, .23, wash + .054 * ridges + .055 * max(n.y, 0.0));
	float spot = smoothstep(.135, .19, -fleck - .18 * wash);
	color *= 1.0 + (.28 + .36 * raw) * fleck + .026 * ridges - .19 * pool;
	color = mix(color, vec3(.43, .27, .143), .15 * rub);
	color = mix(color, vec3(.039, .014, .006), (.33 + .15 * raw) * spot);
	roughness = .25 + raw * .32 + clamp(fleck * .35, -.06, .14) - .06 * pool + .19 * rub + .09 * spot;
	relief.y = (0.025 + 0.026 * raw) * ridges * (1.0 - abs(n.y));
}
