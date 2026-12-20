extends SceneTree
## Regenerate with godot --headless --path . -s res://tools/atlas/bake_coast.gd
## Source: closed north, south and islet1…5 paths from the 1254 px map.
## The map uses absolute M, L and Q commands and a final closing segment.

const SIDE := 10000.0
const GRID := 4.0
# Include offshore samples until even the outermost headland is 320 m away.
const PADDING := 32.0
const WIDTH := int((SIDE + PADDING * 2.0) / GRID) + 1
const LIMIT := 320.0
const SOURCE := "res://data/atlas/coasts.json"
const OUTPUT := "res://data/atlas/coast.res"


func _init() -> void:
	var paths: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SOURCE))
	var rows: Array[Array] = []
	var squared := PackedFloat32Array()
	squared.resize(WIDTH * WIDTH)
	squared.fill(LIMIT * LIMIT)
	for z in WIDTH:
		rows.append([])
	for path: String in paths.values():
		var points := _flatten(path)
		for i in range(1, points.size()):
			_segment(points[i - 1], points[i], squared, rows)
	# Even-odd scan conversion signs each sample independently of its nearest edge.
	var data := PackedByteArray()
	data.resize(WIDTH * WIDTH * 2)
	for z in WIDTH:
		var crossings := rows[z]
		crossings.sort()
		assert(crossings.size() % 2 == 0)
		var next := 0
		for x in WIDTH:
			while next < crossings.size() and x * GRID >= crossings[next]:
				next += 1
			var index := x + z * WIDTH
			var cm := roundi(100.0 * sqrt(squared[index]))
			data.encode_s16(index * 2, cm if next % 2 == 1 else -cm)
	var image := Image.create_from_data(WIDTH, WIDTH, false, Image.FORMAT_RG8, data)
	var error := ResourceSaver.save(image, OUTPUT, ResourceSaver.FLAG_COMPRESS)
	print("Coast field: ", error_string(error))
	quit(error)


func _point(token: RegExMatch, first: int) -> Vector2:
	var px := Vector2(token.get_string(first).to_float(), token.get_string(first + 1).to_float())
	return px * (SIDE / 1254.0) + Vector2.ONE * PADDING


func _flatten(path: String) -> PackedVector2Array:
	var points := PackedVector2Array()
	var parser := RegEx.create_from_string("([MLQ])([0-9.]+),([0-9.]+)(?: ([0-9.]+),([0-9.]+))?|Z")
	var cursor := 0
	for token in parser.search_all(path):
		assert(token.get_start() == cursor)
		cursor = token.get_end()
		if token.get_string() == "Z":
			points.append(points[0])
			continue
		var p := _point(token, 2)
		if token.get_string(1) != "Q":
			points.append(p)
			continue
		var end := _point(token, 4)
		var start := points[-1]
		# Chord deviation is bounded by |start - 2 control + end| / (4 n²).
		var count := maxi(1, ceili(sqrt((start - 2.0 * p + end).length() / (4.0 * 0.05))))
		for j in range(1, count + 1):
			var t := float(j) / count
			points.append(start.lerp(p, t).lerp(p.lerp(end, t), t))
	assert(cursor == path.length() and points[0] == points[-1])
	return points


func _segment(a: Vector2, b: Vector2, squared: PackedFloat32Array, rows: Array[Array]) -> void:
	if a == b:
		return
	var low := a.min(b)
	var high := a.max(b)
	for z in range(ceili(low.y / GRID), ceili(high.y / GRID)):
		rows[z].append(a.x + (z * GRID - a.y) * (b.x - a.x) / (b.y - a.y))
	var min_x := maxi(0, ceili((low.x - LIMIT) / GRID))
	var max_x := mini(WIDTH, floori((high.x + LIMIT) / GRID) + 1)
	var min_z := maxi(0, ceili((low.y - LIMIT) / GRID))
	var max_z := mini(WIDTH, floori((high.y + LIMIT) / GRID) + 1)
	for z in range(min_z, max_z):
		for x in range(min_x, max_x):
			var p := Vector2(x, z) * GRID
			var d := p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p, a, b))
			var index := x + z * WIDTH
			squared[index] = minf(d, squared[index])
