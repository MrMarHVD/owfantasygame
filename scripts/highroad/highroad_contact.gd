extends RefCounted
## Project the generated feet of trees, roots, rubble and foundations into a
## single linear mask. No decals, extra geometry or per-frame physics queries.

const Gate := preload("res://scripts/highroad/highroad_town_gate.gd")
const OFFSET := Vector2(64, 48)
const SIZE := Vector2i(128, 384)
const SCALE := 8

var _map: Image


func bake(forest: HighroadForest, stones: PackedVector4Array,
		walls: HighroadWalls, houses: Array) -> ImageTexture:
	# Sample the slow-varying drainage only once per metre. Keep the narrow
	# contact shadows at 12.5 cm resolution, with mipmaps down the pass.
	_map = Image.create(SIZE.x, SIZE.y, false, Image.FORMAT_RGBA8)
	for row in SIZE.y:
		var z := row + 0.5 - OFFSET.y
		for col in SIZE.x:
			var wet := HighroadPlan.moisture(col + 0.5 - OFFSET.x, z)
			_map.set_pixel(col, row, Color(0, 0, 0, wet))
	_map.resize(SIZE.x * SCALE, SIZE.y * SCALE, Image.INTERPOLATE_BILINEAR)
	for p in forest.tree_feet:
		_stamp(Vector2(p.x, p.z), p.w, clampf(3.0 * p.w, 0.45, 1.85), true)
	for p in forest.root_feet:
		_stamp(Vector2(p.x, p.z), p.w, 0.23, true)
	for p in stones:
		_stamp(Vector2(p.x, p.z), p.w * 0.8, clampf(p.w, 0.16, 1.1), false)
	for run in HighroadWalls.RUNS:
		var count := ceili((run[2] - run[1]) * 3.0)
		for i in count + 1:
			var point := HighroadWalls._bed(lerpf(run[1], run[2], float(i) / count), run[0])
			_stamp(Vector2(point.x, point.z), 0.32, 0.72, false)
	var altar := walls._site(212, 1)
	_edge(altar * Vector3.LEFT, altar * Vector3.RIGHT, 0.58)
	for side in [-1.0, 1.0]:
		_stamp(Vector2(HighroadPlan.road_x(53) + Gate.TOWER_X * side, 53), 1.55, 1.1, false)
	for lot: Dictionary in houses:
		var frame: Transform3D = lot.frame
		var half := frame.basis.x * (0.5 * float(lot.width))
		var left := frame.origin - half
		var right := frame.origin + half
		var back := -frame.basis.z * float(lot.depth)
		_edge(left, right, 0.14)
		_edge(left + back, right + back, 0.14)
		_edge(left, left + back, 0.14)
		_edge(right, right + back, 0.14)
	_map.generate_mipmaps()
	return ImageTexture.create_from_image(_map)


func _edge(start: Vector3, end: Vector3, radius: float) -> void:
	var steps := ceili(start.distance_to(end) * 4.0)
	for i in steps + 1:
		var p := start.lerp(end, float(i) / steps)
		_stamp(Vector2(p.x, p.z), radius, 0.68, false)


func _stamp(point: Vector2, radius: float, skirt: float, organic: bool) -> void:
	var center := (point + OFFSET) * SCALE - Vector2.ONE * 0.5
	var core := radius * SCALE
	var rim := (radius + skirt) * SCALE
	var cap := minf(1.0, core * 1.45)
	var limit := mini(SIZE.x * SCALE, ceili(center.x + rim))
	for j in range(maxi(0, floori(center.y - rim)), mini(SIZE.y * SCALE, ceili(center.y + rim))):
		var dz := j - center.y
		for i in range(maxi(0, floori(center.x - rim)), limit):
			var dx := i - center.x
			var d2 := dx * dx + dz * dz
			if d2 >= rim * rim:
				continue
			var d := sqrt(d2)
			var bed := (1.0 - smoothstep(core, rim, d)) * cap
			var shadow := (1.0 - smoothstep(core * 0.8, lerpf(core, rim, 0.48), d)) * cap
			var texel := _map.get_pixel(i, j)
			texel.r = maxf(texel.r, shadow)
			if organic:
				texel.g = maxf(texel.g, bed)
			else:
				texel.b = maxf(texel.b, bed)
			_map.set_pixel(i, j, texel)
