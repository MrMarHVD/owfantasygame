extends RefCounted
## North is -Z. The 10 km square includes the water around the drawing.
## Painted regions select provisional cover only. They never move the coast.

const WIDTH := 1254
const METRES := 10000.0 / WIDTH
const HALF := WIDTH * 0.5
const PROFILES := {
	"strand": 0.15, "tarn": 0.32, "heath": 0.24, "frostfall": 0.06,
	"islet1": 0.72, "islet2": 0.74, "islet3": 0.35, "islet4": 0.50, "islet5": 0.70,
	"alpine": 0.59, "elderwood": 0.83, "dead": 0.33, "spruce": 0.78, "magic": 0.72,
	"deciduousEast": 0.76, "meadows": 0.18, "highlands": 0.28, "volcano": 0.21, "south": 0.72,
}
const DEFAULT := 0.4
var _cover: PackedByteArray
var _regions: PackedByteArray
var _keys := PROFILES.keys()


static func world(pixel: Vector2) -> Vector2:
	return (pixel - Vector2.ONE * HALF) * METRES


func _init() -> void:
	var regions: Dictionary = load("res://data/atlas/regions.json").data
	var labels := Image.create_empty(WIDTH, WIDTH, false, Image.FORMAT_L8)
	var weights := Image.create_empty(WIDTH, WIDTH, false, Image.FORMAT_L8)
	weights.fill(Color(DEFAULT, DEFAULT, DEFAULT))
	for i in _keys.size():
		var key: String = _keys[i]
		_paint(regions[key], labels, weights, i + 1, PROFILES[key])
	_regions = labels.get_data()
	# A reduced intermediate softens forest edges over roughly 80 m.
	weights.resize(128, 128, Image.INTERPOLATE_LANCZOS)
	weights.resize(WIDTH, WIDTH, Image.INTERPOLATE_BILINEAR)
	_cover = weights.get_data()


## Scan the polygon once at scene entry. Worker queries use only immutable bytes.
func _paint(vertices: Array, labels: Image, weights: Image, id: int, cover: float) -> void:
	var points := PackedVector2Array()
	var top := WIDTH
	var bottom := 0
	for vertex: Array in vertices:
		points.append(Vector2(vertex[0], vertex[1]))
		top = mini(top, int(vertex[1]))
		bottom = maxi(bottom, int(vertex[1]))
	var value := float(id) / 255.0
	for row in range(top, bottom):
		var y := row + 0.5
		var hits := PackedInt32Array()
		var a := points[-1]
		for b in points:
			if (a.y > y) != (b.y > y):
				hits.append(roundi(lerpf(a.x, b.x, (y - a.y) / (b.y - a.y))))
			a = b
		hits.sort()
		for i in range(0, hits.size(), 2):
			var span := Rect2i(hits[i], row, hits[i + 1] - hits[i], 1)
			if span.size.x > 0:
				labels.fill_rect(span, Color(value, value, value))
				weights.fill_rect(span, Color(cover, cover, cover))


func region_at(x: float, z: float) -> StringName:
	var col := floori(x / METRES + HALF)
	var row := floori(z / METRES + HALF)
	if col < 0 or col >= WIDTH or row < 0 or row >= WIDTH:
		return &""
	var id := _regions[row * WIDTH + col]
	return _keys[id - 1] if id else &""


func cover(x: float, z: float) -> float:
	var col := floori(x / METRES + HALF)
	var row := floori(z / METRES + HALF)
	if col < 0 or col >= WIDTH or row < 0 or row >= WIDTH:
		return 0.0
	return _cover[row * WIDTH + col] / 255.0
