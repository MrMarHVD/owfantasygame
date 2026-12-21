extends RefCounted
## North is -Z. The 10 km square includes the water around the drawing.
## One immutable regional mask drives terrain, scatter, atmosphere and the map.
## The independent coast field clips every habitat at the shoreline.

const WIDTH := 1254
const METRES := 10000.0 / WIDTH
const HALF := WIDTH * 0.5
const PROFILES := {
	"strand": 0.15, "tarn": 0.32, "heath": 0.24, "frostfall": 0.06,
	"islet1": 0.72, "islet2": 0.74, "islet3": 0.35, "islet4": 0.50, "islet5": 0.70,
	"alpine": 0.66, "elderwood": 0.83, "dead": 0.33, "spruce": 0.85, "magic": 0.72,
	"deciduousEast": 0.84, "meadows": 0.18, "highlands": 0.43, "volcano": 0.21, "south": 0.72,
}
const DEFAULT := 0.4
var _cover: PackedByteArray
var _regions: PackedByteArray
var _keys: Array[StringName] = []


static func world(pixel: Vector2) -> Vector2:
	return (pixel - Vector2.ONE * HALF) * METRES


func _init() -> void:
	var regions: Dictionary = load("res://data/atlas/regions.json").data
	var labels := Image.create_empty(WIDTH, WIDTH, false, Image.FORMAT_L8)
	var weights := Image.create_empty(WIDTH, WIDTH, false, Image.FORMAT_L8)
	weights.fill(Color(DEFAULT, DEFAULT, DEFAULT))
	# Give coastal cells a short apron under the sand. The polygon and
	# curved shoreline use different sampling grids. Restore all original
	# spans last so the apron never moves an interior boundary.
	var areas: Array[Array] = []
	for key: String in PROFILES:
		_keys.append(key)
		areas.append(_spans(regions[key]))
	for padding: int in [4, 0]:
		for i in areas.size():
			var value := float(i + 1) / 255.0
			var cover: float = PROFILES[_keys[i]]
			for span: Rect2i in areas[i]:
				labels.fill_rect(span.grow(padding), Color(value, value, value))
				weights.fill_rect(span.grow(padding), Color(cover, cover, cover))
	_regions = labels.get_data()
	weights.resize(128, 128, Image.INTERPOLATE_LANCZOS)
	weights.resize(WIDTH, WIDTH, Image.INTERPOLATE_BILINEAR)
	_cover = weights.get_data()


func _spans(vertices: Array) -> Array[Rect2i]:
	var spans: Array[Rect2i] = []
	var points := PackedVector2Array()
	var top := WIDTH
	var bottom := 0
	for vertex: Array in vertices:
		points.append(Vector2(vertex[0], vertex[1]))
		top = mini(top, int(vertex[1]))
		bottom = maxi(bottom, int(vertex[1]))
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
				spans.append(span)
	return spans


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


## Include even a sliver crossing the corner of a streamed chunk. Sampling
## only at its centre cuts the habitat back to a 64 m staircase.
func overlapping(bounds: Rect2) -> Array[StringName]:
	var start := Vector2i((bounds.position / METRES + Vector2.ONE * HALF).floor()).max(Vector2i.ZERO)
	var end := Vector2i((bounds.end / METRES + Vector2.ONE * HALF).ceil()).min(Vector2i.ONE * WIDTH)
	var seen := 0
	var result: Array[StringName] = []
	for row in range(start.y, end.y):
		for col in range(start.x, end.x):
			var id := _regions[row * WIDTH + col]
			if id and (seen & (1 << id)) == 0:
				result.append(_keys[id - 1])
				seen |= 1 << id
	return result
