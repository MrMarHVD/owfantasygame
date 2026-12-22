extends StaticBody3D
## A single surveyed surface. Share normals across patch boundaries and
## retain the same +X to +Z diagonal for collision and planting.
const Plan := preload("res://scripts/world/crown_plan.gd")
const SURFACE := preload("res://assets/shaders/terrain_material.tres")
const Blast := preload("res://scripts/world/blast_crater.gd")
const CELLS := 32
const SIDE := CELLS + 1
const SIZE := CELLS * Plan.STEP
const DIV := 4
const PITCH := Plan.STEP / DIV
const ROW := DIV + 1

signal excavated(point: Vector3, radius: float)


class Patch extends MeshInstance3D:
	var solid: CollisionShape3D
	var cells: Dictionary[int, Vector2i] = {}
	var original: Array


var _patches: Dictionary[Vector2i, Patch] = {}
var _depths: Dictionary[Vector2i, float] = {}
var _fine: Dictionary[Vector2i, bool] = {}
var _indices := PackedInt32Array()


static func build(parent: Node3D) -> void:
	var terrain := new()
	terrain.name = "Survey"
	parent.add_child(terrain)
	terrain.add_to_group(&"blast_terrain")
	terrain.add_to_group(&"blast_water")
	terrain._survey()


func _survey() -> void:
	var material := ShaderMaterial.new()
	material.shader = preload("res://assets/shaders/crown_ground.gdshader")
	for key in ["grass_albedo", "grass_normal", "grass_roughness", "dirt_albedo", "dirt_normal",
			"rock_albedo", "rock_normal", "macro_noise", "caustics"]:
		material.set_shader_parameter(key, SURFACE.get_shader_parameter(key))
	material.set_shader_parameter("trail", preload("res://assets/textures/highroad_lane/rocky_trail_02_diff_2k.jpg"))
	material.set_shader_parameter("rut", preload("res://assets/textures/highroad_lane/rocky_trail_02_nor_gl_2k.jpg"))
	material.set_shader_parameter("grit_arm", preload("res://assets/textures/highroad_lane/rocky_trail_02_arm_1k.jpg"))
	material.set_shader_parameter("block", preload("res://assets/textures/highroad_village/sandstone_cracks_diff_1k.jpg"))
	material.set_shader_parameter("cut", preload("res://assets/textures/highroad_village/sandstone_cracks_nor_gl_1k.jpg"))
	var cover := ImageTexture.create_from_image(load("res://data/crown/cover.res"))
	material.set_shader_parameter("cover", cover)
	material.set_shader_parameter("grid", Vector2(cover.get_size()) * Plan.STEP)
	for j in CELLS:
		for i in CELLS:
			var k := j * SIDE + i
			_indices.append_array(PackedInt32Array([k, k+1, k+SIDE, k+1, k+SIDE+1, k+SIDE]))
	for z in range(-Plan.HALF_Z, Plan.HALF_Z, int(SIZE)):
		for x in range(-Plan.HALF_X, Plan.HALF_X, int(SIZE)):
			_patch(material, x, z)


func _patch(material: Material, x: int, z: int) -> void:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	points.resize(SIDE * SIDE)
	normals.resize(points.size())
	var step := Plan.STEP
	var highest := Plan.SEA_BED
	for j in SIDE:
		for i in SIDE:
			var u := x + i * step
			var v := z + j * step
			var h := Plan.get_height(u, v)
			highest = maxf(highest, h)
			points[j * SIDE + i] = Vector3(u, h, v)
			normals[j * SIDE + i] = Vector3(Plan.get_height(u - step, v) - Plan.get_height(u + step, v),
					step * 2, Plan.get_height(u, v - step) - Plan.get_height(u, v + step)).normalized()
	if highest <= Plan.SEA_BED:
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = _indices
	var patch := Patch.new()
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	patch.mesh = mesh
	patch.original = arrays
	patch.material_override = material
	add_child(patch)
	_patches[Vector2i(x / SIZE, z / SIZE)] = patch
	if highest > -4:
		var solid := CollisionShape3D.new()
		solid.shape = mesh.create_trimesh_shape()
		add_child(solid)
		patch.solid = solid


## Interpolate the same triangles used for ground contact, including where
## an excavation crosses sea level or changes a station's arrival height.
func height(x: float, z: float) -> float:
	var base := Plan.get_height(x, z)
	if _depths.is_empty():
		return base
	var uv := Vector2(x, z) / PITCH
	var key := Vector2i(uv.floor())
	uv -= Vector2(key)
	var east: float = _depths.get(key + Vector2i.RIGHT, 0.0)
	var south: float = _depths.get(key + Vector2i.DOWN, 0.0)
	if uv.x + uv.y <= 1.0:
		return base - east * uv.x - south * uv.y - _depths.get(key, 0.0) * (1.0 - uv.x - uv.y)
	return base - east * (1.0 - uv.y) - south * (1.0 - uv.x) \
			- _depths.get(key + Vector2i.ONE, 0.0) * (uv.x + uv.y - 1.0)


func blast_water_level(_point: Vector3) -> float:
	return 0.0


func blast_material(point: Vector3) -> StringName:
	var p := to_local(point)
	if Vector2(p.x / 256.0, p.z / 192.0).length_squared() <= 1.0 or Plan.beach(p.x, p.z) >= 0.5:
		return &"sand"
	return &"earth"


## Keep the 2 m survey away from impacts. Sample just the disturbed ground
## at 50 cm, sharing depths across patches and overlapping strikes.
func excavate(point: Vector3, radius: float) -> bool:
	var local := to_local(point)
	var center := Vector2(local.x, local.z)
	var home: Patch = _patches.get(Vector2i((center / SIZE).floor()))
	if radius <= 0.0 or not home or not home.solid:
		return false
	var extent := Vector2.ONE * radius
	var first := Vector2i(((center - extent) / PITCH).floor())
	var last := Vector2i(((center + extent) / PITCH).ceil())
	var changed := false
	var affected := false
	for z in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var key := Vector2i(x, z)
			var p := Vector2(key) * PITCH
			var depth := Blast.depth(p - center, radius)
			if depth <= 0.0:
				continue
			# Stop at the stadium footings, including the fixed tunnel floor.
			# Taper both approaches so the retaining walls stay supported.
			var offset := Plan.offset(p.x, p.y)
			depth = minf(depth, 0.62 * maxf(-offset - 0.5, offset - 129.0))
			affected = affected or depth > 0.0
			if depth > _depths.get(key, 0.0):
				_depths[key] = depth
				changed = true
	if not changed:
		return affected
	# Include one undisturbed sample for central differences at the edge.
	var dirty: Dictionary[Patch, bool] = {}
	first = Vector2i(((center - extent - Vector2.ONE * PITCH) / Plan.STEP).floor())
	last = Vector2i(((center + extent + Vector2.ONE * PITCH) / Plan.STEP).floor())
	for z in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var cell := Vector2i(x, z)
			var coord := Vector2i((Vector2(cell) / CELLS).floor())
			var patch: Patch = _patches.get(coord)
			if patch:
				var offset := cell - coord * CELLS
				patch.cells[offset.y * CELLS + offset.x] = cell
				_fine[cell] = true
				dirty[patch] = true
				# A prior cut in the next patch may now share a refined edge.
				for direction: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
					var other := cell + direction
					if _fine.has(other):
						dirty[_patches[Vector2i((Vector2(other) / CELLS).floor())]] = true
	for patch: Patch in dirty:
		_rebuild(patch)
	excavated.emit(local, radius)
	return true


func _rebuild(patch: Patch) -> void:
	var points: PackedVector3Array = patch.original[Mesh.ARRAY_VERTEX].duplicate()
	var normals: PackedVector3Array = patch.original[Mesh.ARRAY_NORMAL].duplicate()
	var depths := PackedVector2Array()
	depths.resize(points.size())
	var indices := PackedInt32Array()
	var slots: Dictionary[Vector2i, int] = {}
	var cells := patch.cells.keys()
	cells.sort()
	var start := 0
	for index: int in cells:
		if index * 6 > start:
			indices.append_array(_indices.slice(start, index * 6))
		start = (index + 1) * 6
		var cell := patch.cells[index]
		# Adjacent coarse cells have no mid-edge vertices. Snap the outer
		# strip to their corners and skip collapsed triangles to avoid cracks.
		var west := not _fine.has(cell + Vector2i.LEFT)
		var east := not _fine.has(cell + Vector2i.RIGHT)
		var north := not _fine.has(cell + Vector2i.UP)
		var south := not _fine.has(cell + Vector2i.DOWN)
		var grid := PackedInt32Array()
		for j in ROW:
			for i in ROW:
				var u := i
				var v := j
				if (west and i == 0) or (east and i == DIV):
					v = 0 if j < DIV / 2 else DIV
				if (north and j == 0) or (south and j == DIV):
					u = 0 if i < DIV / 2 else DIV
				var key := cell * DIV + Vector2i(u, v)
				if not slots.has(key):
					slots[key] = points.size()
					var p := Vector2(key) * PITCH
					var depth: float = _depths.get(key, 0.0)
					points.append(Vector3(p.x, Plan.get_height(p.x, p.y) - depth, p.y))
					normals.append(_normal(key, p))
					depths.append(Vector2(depth, 0.0))
				grid.append(slots[key])
		for j in DIV:
			for i in DIV:
				var k := j * ROW + i
				var a := grid[k]
				var b := grid[k + 1]
				var c := grid[k + ROW]
				var d := grid[k + ROW + 1]
				if a != b and a != c and b != c:
					indices.append_array(PackedInt32Array([a, b, c]))
				if b != d and c != d and b != c:
					indices.append_array(PackedInt32Array([b, d, c]))
	indices.append_array(_indices.slice(start))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = depths
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	patch.mesh = mesh
	if patch.solid:
		patch.solid.shape = mesh.create_trimesh_shape()


func _normal(key: Vector2i, p: Vector2) -> Vector3:
	var dx := Plan.get_height(p.x - Plan.STEP, p.y) - Plan.get_height(p.x + Plan.STEP, p.y)
	var dz := Plan.get_height(p.x, p.y - Plan.STEP) - Plan.get_height(p.x, p.y + Plan.STEP)
	dx += DIV * (_depths.get(key + Vector2i.RIGHT, 0.0) - _depths.get(key + Vector2i.LEFT, 0.0))
	dz += DIV * (_depths.get(key + Vector2i.DOWN, 0.0) - _depths.get(key + Vector2i.UP, 0.0))
	return Vector3(dx, Plan.STEP * 2.0, dz).normalized()
