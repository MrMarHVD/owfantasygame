class_name ForestFlora
extends RefCounted
## Small, non-pickable plants. A single cutout surface per species keeps
## each chunk to three draws. Card folds and frond arches catch the light.

const DISTANCES := {"fern": 47.0, "wood_sorrel": 29.0, "leaf_litter": 18.0}
const ATLAS := preload("res://assets/textures/vegetation/forest_flora.png")
const SHADER := preload("res://assets/shaders/forest_flora.gdshader")
const FERN := Rect2(2, 0, 252, 1024)
const SORREL := Rect2(258, 0, 252, 256)
const OAK := Rect2(258, 256, 252, 512)
const BIRCH := Rect2(258, 768, 252, 256)

var _surface := TreeGenerator.SurfaceArrays.new()
var _rng := RandomNumberGenerator.new()


func build_clumps() -> Dictionary:
	_rng.seed = 7134
	_fern()
	var fern := _finish(DISTANCES["fern"])
	_sorrel()
	var sorrel := _finish(DISTANCES["wood_sorrel"])
	_litter()
	return {"fern": fern, "wood_sorrel": sorrel, "leaf_litter": _finish(DISTANCES["leaf_litter"], true)}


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
	for i in 9:
		var age := i / 8.0
		var forward := Vector3.RIGHT.rotated(Vector3.UP, 2.4 * i + _rng.randf_range(-0.2, 0.2))
		var side := forward.cross(Vector3.UP)
		var point := forward * 0.026 + Vector3.DOWN * 0.045
		var length := _rng.randf_range(0.68, 0.84) + 0.15 * age
		var bend := 0.9 + age * 1.45
		var tint := Color(1.0, 1.0, 0.72).lerp(Color(0.55, 0.72, 0.74), age)
		var twist := _rng.randf_range(-0.46, 0.46)
		var phase := _rng.randf()
		for j in 6:
			var t := j / 5.0
			var angle := 0.1 + t * bend
			var axis := forward * sin(angle) + Vector3.UP * cos(angle)
			if j > 0:
				var step := angle - bend * 0.1
				point += (forward * sin(step) + Vector3.UP * cos(step)) * (length / 5.0)
			var cross_axis := side.rotated(axis, twist * t)
			var color := Color(tint * lerpf(0.62, 1.0, t), lerpf(0.5, 1.0, t))
			_row(point, axis, cross_axis, 0.114 * length, 0.23, FERN, t, color, Vector2(phase, t * 0.54))


func _sorrel() -> void:
	for i in 9:
		var outward := Vector3.RIGHT.rotated(Vector3.UP, 2.4 * i)
		var base := outward * sqrt(i / 9.0) * 0.158 + Vector3.DOWN * 0.038
		var head := base + Vector3.UP * _rng.randf_range(0.13, 0.25) + outward * _rng.randf_range(0.0, 0.052)
		var phase := _rng.randf()
		var wind := Vector2(phase, head.y * 0.75)
		var stem := Vector3.UP.cross(outward)
		var first := _surface.vertices.size()
		for point: Vector3 in [base, head]:
			for side: int in [-1, 1]:
				# Sample the solid centre of a sorrel leaf for the petiole.
				var weights := wind if point == head else Vector2(phase, 0)
				_surface.add_vertex(point + stem * side * 0.0016, outward, stem,
						Vector2(0.75, 0.14), weights, Color(0.72, 0.61, 0.42))
		_quad(first, 2)
		var size := _rng.randf_range(0.032, 0.052)
		var tint := Color.WHITE * _rng.randf_range(0.63, 1.0)
		for j in 3:
			var direction := outward.rotated(Vector3.UP, phase * TAU + j * TAU / 3.0)
			var axis := (direction + Vector3.UP * _rng.randf_range(-0.38, 0.32)).normalized()
			_leaf(head, axis, size, size * 0.65, 0.31, SORREL, tint, wind)


func _litter() -> void:
	for i in 11:
		var oak := _rng.randf() > 0.43
		var length := _rng.randf_range(0.104, 0.185) if oak else _rng.randf_range(0.067, 0.112)
		var width := length * (0.32 if oak else 0.49)
		var outward := Vector3.RIGHT.rotated(Vector3.UP, 2.4 * i)
		var axis := Vector3.RIGHT.rotated(Vector3.UP, _rng.randf() * TAU)
		var center := outward * _rng.randf_range(0.04, 0.267) + Vector3.UP * _rng.randf_range(0.006, 0.012)
		var tint := Color(1.0, _rng.randf_range(0.63, 1.0), 0.88) * _rng.randf_range(0.37, 0.94)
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
