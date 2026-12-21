shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Old flows accumulate pale ash and oxides. Only newly exposed fractures
// near Davimishi reveal molten rock through the chilled crust.
uniform sampler2D stone : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D fracture : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D macro_noise : filter_linear_mipmap, repeat_enable;
uniform float heat = 0.0;
varying vec3 world;
varying vec3 face;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 n = normalize(face);
	vec3 w = n * n;
	w *= w * w;
	w /= w.x + w.y + w.z;
	vec2 uv = world.xz + world.y * vec2(-0.31, 0.47);
	float soot = texture(macro_noise, uv * 0.073).r;
	float speck = texture(macro_noise, uv * 0.42).r;
	vec3 p = world * 0.53;
	vec3 albedo = texture(stone, p.zy).rgb * w.x + texture(stone, p.xz).rgb * w.y
			+ texture(stone, p.xy).rgb * w.z;
	vec3 q = (world + vec3(0.13, 0.32, -0.26) * (soot - 0.5)) * 0.14;
	vec4 a = texture(fracture, q.zy);
	vec4 b = texture(fracture, q.xz);
	vec4 c = texture(fracture, q.xy);
	vec4 faults = a * w.x + b * w.y + c * w.z;
	vec2 x = a.rg + texture(relief, p.zy).rg - 1.0;
	vec2 y = b.rg + texture(relief, p.xz).rg - 1.0;
	vec2 z = c.rg + texture(relief, p.xy).rg - 1.0;
	vec3 bump = vec3(0., x.yx) * w.x + vec3(y.x, 0., y.y) * w.y + vec3(z, 0.) * w.z;
	float iron = smoothstep(0.54, 0.92, faults.a * 0.55 + speck * 0.3 + COLOR.g * 0.37);
	float ash = smoothstep(0.72, 1.25, n.y + speck * 0.57 - soot * 0.39);
	vec3 basalt = mix(vec3(0.21, 0.22, 0.245), vec3(0.61, 0.25, 0.16), iron);
	vec3 powder = mix(vec3(0.79, 0.69, 0.57), vec3(0.37, 0.28, 0.23), heat);
	float opening = 1.0 - smoothstep(0.14, 0.59, faults.b);
	float pulse = 0.94 + 0.06 * sin(TIME * 1.7 + soot * 14.0);
	float ember = heat * opening * smoothstep(0.23, 0.55, soot + 0.18 * (speck - COLOR.b));
	EMISSION = vec3(4.5, 0.29 + 0.92 * ember, 0.045) * ember * pulse;
	AO = faults.b * COLOR.r;
	ALBEDO = albedo * mix(basalt, powder, ash) * (0.48 + 0.52 * AO);
	ROUGHNESS = mix(0.55 + speck * 0.22, 0.96, ash);
	NORMAL = normalize(mat3(VIEW_MATRIX) * (n + bump - n * dot(n, bump)));
}
