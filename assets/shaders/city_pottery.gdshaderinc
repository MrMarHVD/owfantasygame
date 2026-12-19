// The ceramic swatches follow the foliage cards in CityPaint.COLORS.
const int BISQUE = 45;
const int INK = 51;

// A fixed projection keeps the glaze stationary around a curved shoulder.
// Suppress fine throwing lines below the pixel footprint.
void pottery(int id, vec3 position_m, vec3 n, sampler2D flecks, float neutral,
		inout vec3 color, out float roughness, inout vec2 relief) {
	vec2 clay = position_m.xy + position_m.z * vec2(0.73, -0.39);
	float fleck = texture(flecks, clay * 2.4).g - neutral;
	float ridges = sin(590.0 * position_m.y + fleck * 2.0)
		* (1.0 - smoothstep(0.001, 0.005, fwidth(position_m.y)));
	float raw = id == BISQUE ? 1.0 : 0.0;
	color *= 1.0 + (0.28 + 0.36 * raw) * fleck + 0.026 * ridges;
	roughness = 0.25 + raw * 0.32 + clamp(fleck * 0.35, -0.06, 0.14);
	relief.y = (0.025 + 0.026 * raw) * ridges * (1.0 - abs(n.y));
}
