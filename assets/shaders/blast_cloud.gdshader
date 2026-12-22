shader_type spatial;
render_mode cull_disabled, depth_draw_never, specular_disabled;

uniform sampler2D turbulence : repeat_enable, filter_linear_mipmap;
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
instance uniform vec4 sediment : source_color;
instance uniform float age = 0.0;
instance uniform bool fiery = true;
varying flat float phase;
varying flat float opacity;
varying flat float dust;

void vertex() {
	dust = step(1.0, INSTANCE_CUSTOM.w);
	phase = fract(INSTANCE_CUSTOM.w);
	float radius = length(MODEL_MATRIX[0].xyz);
	float collapse = step(2.0, INSTANCE_CUSTOM.w);
	float progress = age * mix(1.0, 1.8, dust - collapse);
	float surge = 1.0 - exp(-mix(10.0, 6.0, dust) * age);
	vec3 centre = MODEL_MATRIX[3].xyz;
	centre += radius * INSTANCE_CUSTOM.xyz * (.04 + .96 * surge);
	centre += radius * vec3(.085, mix(.21 + phase * .19, .05, dust), -.038) * age;
	float size = mix(.96, .56, dust) * (.6 + .6 * phase);
	size *= .18 + .64 * surge + .42 * progress + collapse * (.62 - .18 * surge);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * radius * size,
			INV_VIEW_MATRIX[1] * radius * size, INV_VIEW_MATRIX[2] * radius * size, vec4(centre, 1.0));
	opacity = (1.0 - smoothstep(.22, 1.4 + .8 * phase, progress))
			* smoothstep(.11 * radius * size, .48 * radius * size, -MODELVIEW_MATRIX[3].z);
	if (opacity < .004) {
		VERTEX.xy = vec2(0.0);
	}
}

void fragment() {
	vec2 p = 2.0 * UV - 1.0;
	vec2 flow = .29 * p + vec2(phase * 3.0, phase + .22 * age);
	float eddy = texture(turbulence, flow).r - .5;
	vec2 curl = vec2(eddy, texture(turbulence, flow + .3).r - .5);
	float lobes = texture(turbulence, 2.31 * flow + .32 * curl - vec2(0., .15 * age)).r - .5;
	float ash = texture(turbulence, 6.21 * flow + .8 * curl).r - .5;
	float volume = .57 - length(p + .27 * curl) + .58 * eddy + .39 * lobes + .18 * ash;
	float density = smoothstep(-.17, .17, volume) * (1.0 - smoothstep(.73, 1.0, length(p)));
	float cooling = age * (1.47 + .86 * phase);
	float heat = volume + .47 + .84 * lobes + .31 * ash - cooling;
	float hot = (fiery ? 1.0 : 0.0) * (1.0 - dust) * smoothstep(.04, .34, heat);
	vec3 flame = mix(vec3(1.8, .06, .002), vec3(7., 1.48, .08), smoothstep(.21, .78, heat));
	flame += vec3(5., 6., 2.7) * smoothstep(.75, 1.21, heat);
	vec3 smoke = mix(vec3(.069, .061, .056), sediment.rgb, fiery ? dust : 1.);
	ALBEDO = smoke * clamp(.91 - .32 * p.y + lobes + eddy, .32, 1.52);
	EMISSION = hot * flame + vec3(7., 4., 1.2) * exp(-age * 32.) * (1.0 - dust);
	// Feather the expanding billows against the ground, cover and bodies.
	float depth = textureLod(scene_depth, SCREEN_UV, 0.0).r;
	vec4 surface = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	float gap = -surface.z / max(surface.w, .000001) + VERTEX.z;
	ALPHA = density * opacity * smoothstep(.0, .23, gap) * mix(.51 - .08 * dust, .95, hot);
}
