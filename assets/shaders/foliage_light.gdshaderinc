// Thin foliage shares a lighting response from ground level to distant crowns.
// Set these in fragment() after evaluating pigment, thickness and coverage.
varying vec3 leaf_scatter;
varying vec2 leaf_response; // diffuse wrap, wax sheen

void light() {
	float nl = dot(NORMAL, LIGHT);
	float wrap = leaf_response.x;
	// A wider lobe trades frontal intensity for softer grazing light.
	float diffuse = max(nl + wrap, 0.0) / ((1.0 + wrap) * (1.0 + 0.5 * wrap));
	// Light diffuses through the back of a leaf. Looking into the source
	// also reveals a narrower forward lobe, even on bent canopy normals.
	float back = max(-nl, 0.0);
	float alignment = max(dot(-VIEW, LIGHT), 0.0);
	float transmission = 0.42 * back + alignment * alignment * alignment * (0.23 + 0.38 * back);
	// Godot applies the pigment afterwards. Both lobes receive the same
	// shadow visibility and distance falloff, including under local lamps.
	vec3 irradiance = LIGHT_COLOR * (ATTENUATION / PI);
	DIFFUSE_LIGHT += (vec3(diffuse) + leaf_scatter * transmission) * irradiance;

#ifndef FOLIAGE_DIFFUSE_ONLY
	// Broad dielectric GGX sheen. Regularise both the half vector when
	// looking into the sun and the grazing response of bent leaf cards.
	vec3 h = VIEW + LIGHT;
	h *= inversesqrt(max(dot(h, h), 1e-6));
	float nh = clamp(dot(NORMAL, h), 0.0, 1.0);
	float nv = max(dot(NORMAL, VIEW), 0.0);
	float alpha = max(0.32, ROUGHNESS * ROUGHNESS);
	float a2 = alpha * alpha;
	float d = 1.0 + (a2 - 1.0) * nh * nh;
	float distribution = a2 / (d * d);
	float fresnel_angle = 1.0 - clamp(dot(VIEW, h), 0.0, 1.0);
	float f2 = fresnel_angle * fresnel_angle;
	float fresnel = 0.035 + 0.15 * f2 * f2 * fresnel_angle;
	float visibility = 0.5 / max(mix(2.0 * max(nl, 0.0) * nv, max(nl, 0.0) + nv, alpha), 0.05);
	float sheen = distribution * visibility * fresnel * max(nl, 0.0) * smoothstep(0.0, 0.3, nv);
	SPECULAR_LIGHT += irradiance * (sheen * leaf_response.y * SPECULAR_AMOUNT);
#endif
}
