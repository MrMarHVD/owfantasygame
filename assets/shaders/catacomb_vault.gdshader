shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// Project in metres. A single stratum of damp, lichen and smoke crosses
// individual courses, the fragments of the old floor and the carved ribs.
uniform sampler2D stone : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D cut : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grit : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D noise_field : repeat_enable, filter_linear_mipmap;
varying vec3 point;
varying vec3 face;
varying flat vec2 offset;

void vertex() {
	point = VERTEX;
	face = NORMAL;
	offset = MODEL_MATRIX[3].xz * 0.189;
	// Bleach the disparate slate faces toward one local bed of stone.
	float grey = dot(COLOR.rgb, vec3(0.33333));
	COLOR.rgb = mix(COLOR.rgb, grey * vec3(0.85, 0.83, 0.80), 0.57);
}

void fragment() {
	vec3 n = normalize(face);
	vec3 u = abs(n.y) > 0.82 ? vec3(1, 0, 0) : normalize(vec3(n.z, 0, -n.x));
	vec3 v = cross(n, u);
	vec2 uv = vec2(dot(u, point), dot(v, point)) + offset;
	vec2 panel = uv + dot(point, n) * vec2(0.4, -0.57);
	vec2 rock_uv = panel * 0.52;
	vec3 tint = pow(COLOR.rgb, vec3(2.2));
	// Anchor long water trails to the room so cracks and bevels do not
	// interrupt the stain. Shorter blooms break through the flow at its edge.
	vec2 run = vec2(point.x + point.z, point.y) + offset;
	vec2 projection = mix(run, point.xz + offset, smoothstep(0.58, 0.87, abs(n.y)));
	float mineral = texture(noise_field, projection * vec2(0.37, 0.068)).r;
	float bloom = texture(noise_field, projection * 1.17).r;
	float lime = smoothstep(0.59, 0.87, mineral * 0.58 + bloom * 0.42);
	float pore = texture(noise_field, panel * 2.3).r;
	vec3 scan = texture(stone, rock_uv).rgb;
	float grain = dot(scan, vec3(0.29, 0.55, 0.16));
	float film = smoothstep(0.47, 0.71, mineral * 0.68 + pore * 0.32);
	float foot = 1.0 - smoothstep(0.0, 0.82, point.y + 0.55 * (pore - 0.50));
	vec2 span = abs(point.xz);
	float edge = smoothstep(5.11, 6.08, max(span.x, span.y));
	if (max(span.x, span.y) > 6.08 && min(span.x, span.y) < 1.75) {
		edge = smoothstep(1.15, 1.71, min(span.x, span.y));
	}
	float stain = clamp(foot * 0.38 + film * 0.68 + edge * 0.21, 0.0, 1.0);
	// Narrow iron seepage rusts around the old breaks, lengthening down
	// the wall. Richer green moss holds in the damp pockets near the floor.
	float streak = texture(noise_field, projection * vec2(1.05, 0.14)).r;
	float fleck = mix(pore, grain, 0.17);
	float iron = smoothstep(0.565, 0.703, 0.55 * streak + 0.23 * mineral + 0.22 * fleck);
	float moss = smoothstep(0.49, 0.663, bloom * 0.33 + mineral * 0.43 + fleck * 0.24);
	moss *= clamp(foot * (edge + 0.16) + 0.24 * film, 0.0, 1.0);
	vec3 patina = mix(vec3(0.034, 0.040, 0.032), vec3(0.097, 0.063, 0.019), streak);
	vec3 weathered = tint * (0.54 + 1.64 * grain) * (0.72 + 0.55 * pore);
	weathered *= 0.83 + 0.32 * bloom;
	weathered *= 1.0 - 0.34 * smoothstep(3.6, 6.6, point.y);
	vec3 surface = mix(weathered, patina, stain * 0.76);
	surface = mix(surface, vec3(0.173, 0.044, 0.014) * (0.48 + grain * 1.7), iron * 0.78);
	surface = mix(surface, vec3(0.37, 0.31, 0.24), lime * 0.44);
	surface = mix(surface, vec3(0.052, 0.077, 0.024) * (0.26 + fleck), moss * 0.95);
	ALBEDO = surface * (1.0 - edge * foot * 0.57);
	ROUGHNESS = clamp(0.65 + 0.31 * pore - 0.23 * film + 0.16 * moss, 0.23, 0.98);
	vec2 relief = texture(cut, rock_uv).rg * 2.0 - 1.0;
	relief += (texture(grit, panel * 1.36).rg * 2.0 - 1.0) * 0.42;
	vec3 bumped = normalize(n + (u * relief.x + v * relief.y) * (0.87 + 0.41 * moss));
	NORMAL = mat3(VIEW_MATRIX) * (mat3(MODEL_MATRIX) * (FRONT_FACING ? bumped : -bumped));
}
