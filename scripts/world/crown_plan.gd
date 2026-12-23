class_name CrownPlan
extends RefCounted
## Crown Isle survey in metres, with the arena centred on XZ zero.
## Rebuild the shared terrain and cover grids with tools/cinematic/bake_crown.cjs.

const SEA_BED := -24.0
const STEP := 2.0
const HALF_X := 1024
const HALF_Z := 896
const WIDTH := 1025

static var _heights: PackedByteArray
static var _cover: PackedByteArray


## Called on the main thread before any worker samples the island.
static func prepare() -> void:
	if _heights.is_empty():
		_heights = (load("res://data/crown/height.res") as Image).get_data()
		_cover = (load("res://data/crown/cover.res") as Image).get_data()


## Interpolate on the mesh's +X to +Z diagonal so roots and stones touch
## the actual triangle even on the steep windward slopes.
static func get_height(x: float, z: float) -> float:
	if absf(x) >= HALF_X or absf(z) >= HALF_Z:
		return SEA_BED
	var u := (x + HALF_X) / STEP
	var v := (z + HALF_Z) / STEP
	var i := 2 * (int(u) + int(v) * WIDTH)
	u -= int(u)
	v -= int(v)
	if u == 0.0 and v == 0.0:
		return _heights.decode_s16(i) * 0.01
	var east := _heights.decode_s16(i + 2)
	var south := _heights.decode_s16(i + 2 * WIDTH)
	if u + v <= 1.0:
		return (east * u + south * v + _heights.decode_s16(i) * (1.0 - u - v)) * 0.01
	var corner := _heights.decode_s16(i + 2 * WIDTH + 2)
	return (east * (1.0 - v) + south * (1.0 - u) + corner * (u + v - 1.0)) * 0.01


static func canopy(x: float, z: float) -> float:
	return _mask(x, z, 0)


static func beach(x: float, z: float) -> float:
	return _mask(x, z, 1)


static func path(x: float, z: float) -> float:
	return _mask(x, z, 2)


static func _mask(x: float, z: float, channel: int) -> float:
	if absf(x) >= HALF_X or absf(z) >= HALF_Z:
		return 0.0
	var u := (x + HALF_X) / STEP
	var v := (z + HALF_Z) / STEP
	var i := 3 * (int(u) + int(v) * WIDTH) + channel
	if u == int(u) and v == int(v):
		return _cover[i] / 255.0
	var a := lerpf(_cover[i], _cover[i + 3], u - int(u))
	i += WIDTH * 3
	var b := lerpf(_cover[i], _cover[i + 3], u - int(u))
	return lerpf(a, b, v - int(v)) / 255.0


## Solve (x/(256+r))² + (z/(192+r))² = 1 for the promenade and seating.
## Newton starts at a lower bound on the minor axis. The oval collapses
## to a 128 m line at r = -192, so offsets inside that line saturate.
static func offset(x: float, z: float) -> float:
	if z == 0.0:
		return maxf(-192.0, absf(x) - 256.0)
	var b := maxf(absf(z), sqrt(x * x + z * z) - 64.0)
	# The derivative varies quickly near the collapsed inner oval.
	for i in (12 if b < 64.0 else 4):
		var a := b + 64.0
		var u := x * x / (a * a)
		var v := z * z / (b * b)
		if absf(u + v - 1.0) < 1e-10:
			break
		b += 0.5 * (u + v - 1.0) / (u / a + v / b)
	return b - 192.0


## Height provider used by the shared landscape study and creative spawner.
func height(x: float, z: float) -> float:
	return get_height(x, z)
