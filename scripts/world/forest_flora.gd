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
# UV2.x integer bands for forest_flora.gdshader. The fractional part carries wind phase.
const DETAIL := 2.0
const PETAL := 3.0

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
	_plantain()
	var plantain := _finish(DISTANCES["plantain"])
	_bramble()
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


## Four larger, folding leaves and seven flatter blades leave room for a
## pair of narrow seed spikes. Their tips catch light above the broad leaves.
func _plantain() -> void:
	for i in 11:
		var age := i / 11.0
		var tile := PLANTAIN
		if i % 2:
			tile.position.x += 256
		var forward := Vector3.RIGHT.rotated(Vector3.UP, 2.4 * i + _rng.randf_range(-0.25, 0.25))
		var side := forward.cross(Vector3.UP)
		var length := _rng.randf_range(0.33, 0.56)
		var base := forward * age * 0.09 + Vector3.DOWN * 0.034
		var lift := 0.13 + age * 0.91
		var twist := _rng.randf_range(-0.46, 0.46)
		var phase := _rng.randf()
		var sections := 2 if i >= 7 else 1
		for j in sections + 1:
			var t := float(j) / sections
			var axis := forward * sin(lift + t * 0.87) + Vector3.UP * cos(lift + t * 0.87)
			var mid := lift + 0.435 * t
			var point := base + (forward * sin(mid) + Vector3.UP * cos(mid)) * length * t
			var tint := Color(1.0, 1.0, 0.76).lerp(Color(0.61, 0.76, 0.65), age)
			var color := Color(tint * lerpf(0.58, 1.0, t), lerpf(0.45, 1.0, t))
			_strip(point, axis, side.rotated(axis, twist * t), length * 0.21, tile, t, color, Vector2(phase, t * 0.4))
	for i in 2:
		var base := Vector3(0, -0.03, 0)
		var tip := Vector3(0.092, 0.51, -0.02) if i else Vector3(-0.054, 0.405, 0.097)
		var joint := base.lerp(tip, 0.79)
		var phase := DETAIL + 0.2 + i * 0.46
		var axis := Vector3.RIGHT if i else Vector3.BACK
		_stem(base, joint, axis, 0.003, 0.002, phase, Color(0.83, 0.8, 0.47))
		for cross_axis: Vector3 in [axis, axis.cross(Vector3.UP)]:
			_stem(joint, tip, cross_axis, 0.009, 0.005, phase, Color(1.0, 0.69, 0.4))


## Young canes break from several nodes along a tapering triangular woody
## stem. Each spray has its own angle and length. The lowest shoots sprawl
## over the ground while the growing tips stand above the fern layer.
func _bramble() -> void:
	var base := Vector3(0, -0.045, 0)
	var fork := Vector3(0.056, 0.275, -0.061)
	var direction := base.direction_to(fork)
	var phase := _rng.randf()
	for i in 3:
		var outward := direction.cross(Vector3.RIGHT).normalized().rotated(direction, i * TAU / 3.0)
		var width := direction.cross(outward)
		_stem(base + outward * 0.009, fork + outward * 0.004, width,
				sqrt(3.0) * 0.009, sqrt(3.0) * 0.004, phase, Color(0.62, 0.57, 0.48))
	for i in 7:
		var t := float(i) / 6.0
		var branch := base.lerp(fork, 1.0 - t * t * 0.88)
		var forward := Vector3.RIGHT.rotated(Vector3.UP, 2.4 * i + _rng.randf_range(-0.23, 0.23))
		var lift := 0.24 + t * 1.15
		var axis := forward * sin(lift) + Vector3.UP * cos(lift)
		var side := forward.cross(Vector3.UP).rotated(axis, _rng.randf_range(-0.55, 0.55))
		var length := _rng.randf_range(0.42, 0.59) + 0.135 * t
		var tint := Color(0.98, 1.0, 0.74).lerp(Color(0.58, 0.78, 0.64), t)
		_strip(branch, axis, side, length * 0.39, BRAMBLE, 0.0, Color(tint * 0.53, 0.55), _wind(branch, phase))
		_strip(branch + axis * length, axis, side, length * 0.39, BRAMBLE, 1.0,
				Color(tint, 1.0), Vector2(_rng.randf(), 0.37))


## Match wind at the junction between each fork and its leaves.
func _wind(point: Vector3, phase: float) -> Vector2:
	return Vector2(phase, clampf(point.y * 0.4, 0.0, 0.4))


## Use the oak blade's opaque, mottled centre as wood grain. Crossed strips
## on the taller spikes keep them visible when viewed edge-on.
func _stem(base: Vector3, end: Vector3, across: Vector3, width: float, tip: float,
		phase: float, tint: Color) -> void:
	var side := across.slide(base.direction_to(end)).normalized()
	var normal := side.cross(end - base).normalized()
	var first := _surface.vertices.size()
	for point: Vector3 in [base, end]:
		var radius := width if point == base else tip
		var wind := Vector2(phase, 0.0) if phase == DETAIL else _wind(point, phase)
		var color := Color(tint, 0.62 if point == base else 0.88)
		for sign_x: int in [-1, 1]:
			var uv := Vector2(0.375 + 0.014 * sign_x, 0.60 if point == base else 0.39)
			_surface.add_vertex(point + radius * sign_x * side, normal, side, uv, wind, color)
	_quad(first, 2)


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
	for i in 7:
		var outward := Vector3.RIGHT.rotated(Vector3.UP, 2.4 * i)
		var base := outward * sqrt(i / 7.0) * 0.145 + Vector3.DOWN * 0.038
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
		var size := _rng.randf_range(0.034, 0.055)
		var tint := Color.WHITE * _rng.randf_range(0.63, 1.0)
		for j in 3:
			var direction := outward.rotated(Vector3.UP, phase * TAU + j * TAU / 3.0)
			var axis := (direction + Vector3.UP * _rng.randf_range(-0.38, 0.32)).normalized()
			_leaf(head, axis, size, size * 0.59, 0.31, SORREL, tint, wind)

	# One pale five-petal flower reaches beyond the leaves on some plants.
	# The extra phase bands distinguish the sporadic stem and petals.
	var bloom := Vector3(0.042, 0.275, -0.025)
	for across: Vector3 in [Vector3.RIGHT, Vector3.BACK]:
		_stem(Vector3.DOWN * 0.03, bloom, across, 0.002, 0.0012, DETAIL + 0.4, Color(0.61, 0.91, 0.42))
	for i in 5:
		var outward := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 5.0)
		var axis := (outward + Vector3.UP * (0.32 - 0.45 * outward.x)).normalized()
		var side := axis.cross(Vector3.UP).normalized()
		var wind := _wind(bloom, PETAL + 0.4)
		_strip(bloom, axis, side, 0.009, SORREL, 0.0, Color(1, 0.75, 0.15), wind)
		_strip(bloom + axis * 0.019, axis, side, 0.009, SORREL, 1.0, Color(1, 0.94, 1), wind)


func _litter() -> void:
	for i in 9:
		var oak := _rng.randf() > 0.43
		var length := _rng.randf_range(0.112, 0.198) if oak else _rng.randf_range(0.072, 0.12)
		var width := length * (0.32 if oak else 0.49)
		var outward := Vector3.RIGHT.rotated(Vector3.UP, 2.4 * i)
		var axis := Vector3.RIGHT.rotated(Vector3.UP, _rng.randf() * TAU)
		var center := outward * _rng.randf_range(0.04, 0.267) + Vector3.UP * _rng.randf_range(0.006, 0.012)
		var tint := Color(1.0, _rng.randf_range(0.63, 1.0), 0.88) * _rng.randf_range(0.29, 0.81)
		_leaf(center - axis * length * 0.5, axis, length, width, _rng.randf_range(-0.14, 0.22),
				OAK if oak else BIRCH, tint, Vector2.ZERO)

	# A fallen fork with splintered ends, laid along the same ground plane.
	var joint := Vector3(0.024, 0.012, -0.01)
	var branch := Vector3(-0.105, 0.009, -0.075)
	var bark := Color(0.47, 0.45, 0.39)
	_stem(Vector3(-0.248, 0.009, -0.104), branch, Vector3.BACK, 0.013, 0.011, DETAIL, bark)
	_stem(branch, joint, Vector3.BACK, 0.011, 0.009, DETAIL, bark)
	_stem(joint, Vector3(0.265, 0.006, 0.036), Vector3.BACK, 0.009, 0.002, DETAIL, bark)
	_stem(joint, Vector3(0.121, 0.008, 0.172), Vector3.LEFT, 0.006, 0.001, DETAIL, bark)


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
