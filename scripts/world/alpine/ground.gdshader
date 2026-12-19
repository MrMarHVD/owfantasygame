shader_type spatial;

uniform sampler2D grass_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D gravel : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D macro_noise : filter_linear_mipmap, repeat_enable;

varying vec3 p;
varying vec3 face;

void vertex() {
	p = VERTEX;
	face = NORMAL;
}

void fragment() {
	vec2 slope_uv = p.xz + vec2(0.35, 0.72) * p.y;
	float region = texture(macro_noise, slope_uv * 0.008).r;
	float grain = texture(macro_noise, slope_uv * 0.098).r;
	float mottling = region * 0.65 + grain * 0.35;
	float canopy = COLOR.r;
	float bank = COLOR.g * 8.0 - 3.0;
	float gravel_band = 1.0 - smoothstep(0.38, 2.35, bank + 3.9 * (mottling - 0.5));
	float wet = 1.0 - smoothstep(-0.45, 0.84, bank + (grain - 0.5) * 0.42);
	vec3 n = normalize(face);
	float rock = smoothstep(0.115, 0.32, 1.0 - n.y + 0.33 * (mottling - 0.5));
	vec3 turf = texture(grass_albedo, p.xz * 0.29).rgb;
	vec3 duff = texture(dirt_albedo, p.xz * 0.31).rgb;
	vec3 pebbles = texture(gravel, p.xz * 0.51).rgb;
	vec3 w = pow(abs(n), vec3(5.0));
	w /= dot(w, vec3(1.0));
	vec3 granite = texture(rock_albedo, p.zy * 0.22).rgb * w.x
			+ texture(rock_albedo, p.xz * 0.22).rgb * w.y
			+ texture(rock_albedo, p.xy * 0.22).rgb * w.z;
	vec3 tint = mix(vec3(0.38, 0.75, 0.43), vec3(0.86, 1.11, 0.36), smoothstep(0.26, 0.77, region));
	vec3 pasture = mix(turf * tint, duff * 0.65, smoothstep(0.41, 0.88, canopy * (1.0 - mottling) + grain * 0.23));
	vec3 color = mix(pasture, granite * vec3(0.78, 0.82, 0.94), rock);
	color = mix(color, pebbles * vec3(0.64, 0.72, 0.78), gravel_band);
	ALBEDO = color * (0.61 + 0.78 * mottling) * (1.0 - 0.47 * wet) * (1.0 - 0.38 * canopy);
	ROUGHNESS = 0.91 - 0.54 * wet;
	vec2 bump = mix(texture(grass_normal, p.xz * 0.29).rg, texture(rock_normal, slope_uv * 0.22).rg, max(rock, gravel_band));
	vec3 perturbed = n + vec3(bump.x - 0.5, 0.0, 0.5 - bump.y) * (1.0 - smoothstep(8.0, 42.0, distance(p, CAMERA_POSITION_WORLD)));
	NORMAL = normalize(mat3(VIEW_MATRIX) * perturbed);
}
