extends RefCounted
## Fixed, unwarped chart coastline. The 10 km square spans (-5000,-5000)
## to (+5000,+5000) in XZ, with north toward negative Z. Each pair of
## bytes is a signed distance in centimetres. See tools/atlas/bake_coast.gd.

const LIMIT := 320.0
const GRID := 4.0

# Created once before streaming starts. Workers only read this buffer.
var _samples: PackedByteArray
var _stride: int
var _extent: float


func _init() -> void:
	var field := load("res://data/atlas/coast.res") as Image
	_samples = field.get_data()
	_stride = field.get_width() * 2
	_extent = (field.get_width() - 1) * GRID * 0.5


## Positive on land, negative at sea. Saturates at ±320 metres.
func distance(x: float, z: float) -> float:
	if absf(x) >= _extent or absf(z) >= _extent:
		return -LIMIT
	var u := (x + _extent) / GRID
	var v := (z + _extent) / GRID
	var col := int(u)
	var row := int(v)
	var index := row * _stride + col * 2
	var top := lerpf(_samples.decode_s16(index), _samples.decode_s16(index + 2), u - col)
	index += _stride
	var bottom := lerpf(_samples.decode_s16(index), _samples.decode_s16(index + 2), u - col)
	return lerpf(top, bottom, v - row) * 0.01
