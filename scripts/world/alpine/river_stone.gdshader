shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D granite : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap, repeat_enable;

// A clipped stone leaves its MultiMesh but retains its original waterline and colour.
instance uniform vec4 stone_detail = vec4(0.0, 0.0, 0.0, -1.0);

varying vec3 position;
varying vec3 grain;
varying float waterline;

void vertex() {
	position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 offset = position - MODEL_MATRIX[3].xyz;
	// Track the local water plane, including the grade along rapids.
	vec4 data = stone_detail.a < 0.0 ? INSTANCE_CUSTOM : stone_detail;
	waterline = offset.y - data.r + offset.z * data.g;
	grain = mix(vec3(0.66, 0.80, 0.94), vec3(1.12, 0.92, 0.78), data.b);
	grain *= mix(0.60, 1.24, data.a);
}

void fragment() {
	vec3 n = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
	vec3 w = pow(abs(n), vec3(4.0));
	w /= w.x + w.y + w.z;
	vec3 p = position * 0.54;
	vec3 rock = texture(granite, p.zy).rgb * w.x
			+ texture(granite, p.xz).rgb * w.y
			+ texture(granite, p.xy).rgb * w.z;
	vec2 x = texture(relief, p.zy).rg - 0.5;
	vec2 y = texture(relief, p.xz).rg - 0.5;
	vec2 z = texture(relief, p.xy).rg - 0.5;
	vec3 bump = vec3(0.0, -x.y, x.x) * w.x + vec3(y.x, 0.0, -y.y) * w.y
			+ vec3(z.x, -z.y, 0.0) * w.z;
	// Pale quartz flecks and an irregular dark band left by high water.
	vec2 bedding = position.xz * vec2(0.26, 0.51) + position.y * vec2(1.3, 4.8);
	float grain_mask = texture(granite, bedding).g;
	float band = waterline + (rock.g - 0.14) * 0.67 + grain_mask * 0.18;
	float wet = 1.0 - smoothstep(0.17, 0.58, band);
	float splash = 1.0 - smoothstep(0.03, 0.22, band);
	rock *= 0.85 + 1.2 * grain_mask;
	rock += vec3(0.18, 0.17, 0.16) * smoothstep(0.31, 0.55, grain_mask);
	ALBEDO = mix(rock, vec3(rock.g), 0.54) * grain * (1.0 - 0.47 * wet - 0.19 * splash);
	ROUGHNESS = mix(0.83, 0.28 + rock.g * 0.32 - 0.13 * splash, wet);
	SPECULAR = 0.34;
	NORMAL = mat3(VIEW_MATRIX) * normalize(n + bump * (1.58 - 0.55 * wet));
}
