shader_type spatial;
render_mode unshaded, fog_disabled;

// The island's depth fog saturates before the far shore. Preserve the blue
// shadows of the upper divide while sea haze fills the low valleys.
uniform sampler2D fracture : filter_linear_mipmap, repeat_enable;
varying vec3 point;
varying vec3 face;

void vertex() {
	point = VERTEX;
	face = NORMAL;
}

void fragment() {
	vec2 bed = vec2(point.x, point.y + point.x * .25 - point.z * .35);
	vec4 joint = texture(fracture, bed / 610.0);
	vec4 shale = texture(fracture, bed / 175.0);
	vec2 crack = joint.rg - .5 + .55 * (shale.rg - .5);
	vec3 n = normalize(face + vec3(crack, 0.0) * .82);
	float sun = max(dot(n, normalize(vec3(.81, .34, .49))), 0.0);
	sun = smoothstep(.56, 1.0, sun) * (1.0 - smoothstep(.09, .85, COLOR.r));

	float altitude = point.y + 115.0 * (joint.a - .5) + 46.0 * (shale.a - .5);
	float rock = smoothstep(320.0, 475.0, altitude + 215.0 * (1.0 - n.y));
	float snow = smoothstep(549.0, 635.0, altitude) * smoothstep(.69, .92, n.y);
	vec3 stone = mix(vec3(.122, .145, .068), vec3(.33, .28, .24), rock);
	stone *= .60 + joint.b * .50 + shale.b * .27;
	vec3 diffuse = mix(stone, vec3(1.24, 1.31, 1.55), snow);
	vec3 light = vec3(.069, .105, .19) + snow * vec3(.26, .34, .56) + vec3(1.94, 1.31, .80) * sun;
	float range_m = distance(point, CAMERA_POSITION_WORLD);
	float air = smoothstep(1100.0, 4600.0, range_m);
	float mist = (1.0 - smoothstep(0.0, 330.0, altitude))
		* (.58 + .42 * smoothstep(550.0, 1700.0, range_m));
	vec3 haze = mix(vec3(.21, .29, .50), vec3(.43, .47, .52), mist);
	ALBEDO = mix(diffuse * light, haze, .17 + .30 * air + .42 * mist);
}
