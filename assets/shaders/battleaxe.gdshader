shader_type spatial;

#include "res://assets/shaders/equipment_relief.gdshaderinc"

// Local millimetres. The bevel follows the same quadratic as the Sculta loft.
uniform sampler2D grain : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D crest : filter_linear_mipmap_anisotropic, repeat_disable;
varying vec2 steel;

void vertex() {
	steel = VERTEX.xy * 1000.0;
}

void fragment() {
	float t = (steel.y - 762.0) / 150.0;
	float depth = steel.x - (-214.0 + 25.0*t*t - 14.0*t);
	float aa = clamp(fwidth(depth)*0.55, 0.1, 5.0);
	float grind = 1.0 - smoothstep(26.0-aa, 26.0+aa, depth);
	float hone = 1.0 - smoothstep(5.7-aa, 5.7+aa, depth);
	float patina = texture(grain, steel*0.004).r - 0.5;
	float scale = texture(grain, steel*0.036).r - 0.5;
	float polish = texture(grain, vec2(depth*0.016,steel.y*0.24)).r - 0.5;

	float chips = hone * smoothstep(0.22, 0.39, polish - 0.28 * scale);
	float pits = (1.0 - grind) * smoothstep(0.21, 0.4, scale - patina * 0.43);
	vec3 iron = vec3(0.122,0.175,0.227) * (1.0 + 0.52*patina + 0.28*scale);
	vec3 edge = mix(vec3(0.47,0.55,0.62), vec3(0.86,0.91,0.94), hone);
	vec3 metal = mix(iron, edge*(1.0 + 0.22*polish), grind);
	float rough = mix(0.40 + 0.12*scale, 0.26 + 0.10*polish, grind) - 0.09*hone;
	rough += 0.27 * chips + 0.17 * pits;
	metal *= 1.0 - 0.36 * pits - 0.21 * chips;
	vec2 uv = vec2(steel.x + 220.0, 912.0 - steel.y) / vec2(200.0,300.0);
	vec2 mark = texture(crest, uv).rg;
	metal = mix(metal, vec3(0.018,0.024,0.034), mark.g);
	ALBEDO = mix(metal, vec3(0.91,0.52,0.15)*(1.0 + 0.22*patina), mark.r);
	METALLIC = 0.84 - 0.33*mark.g - 0.16*pits;
	float relief = mix(scale * 0.29 - 0.12 * pits, polish * 0.074 - 0.15 * chips, grind);
	NORMAL = equipment_normal(VERTEX, NORMAL, relief + 0.10 * mark.r - 0.21 * mark.g);
	ROUGHNESS = mix(mix(rough, 0.56, mark.g), 0.26, mark.r);
}
