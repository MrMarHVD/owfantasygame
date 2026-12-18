// Model-local drift (x,z), turn lag and pose clock. All Aptyne materials
// use the same slots so that skin, toenails and boots move as one.
instance uniform vec4 cloth_flow = vec4(0.0);
// Spell lift, release impulse, life and speed.
instance uniform vec4 cloth_cast = vec4(0.0);

// Air and inertia deflection in local XZ, at the knee and the hem.
instance uniform vec4 cloth_gust = vec4(0.0);

mat2 cloth_yaw(float a) {
	float c = cos(a);
	float s = sin(a);
	return mat2(vec2(c, -s), vec2(s, c));
}

void aptyne_foot(inout vec3 p, inout vec3 n, inout vec3 t, inout vec3 b) {
	float side = sign(p.x);
	float phase = cloth_flow.w * 1.71 + side * 1.45;
	float alive = cloth_cast.z;
	float arc = sin(phase) * alive;
	vec3 ankle = vec3(side * 0.178, 0.11, side < 0.0 ? 0.06 : -0.04);
	// The feet hang under the knees, with the rear toe pointing down farther.
	mat2 toe = cloth_yaw(-(0.19 + side * 0.07) * alive - 0.044 * arc
			- 0.14 * cloth_cast.w - 0.07 * cloth_cast.x);
	mat2 twist = cloth_yaw(cloth_flow.z * 0.68);
	p.yz = ankle.yz + toe * (p.yz - ankle.yz);
	n.yz = toe * n.yz;
	t.yz = toe * t.yz;
	b.yz = toe * b.yz;
	p.xz = twist * p.xz + 0.42 * cloth_flow.xy + 0.46 * cloth_gust.zw;
	n.xz = twist * n.xz;
	t.xz = twist * t.xz;
	b.xz = twist * b.xz;
	p.y += 0.015 * arc + 0.035 * alive + 0.05 * cloth_cast.w;
	p.z += 0.022 * arc - 0.044 * cloth_cast.x;
}
