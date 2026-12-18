class_name ForestFlora
extends RefCounted
## Small, non-pickable plants. A single cutout surface per species keeps
## each 64 m chunk to five draws. Card folds and frond arches catch the light.

const DISTANCES := {"fern": 36.0, "wood_sorrel": 22.0, "leaf_litter": 18.0, "plantain": 27.0, "bramble": 34.0}
const ATLAS := preload("res://assets/textures/vegetation/forest_flora.png")
const SHADER := preload("res://assets/shaders/forest_flora.gdshader")
const FERN := Rect2(2, 0, 252, 1024)
const SORREL := Rect2(258, 0, 252, 256)
const OAK := Rect2(258, 256, 252, 512)
const BIRCH := Rect2(258, 768, 252, 256)

const PLANTAIN := Rect2(514, 0, 252, 512)
const BRAMBLE := Rect2(514, 512, 508, 512)

var _surface := TreeGenerator.SurfaceArrays.new()
var _rng := RandomNumberGenerator.new()


func build_clumps() -> Dictionary:
	_rng.seed = 7134
	_fern()
	var fern := _finish(DISTANCES["fern"])
	_sorrel()
	var sorrel := _finish(DISTANCES["wood_sorrel"])
	_litter()
	var litter := _finish(DISTANCES["leaf_litter"], true)
	_rosette(false)
	var plantain := _finish(DISTANCES["plantain"])
	_rosette(true)
	return {"fern": fern, "wood_sorrel": sorrel, "leaf_litter": litter,
		"plantain": plantain, "bramble": _finish(DISTANCES["bramble"])}


func _finish(fade_end: float, fallen := false) -> ArrayMesh:
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter("leaves", ATLAS)
	material.set_shader_parameter("fade_end", fade_end)
	material.set_shader_parameter("fallen", fallen)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _surface.to_mesh_arrays())
	mesh.surface_set_material(0, material)
	_surface = TreeGenerator.SurfaceArrays.new()
	return mesh


## Unfurl in a spiral. Inner fronds are upright and yellow-green, older
## fronds arch outwards and hang low over the ground.
func _fern() -> void:
	for i in range(-2, 9):
		var age := i / 8.0
		var forward := Vector3.RIGHT.rotated(Vector3.UP, 2.4 * i + _rng.randf_range(-0.2, 0.2))
		var side := forward.cross(Vector3.UP)
		var point := forward * 0.026 + Vector3.DOWN * 0.045
		var length := _rng.randf_range(0.66, 0.81) + 0.15 * age
		var bend := 0.9 + age * 1.45
		# Three sections suffice for the young, nearly straight fronds.
		var sections := 3 if i < 2 else (4 if i < 4 else 5)
		if i < 0:
			length *= 0.58
		var tint := Color(1.0, 1.0, 0.72).lerp(Color(0.55, 0.72, 0.74), maxf(0.0, age))
		var twist := _rng.randf_range(-0.46, 0.46)
		var phase := _rng.randf()
		for j in sections + 1:
			var t := float(j) / sections
			var angle := 0.1 + t * bend
			var axis := forward * sin(angle) + Vector3.UP * cos(angle)
			if j > 0:
				var step := angle - 0.5 * bend / sections
				point += (forward * sin(step) + Vector3.UP * cos(step)) * (length / sections)
			var cross_axis := side.rotated(axis, twist * t)
			var color := Color(tint * lerpf(0.62, 1.0, t), lerpf(0.5, 1.0, t))
			_strip(point, axis, cross_axis, 0.175 * length, FERN, t, color, Vector2(phase, t * 0.54))


## Taller, branching bramble shoots arch over the shorter, spreading
## ribbed leaves of plantain. Older blades unfurl outward, shading the soil.
func _rosette(bramble: bool) -> void:
	var count := 5 if bramble else 11
	for i in count:
		var age := float(i) / count
		var tile := BRAMBLE if bramble else PLANTAIN
		if not bramble and i % 2:
			tile.position.x += 256
		var forward := Vector3.RIGHT.rotated(Vector3.UP, 2.4 * i + _rng.randf_range(-0.25, 0.25))
		var side := forward.cross(Vector3.UP)
		var length := _rng.randf_range(0.61, 0.87) if bramble else _rng.randf_range(0.33, 0.56)
		var base := forward * age * 0.09 + Vector3.DOWN * 0.034
		var lift := 0.13 + age * 0.91
		var curve := 0.95 if bramble else 0.87
		var twist := _rng.randf_range(-0.46, 0.46)
		var width := length * (0.36 if bramble else 0.21)
		var phase := _rng.randf()
		for j in 3:
			var t := j * 0.5
			var axis := forward * sin(lift + t * curve) + Vector3.UP * cos(lift + t * curve)
			var mid := lift + 0.5 * t * curve
			var point := base + (forward * sin(mid) + Vector3.UP * cos(mid)) * length * t
			var tint := Color(1.0, 1.0, 0.76).lerp(Color(0.61, 0.76, 0.65), age)
			var color := Color(tint * lerpf(0.58, 1.0, t), lerpf(0.45, 1.0, t))
			_strip(point, axis, side.rotated(axis, twist * t), width, tile, t, color, Vector2(phase, t * 0.4))


## Two vertices per section. Interpolated normals curl the edges without
## extra geometry along the central rib.
func _strip(point: Vector3, axis: Vector3, side: Vector3, width: float,
		tile: Rect2, t: float, color: Color, wind: Vector2) -> void:
	var up := side.cross(axis)
	var first := _surface.vertices.size()
	for x: float in [-1.0, 1.0]:
		var normal := (up - side * 0.24 * x).normalized()
		var uv := (tile.position + tile.size * Vector2(0.5 + x * 0.5, 1.0 - t)) / ATLAS.get_size()
		_surface.add_vertex(point + width * side * x, normal, side, uv, wind, color)
	if t > 0:
		_quad(first - 2, 2)


func _sorrel() -> void:
	for i in 8:
		var outward := Vector3.RIGHT.rotated(Vector3.UP, 2.4 * i)
		var base := outward * sqrt(i / 8.0) * 0.145 + Vector3.DOWN * 0.038
		var head := base + Vector3.UP * _rng.randf_range(0.13, 0.25) + outward * _rng.randf_range(0.0, 0.052)
		var phase := _rng.randf()
		var wind := Vector2(phase, head.y * 0.75)
		for direction: Vector3 in [outward, outward.cross(Vector3.UP)]:
			var stem := Vector3.UP.cross(direction)
			var first := _surface.vertices.size()
			for point: Vector3 in [base, head]:
				for side: int in [-1, 1]:
					# Sample the solid centre of a sorrel leaf for the petiole.
					var weights := wind if point == head else Vector2(phase, 0)
					_surface.add_vertex(point + stem * side * 0.0014, direction, stem,
							Vector2(0.375, 0.14), weights, Color(0.72, 0.61, 0.42))
			_quad(first, 2)
		var size := _rng.randf_range(0.032, 0.052)
		var tint := Color.WHITE * _rng.randf_range(0.63, 1.0)
		for j in 3:
			var direction := outward.rotated(Vector3.UP, phase * TAU + j * TAU / 3.0)
			var axis := (direction + Vector3.UP * _rng.randf_range(-0.38, 0.32)).normalized()
			_leaf(head, axis, size, size * 0.59, 0.31, SORREL, tint, wind)


func _litter() -> void:
	for i in 11:
		var oak := _rng.randf() > 0.43
		var length := _rng.randf_range(0.104, 0.185) if oak else _rng.randf_range(0.067, 0.112)
		var width := length * (0.32 if oak else 0.49)
		var outward := Vector3.RIGHT.rotated(Vector3.UP, 2.4 * i)
		var axis := Vector3.RIGHT.rotated(Vector3.UP, _rng.randf() * TAU)
		var center := outward * _rng.randf_range(0.04, 0.267) + Vector3.UP * _rng.randf_range(0.006, 0.012)
		var tint := Color(1.0, _rng.randf_range(0.63, 1.0), 0.88) * _rng.randf_range(0.29, 0.81)
		_leaf(center - axis * length * 0.5, axis, length, width, _rng.randf_range(-0.14, 0.22),
				OAK if oak else BIRCH, tint, Vector2.ZERO)


func _leaf(base: Vector3, axis: Vector3, length: float, width: float, fold: float,
		tile: Rect2, tint: Color, wind: Vector2) -> void:
	var side := axis.cross(Vector3.UP).normalized()
	_row(base, axis, side, width, fold, tile, 0.0, Color(tint, 0.78), wind)
	_row(base + axis * length, axis, side, width, fold, tile, 1.0, Color(tint, 1.0), wind)


## Three vertices along a cross-section give each blade a raised edge
## to either side of the midrib. Join successive rows in clockwise order.
func _row(point: Vector3, axis: Vector3, side: Vector3, width: float, fold: float,
		tile: Rect2, t: float, color: Color, wind: Vector2) -> void:
	var up := side.cross(axis)
	var first := _surface.vertices.size()
	for x in range(-1, 2):
		var position := point + width * (side * x + up * fold * absi(x))
		var normal := (up - side * fold * x).normalized()
		var uv := (tile.position + tile.size * Vector2(0.5 + x * 0.5, 1.0 - t)) / ATLAS.get_size()
		_surface.add_vertex(position, normal, side, uv, wind, color)
	if t > 0.0:
		_quad(first - 3, 3)
		_quad(first - 2, 3)


func _quad(first: int, stride: int) -> void:
	var next := first + stride
	_surface.indices.append_array([first, next, next + 1, first, next + 1, first + 1])
