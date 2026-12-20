extends RefCounted
## Shared bathymetry of the outwash plain. Four braids emerge from one
## moulin outlet and split again around low, elongated gravel bars.

const START := -46.0
const END := 182.0
const SAMPLES_PER_METRE := 4

## Survey landmarks populated by the builders. Erratics and seracs use
## (x, z, radius), the ice sheet records XYZ along its leading edge.
var erratics := PackedVector3Array()
var ice_sheet := PackedVector3Array()
var ice_top := PackedVector3Array()
var seracs := PackedVector3Array()
var blooms := PackedVector2Array()
var range_x := PackedFloat32Array()
var range_z := PackedFloat32Array()
var range_vertices := PackedVector3Array()

var _centres := PackedVector4Array()
var _radii := PackedVector4Array()
var _grit := FastNoiseLite.new()
var _drift := FastNoiseLite.new()


func _init() -> void:
	_grit.seed = 6121
	_grit.frequency = 0.24
	_grit.fractal_octaves = 3
	_drift.seed = 1278
	_drift.frequency = 0.035
	_drift.fractal_octaves = 4
	for row in int((END - START) * SAMPLES_PER_METRE) + 1:
		var z := START + float(row) / SAMPLES_PER_METRE
		var split := smoothstep(-24.0, 1.0, z)
		var t := z - 46.0
		var fan := smoothstep(-30.0, -6.0, z)
		var west := -7.0 + fan * (1.85 * sin(t * 0.19) + 1.6 * sin(t * 0.091))
		var east := lerpf(west, 6.3 + 2.0 * sin(t * 0.155) + 1.35 * sin(t * 0.31), split)
		var left := west - fan * (7.0 + 6.8 * sin(z * 0.119) + 3.1 * cos(z * 0.21))
		var right := east + split * (8.0 + 8.75 * cos(z * 0.127) + 1.4 * sin(z * 0.28))
		var a := 3.6 + 0.8 * sin(t * 0.28) + 0.45 * sin(t * 0.109)
		var b := 2.55 + 0.65 * sin(t * 0.21) + 0.33 * sin(t * 0.38)
		var c := 1.65 + 0.68 * sin(z * 0.33)
		var d := 1.3 + 0.82 * cos(z * 0.168)
		# Narrow the inner channels around the central walking route.
		var bar := smoothstep(-4.0, 3.0, z) * (1.0 - smoothstep(50.0, 70.0, z))
		west = minf(west, -3.0 * bar - a)
		east = lerpf(east, maxf(east, 3.25 + b), bar)
		_centres.append(Vector4(west, east, minf(left, west), maxf(right, east)))
		_radii.append(Vector4(a, b, c, d))


func level(z: float) -> float:
	return (46.0 - z) * 0.026


func _station(z: float) -> float:
	return clampf((z - START) * SAMPLES_PER_METRE, 0.0, _centres.size() - 1.001)


## Signed distance to the nearest bank, negative underwater.
func channel(x: float, z: float) -> float:
	var row := _station(z)
	var i := int(row)
	var centres := _centres[i].lerp(_centres[i + 1], row - i)
	var radius := _radii[i].lerp(_radii[i + 1], row - i)
	var distances := (Vector4.ONE * x - centres).abs() - radius
	var shore := minf(minf(distances.x, distances.y), minf(distances.z, distances.w))
	var scallop := _grit.get_noise_2d(x, z) * 0.7 + _grit.get_noise_2d(x * 3.7, z * 3.7) * 0.19
	return maxf(shore + scallop, -45.0 - z)


## XZ tangent of the closest channel, including the bends at confluences.
func current(x: float, z: float) -> Vector2:
	var i := clampi(roundi(_station(z)), SAMPLES_PER_METRE, _centres.size() - SAMPLES_PER_METRE - 1)
	var dist := (Vector4.ONE * x - _centres[i]).abs() - _radii[i]
	var branch := dist.min_axis_index()
	var delta := _centres[i + SAMPLES_PER_METRE] - _centres[i - SAMPLES_PER_METRE]
	return Vector2(delta[branch], 2.0).normalized()


func height(x: float, z: float) -> float:
	return surface(x, z).x


## Return elevation and bank distance together for mesh generation.
func surface(x: float, z: float) -> Vector2:
	var shore := channel(x, z)
	var fine := _grit.get_noise_2d(x * 2.1, z * 2.1)
	var drift := _drift.get_noise_2d(x, z)
	var base := level(maxf(z, -43.0))
	var h: float
	if shore < 0.0:
		h = -(0.57 + 0.1 * drift + 0.06 * fine) * (1.0 - exp(shore * 1.24))
	else:
		var bar := 0.42 + 0.25 * drift + 0.085 * fine
		h = bar * (1.0 - exp(-shore * 1.52))
		h += smoothstep(0.0, 10.0, shore) * (0.54 + 0.56 * drift + 0.11 * fine)
		var rise := maxf(absf(x) - 48.0 + drift * 14.0, 0.0)
		h += rise * (0.25 + 0.002 * rise + 0.12 * drift)
		h += smoothstep(11.0, 52.0, absf(x)) * smoothstep(0.0, 16.0, shore) * (1.3 + drift * 1.8)
	return Vector2(base + h, shore)
