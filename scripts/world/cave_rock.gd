class_name CaveRock
extends RefCounted
## Grow a continuous shell over the union of half-metre cells. Shared corners
## keep irregular walls sealed to both rock faces, even at a three-way junction.

const GROUND := -10.0
const HEIGHT := 3.8
const PORTAL := -48 # Half-metre grid, 24 m behind the lip.
const CORNERS := [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.ONE, Vector2i.DOWN]
const NEIGHBOURS := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
# The shelves and undercuts of a fractured bed. The spacing follows the
# bedding dip, independent of where the room designer split the floor plan.
const BEDS := [0.0, 0.09, 0.20, 0.33, 0.39, 0.43, 0.56, 0.69, 0.73, 0.84, 0.92, 1.0]
const LEDGES := [0.55, 0.2, -0.2, 0.15, 0.48, -0.54, -0.08, 0.45, -0.28, -0.40, 0.04, 0.75]

var _rng := RandomNumberGenerator.new()
var _noise := FastNoiseLite.new()
var _den := false
var _cells: Dictionary[Vector2i, bool] = {}
var _points: Dictionary[Vector2i, int] = {}
var _inward: Dictionary[Vector2i, Vector2] = {}
var _rims: Dictionary[Vector2i, int] = {}
var _edges: Array[Vector4i] = []
var _vertices := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _faces := PackedInt32Array()
var _floor_indices := 0
var _wall_indices := 0
var _collision := PackedVector3Array()


static func build(parent: Node3D, site_seed: int, rooms: Array[Rect2], den: bool) -> void:
	if rooms.is_empty():
		return
	var cave := CaveRock.new()
	cave.generate(site_seed, rooms, den)
	cave.install(parent)


## This instance owns all buffers. No scene tree or shared mesh access on the worker.
func generate(site_seed: int, rooms: Array[Rect2], den: bool) -> void:
	_rng.seed = site_seed ^ 0x4CB31
	_noise.seed = _rng.randi()
	_noise.frequency = 1.0
	_noise.fractal_octaves = 3
	_den = den
	_outline(rooms)
	_shell()
	_deposits()
	for i in _normals.size():
		_normals[i] = _normals[i].normalized()
	_collision.resize(_wall_indices)
	for i in _wall_indices:
		_collision[i] = _vertices[_faces[i]]


func _outline(rooms: Array[Rect2]) -> void:
	for rect in rooms:
		for z in range(roundi(rect.position.y * 2), roundi(rect.end.y * 2)):
			for x in range(roundi(rect.position.x * 2), roundi(rect.end.x * 2)):
				_cells[Vector2i(x, z)] = true
	for cell in _cells:
		for side in 4:
			var a: Vector2i = cell + CORNERS[side]
			_points[a] = 0
			if _cells.has(cell + NEIGHBOURS[side]):
				continue
			var b: Vector2i = cell + CORNERS[(side + 1) % 4]
			if a.y == PORTAL and b.y == PORTAL and maxi(absi(a.x), absi(b.x)) <= 5:
				continue
			var inward := -Vector2(NEIGHBOURS[side])
			_inward[a] = _inward.get(a, Vector2.ZERO) + inward
			_inward[b] = _inward.get(b, Vector2.ZERO) + inward
			_edges.append(Vector4i(a.x, a.y, b.x, b.y))


func _portal(p: Vector2i) -> bool:
	return p.y == PORTAL and absi(p.x) <= 5


func _height(p: Vector2i) -> float:
	if _portal(p):
		return HEIGHT
	var variation := _noise.get_noise_2d(p.x * 0.12, p.y * 0.12) * 0.72
	var fracture := _noise.get_noise_2d(p.x * 0.63, p.y * 0.63) * 0.36
	var vault := -0.18 if _inward.has(p) else 0.0
	return HEIGHT + clampf(variation + fracture + vault, -0.44, 0.55)


func _rim_offset(p: Vector2i, height: float) -> Vector3:
	if not _inward.has(p) or _portal(p):
		return Vector3.ZERO
	var n := _inward[p].normalized()
	var erosion := _noise.get_noise_3d(p.x * 0.38, height, p.y * 0.38)
	# Roll the ceiling into the wall. Keep the offset smaller than half
	# a cell so that even short corners cannot fold back on themselves.
	var offset := clampf(erosion * (0.18 if _den else 0.29) + 0.03 * height, -0.17, 0.18)
	return Vector3(n.x, 0, n.y) * offset


func _shell() -> void:
	for p in _points:
		_points[p] = _vertices.size()
		var rim := _inward.has(p)
		var base := Vector3(p.x * 0.5, GROUND, p.y * 0.5)
		var height := _height(p)
		_add(base + _rim_offset(p, 0.0), 0.54 if rim else 1.0)
		_add(base + Vector3.UP * height + _rim_offset(p, height), 0.62 if rim else 0.89)
	# Keep each collision layer contiguous in the final triangle array.
	for p in _cells:
		_quad(_points[p], _points[p + Vector2i.RIGHT], _points[p + Vector2i.ONE], _points[p + Vector2i.DOWN])
	_floor_indices = _faces.size()
	for p in _cells:
		_quad(_points[p] + 1, _points[p + Vector2i.DOWN] + 1, _points[p + Vector2i.ONE] + 1, _points[p + Vector2i.RIGHT] + 1)

	for p in _inward:
		_rims[p] = _vertices.size()
		_wall_column(p)
	for edge in _edges:
		var a := _rims[Vector2i(edge.x, edge.y)]
		var b := _rims[Vector2i(edge.z, edge.w)]
		for i in BEDS.size() - 1:
			_quad(a + i, a + i + 1, b + i + 1, b + i)
	_wall_indices = _faces.size()


func _wall_column(p: Vector2i) -> void:
	var x := p.x * 0.5
	var z := p.y * 0.5
	var normal := _inward[p].normalized()
	var floor_index := _points[p]
	var height := _vertices[floor_index + 1].y - GROUND
	var tilt := _noise.get_noise_2d(x * 0.18, z * 0.18) * 0.36
	var erosion := _noise.get_noise_2d(x * 0.41, z * 0.41)
	for i in BEDS.size():
		var t: float = BEDS[i]
		var y := t * height
		if i == 0 or i == BEDS.size() - 1:
			_add(_vertices[floor_index + int(i > 0)], 0.60)
			continue
		var profile := _noise.get_noise_3d(x * 0.7, y * 1.2, z * 0.7)
		y += tilt * sin(PI * t) + profile * 0.083
		var ridge: float = erosion * 0.85 + profile + LEDGES[i] * 0.68
		var offset := clampf(ridge * 0.21, -0.2, 0.2) if _den else clampf(ridge * 0.37, -0.39, 0.28)
		if _portal(p):
			offset = 0.0
		var light := clampf(0.79 + ridge * 0.32, 0.42, 1.0)
		_add(Vector3(x + normal.x * offset, y + GROUND, z + normal.y * offset), light)


## Radial sections are widest at the roots of the hanging calcite, with
## fluting along the vertical axis. Broken scree has a much blunter cap.
func _formation(origin: Vector3, radius: float, length: float, hanging: bool) -> void:
	var sides := 7 if hanging else 6
	var start := _vertices.size()
	var direction := -1.0 if hanging else 1.0
	var profile := [1.0, 0.71, 0.46, 0.22, 0.08] if hanging else [0.85, 1.0, 0.63]
	var phase := _rng.randf_range(0, TAU)
	var skew := Vector3(_rng.randf_range(-0.19, 0.19), 0, _rng.randf_range(-0.19, 0.19)) * radius
	for row in profile.size():
		var t := float(row) / profile.size()
		var pivot := origin + Vector3.UP * length * direction * t + skew * t
		for i in sides:
			var angle := phase + TAU * i / sides
			var relief := Vector3(cos(angle), _rng.randf_range(-0.12, 0.12), sin(angle))
			var r: float = radius * profile[row] * (0.88 + 0.1 * sin(3.0 * angle) + _rng.randf_range(-0.06, 0.06))
			_add(pivot + relief * r, 0.56 + t * 0.42, hanging)
	var tip := _vertices.size()
	_add(origin + Vector3.UP * length * direction + skew, 1.0, hanging)
	for i in sides:
		var a := start + i
		var b := start + (i + 1) % sides
		if hanging:
			var swap := a
			a = b
			b = swap
		for row in profile.size() - 1:
			_quad(a, b, b + sides, a + sides)
			a += sides
			b += sides
		_triangle(a, b, tip)


func _deposits() -> void:
	var until_cluster := _rng.randi_range(2, 8)
	for edge in _edges:
		var p := Vector2i(edge.x, edge.y)
		if p.y >= PORTAL - 2:
			continue
		var n := _inward[p].normalized()
		var inward := Vector3(n.x, 0, n.y)
		var base := Vector3(p.x * 0.5, GROUND, p.y * 0.5)
		# A broken fringe, dense in hollows, with scattered angular flakes.
		if _rng.randf() < (0.20 if _den else 0.42):
			var radius := _rng.randf_range(0.08, 0.20)
			_formation(base + Vector3.DOWN * 0.04, radius, radius * _rng.randf_range(0.9, 1.75), false)
			for i in _rng.randi_range(1, 3):
				var flake := base.lerp(Vector3(edge.z * 0.5, GROUND, edge.w * 0.5), _rng.randf())
				flake += inward * _rng.randf_range(0.10, 0.23)
				_formation(flake + Vector3.DOWN * 0.008, _rng.randf_range(0.026, 0.067), _rng.randf_range(0.02, 0.06), false)
		until_cluster -= 1
		if until_cluster <= 0:
			until_cluster = _rng.randi_range(13, 32) if _den else _rng.randi_range(9, 22)
			_dripstone(base + inward * 0.65)


func _dripstone(base: Vector3) -> void:
	var tip := GROUND + _rng.randf_range(3.02, 3.21)
	for i in _rng.randi_range(4, 9):
		var root := base
		var radius := _rng.randf_range(0.25, 0.42)
		if i > 0:
			var step := Vector3.RIGHT.rotated(Vector3.UP, _rng.randf_range(0, TAU))
			root += step * _rng.randf_range(0.12, 0.53)
			radius = _rng.randf_range(0.08, 0.21)
		# Sink the root into the highest corner of the ceiling tile so a
		# cluster can safely straddle a steep fracture or an eroded alcove.
		var cell := Vector2i(floori(root.x * 2.0), floori(root.z * 2.0))
		if not _cells.has(cell):
			continue
		for corner: Vector2i in CORNERS:
			root.y = maxf(root.y, _vertices[_points[cell + corner] + 1].y)
		root.y += radius * 0.6
		var end := tip if i == 0 else lerpf(tip, root.y, _rng.randf_range(0.1, 0.49))
		_formation(root, radius, root.y - end, true)


func _add(point: Vector3, light: float, calcite := false) -> void:
	# Occlusion and mineral choice interpolate independently of texture UVs.
	_colors.append(Color(light, 1.0 if calcite else 0.0, 0.0))
	_vertices.append(point)
	_normals.append(Vector3.ZERO)


func _triangle(a: int, b: int, c: int) -> void:
	_faces.append(a)
	_faces.append(b)
	_faces.append(c)
	var normal := (_vertices[c] - _vertices[a]).cross(_vertices[b] - _vertices[a]).normalized()
	_normals[a] += normal
	_normals[b] += normal
	_normals[c] += normal


func _quad(a: int, b: int, c: int, d: int) -> void:
	_triangle(a, b, c)
	_triangle(a, c, d)


func install(parent: Node3D) -> void:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _vertices
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_INDEX] = _faces
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var rock := MeshInstance3D.new()
	rock.name = "CaveRock"
	rock.mesh = mesh
	rock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	parent.add_child(rock)
	var material := ShaderMaterial.new()
	material.shader = preload("res://assets/shaders/cave_rock.gdshader")
	material.set_shader_parameter("rock_albedo", preload("res://assets/textures/vegetation/mossy_rock_diff_2k.jpg"))
	material.set_shader_parameter("rock_normal", preload("res://assets/textures/vegetation/mossy_rock_nor_gl_2k.jpg"))
	material.set_shader_parameter("rock_roughness", preload("res://assets/textures/vegetation/mossy_rock_rough_2k.jpg"))
	rock.material_override = material
	var ground := _add_collision(parent, "CaveFloor", 1, _collision.slice(0, _floor_indices))
	var walls := _add_collision(parent, "CaveWalls", 2, _collision.slice(_floor_indices, _wall_indices))
	preload("res://scripts/world/underground_blast.gd").install(rock, [ground, walls], GROUND)


func _add_collision(parent: Node3D, label: String, layer: int, faces: PackedVector3Array) -> StaticBody3D:
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	var body := StaticBody3D.new()
	body.name = label
	body.collision_layer = layer
	body.collision_mask = 0
	body.add_child(collision)
	parent.add_child(body)
	return body
