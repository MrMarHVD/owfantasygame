shader_type spatial;

#include "res://assets/shaders/equipment_relief.gdshaderinc"

uniform sampler2D grain : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D inlay : filter_linear_mipmap_anisotropic, repeat_disable;
varying vec2 steel;
varying float breadth;

// Match the loft stations in shortsword.sculta. Interpolate across the
// triangles to keep both channels on the recessed faces as the leaf swells.
float half_width(float y) {
	float w = mix(35.0, 33.0, clamp((y-116.0)/14.0, 0.0, 1.0));
	w = mix(w, 31.0, clamp((y-130.0)/22.0, 0.0, 1.0));
	w = mix(w, 29.0, clamp((y-152.0)/68.0, 0.0, 1.0));
	w = mix(w, 28.0, clamp((y-220.0)/80.0, 0.0, 1.0));
	w = mix(w, 29.0, clamp((y-300.0)/70.0, 0.0, 1.0));
	w = mix(w, 32.0, clamp((y-370.0)/80.0, 0.0, 1.0));
	w = mix(w, 33.0, clamp((y-450.0)/50.0, 0.0, 1.0));
	w = mix(w, 32.0, clamp((y-500.0)/40.0, 0.0, 1.0));
	w = mix(w, 28.0, clamp((y-540.0)/40.0, 0.0, 1.0));
	w = mix(w, 21.0, clamp((y-580.0)/35.0, 0.0, 1.0));
	w = mix(w, 13.5, clamp((y-615.0)/25.0, 0.0, 1.0));
	return mix(w, 0.25, clamp((y-640.0)/30.0, 0.0, 1.0));
}

void vertex() {
	steel = VERTEX.xy * 1000.0;
	breadth = half_width(steel.y);
}

void fragment() {
	float x = abs(steel.x) / breadth;
	float aa = clamp(fwidth(x)*0.5, 0.008, 0.25);
	float sharp = smoothstep(116.0, 133.0, steel.y);
	float fluted = sharp * (1.0 - smoothstep(500.0, 580.0, steel.y));
	float ridge = fluted * (1.0 - smoothstep(0.12-aa, 0.12+aa, x));
	float hollow = fluted * (1.0 - smoothstep(0.07-aa, 0.07+aa, abs(x-0.26)));
	float edge = sharp * smoothstep(0.76-aa, 0.76+aa, x);

	float temper = texture(grain, steel * vec2(0.007,0.002)).r - 0.5;
	// Arc the honing striations with the taper of the leaf blade.
	vec2 polish = vec2((abs(steel.x) - breadth) * 0.39, steel.y * 0.012);
	float grind = texture(grain, polish).r - 0.5;
	float nick = smoothstep(0.24, 0.40, grind + temper * 0.32) * edge;
	vec2 mark = texture(inlay, vec2(0.5,0.0) + (steel-vec2(0.0,96.0))/vec2(64.0,512.0)).rg;
	vec3 metal = mix(vec3(0.09,0.15,0.18), vec3(0.40,0.49,0.53), sharp);
	metal = mix(metal + 0.21*ridge, vec3(0.07,0.13,0.16), hollow);
	metal = mix(metal, vec3(0.82,0.87,0.90), edge);
	metal = mix(metal, vec3(0.012,0.02,0.03), mark.g);
	metal = mix(metal, vec3(0.88,0.48,0.14), mark.r);
	ALBEDO = metal * (1.0 + temper*0.18 + grind*0.23 - nick*0.18);
	float rough = 0.31 - 0.11*edge - 0.07*ridge + 0.10*hollow;
	ROUGHNESS = mix(mix(rough, 0.56, mark.g), 0.24, mark.r) + 0.08*temper + 0.09*grind + 0.20*nick;
	METALLIC = 0.85 - 0.38*mark.g;
	float relief = 0.21 * temper + 0.041 * grind - 0.11 * nick;
	NORMAL = equipment_normal(VERTEX, NORMAL, relief + 0.075 * mark.r - 0.18 * mark.g);
}
