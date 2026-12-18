shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// World projections join the angular faces at any scale. Vertex red carries
// occlusion in the broken lip, green carries a mineral tint per block.
uniform sampler2D stone : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rough : hint_roughness_r, filter_linear_mipmap, repeat_enable;
varying vec3 world;
varying vec3 face;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	// Restore broken planes in the smoothed mesh and keep the moss and
	// projected textures aligned with the slope of each fracture.
	vec3 plane = normalize(cross(dFdx(world), dFdy(world)));
	vec3 n = normalize(face + plane * sign(dot(plane, face)) * 0.76);
	vec3 w = n * n;
	w = w * w * w;
	w /= w.x + w.y + w.z;
	vec3 p = world * 0.38;
	vec3 rock = texture(stone, p.zy).rgb * w.x
		+ texture(stone, p.xz).rgb * w.y + texture(stone, p.xy).rgb * w.z;

	// A second, oblique grain stains the whole exposure in one direction.
	vec2 strata = vec2(dot(p.xz, vec2(0.81, 0.62)), p.y + dot(p.xz, vec2(0.09, -0.15)));
	float vent = texture(stone, strata * vec2(0.23, 0.34)).r;
	float mineral = texture(stone, strata * vec2(0.31, 2.2) + vent * 0.15).r;
	float fleck = smoothstep(0.20, 0.33, mineral) * (1.0 - abs(n.y));
	vec3 tone = mix(vec3(0.68, 0.78, 0.91), vec3(1.13, 0.92, 0.77), COLOR.g);
	vec3 base = mix(rock, vec3(dot(rock, vec3(0.26, 0.60, 0.14))), 0.41) * tone;
	base = mix(base, vec3(0.38, 0.33, 0.23), fleck * 0.47);
	float lichen = smoothstep(0.04, 0.12, rock.g - rock.b) * smoothstep(0.05, 0.21, vent);
	float moss = smoothstep(0.49, 0.99, n.y + (vent - 0.16) * 2.8 + lichen * 0.36);
	base += vec3(0.071, 0.065, 0.019) * lichen;
	base = mix(base, vec3(0.082, 0.119, 0.029) * (0.39 + rock.g * 3.8), 0.87 * moss);

	float detail = 1.0 - smoothstep(31.0, 71.0, length(world - CAMERA_POSITION_WORLD));
	vec3 dx = dFdx(p);
	vec3 dy = dFdy(p);
	float grain = 0.84;
	if (detail > 0.0) {
		vec2 x = textureGrad(relief, p.zy, dx.zy, dy.zy).rg;
		vec2 y = textureGrad(relief, p.xz, dx.xz, dy.xz).rg;
		vec2 z = textureGrad(relief, p.xy, dx.xy, dy.xy).rg;
		vec2 unpack = vec2(2.0, -2.0);
		vec3 bump = vec3((x - 0.5) * unpack, 0.0).zyx * w.x
			+ vec3((y - 0.5) * unpack, 0.0).xzy * w.y
			+ vec3((z - 0.5) * unpack, 0.0) * w.z;
		n = normalize(n + detail * (bump - n * dot(n, bump)));
		grain = mix(grain, textureGrad(rough, p.zy, dx.zy, dy.zy).r * w.x
			+ textureGrad(rough, p.xz, dx.xz, dy.xz).r * w.y
			+ textureGrad(rough, p.xy, dx.xy, dy.xy).r * w.z, detail);
	}
	float damp = (1.0 - smoothstep(0.2, 0.85, COLOR.b)) * (1.0 - moss);
	ALBEDO = base * COLOR.r * (1.0 - 0.27 * damp);
	ROUGHNESS = clamp(grain - 0.17 * damp + moss * 0.15, 0.42, 0.96);
	SPECULAR = 0.32;
	NORMAL = normalize(mat3(VIEW_MATRIX) * n);
}
