extends RefCounted
## The original northern skyline and the ridged glacial rock beneath it.
## The same field now supports walking, collisions and the relief map.

# x, z, summit elevation, horizontal drift of the descending ridge.
const SUMMITS := [
	Vector4(-545, -680, 203, 0.4), Vector4(-409, -762, 233, -0.6),
	Vector4(-328, -681, 195, 0.67), Vector4(-233, -794, 251, -0.65),
	Vector4(-177, -703, 205, 0.64), Vector4(-116, -764, 250, 0.39),
	Vector4(-72, -744, 278, -0.60), Vector4(-39, -773, 246, -0.24),
	Vector4(59, -809, 222, 0.62), Vector4(139, -733, 251, -0.53),
	Vector4(207, -708, 207, 0.71), Vector4(314, -792, 226, 0.43),
	Vector4(462, -683, 204, -0.72), Vector4(582, -739, 231, 0.54),
]

var _fold := FastNoiseLite.new()
var _gully := FastNoiseLite.new()


func _init(seed_value: int) -> void:
	_fold.seed = seed_value + 10921
	_fold.frequency = 0.006
	_fold.fractal_octaves = 3
	_gully.seed = seed_value + 8791
	_gully.frequency = 0.020
	_gully.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	_gully.fractal_octaves = 4
	_gully.fractal_gain = 0.47


func height(x: float, z: float, edge: float) -> float:
	var fold := _fold.get_noise_2d(x, z)
	var cross_fold := _fold.get_noise_2d(z, -x)
	var u := x + 20.0 * fold
	var v := z + 18.0 * cross_fold
	var relief := _gully.get_noise_2d(u * 1.05 + v * 0.32, v * 0.55)
	var rim := 108.0 + 62.0 * fold + 38.0 * _gully.get_noise_2d(u * 0.21, v * 0.24)
	rim += 66.0 * smoothstep(65, 280, edge)
	if z < -430.0 and z > -980.0 and absf(x) < 820.0:
		# Far side of the col, visible through the gaps between the horns.
		var massif := 0.0
		for peak: Vector4 in SUMMITS:
			if absf(peak.x - u) > 350.0:
				continue
			var depth := v - peak.y
			var flank := absf(u - peak.x + depth * peak.w)
			var fall := maxf(flank * 0.82 + absf(depth) * 0.39,
					flank * 0.29 + absf(depth) * 0.88)
			massif = maxf(massif, peak.z - fall)
		var saddle := 156.0 + fold * 32.0 - absf(v + 685.0) * 0.36
		var skyline := maxf(massif, saddle)
		var focus := smoothstep(980, 890, -z) * smoothstep(820, 580, absf(x)) * smoothstep(430, 580, -z)
		rim = lerpf(rim, skyline, focus)
	# Fluted buttresses, with a finer set of oblique beds across the ribs.
	var rib := _gully.get_noise_2d(u * 2.3, v * 1.3)
	var h := rim + 11.0 * relief + 4.8 * rib
	var layer := h * 0.073 + u * 0.023 - v * 0.011
	return h + 0.73 * sin(layer * TAU)
