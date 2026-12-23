extends Node3D
## Keep the high-density meadow meshes near the inspection camera. A fixed
## random stream per cell reproduces every clump when returning to a view.

const Valley := preload("valley.gd")
const CELL := 8
const RADIUS := 3
const MATERIAL := preload("res://assets/shaders/grass_material.tres")
# At most 5.7 MiB of instance data, even if every candidate survives.
const CACHE_LIMIT := 256


class Cell:
	var coord: Vector2i
	var buffer := PackedFloat32Array()
	var patch: int

	func _init(key: Vector2i) -> void:
		coord = key


var _land: Valley
var _home: Dictionary[Vector2i, Cell] = {}
var _patches: Array[ArrayMesh] = []
var _cells := {}
var _cuts := {}
var _last := Vector2i.MAX
var _pending: Array[Vector2i] = []


func plant(land: Valley) -> void:
	_land = land
	_home.clear()
	var grass := MATERIAL.duplicate() as ShaderMaterial
	grass.set_shader_parameter("color_lush", Color("507332"))
	grass.set_shader_parameter("color_dry", Color("8c853f"))
	grass.set_shader_parameter("color_tip", Color("d5b965"))
	grass.set_shader_parameter("wind_strength", 0.105)
	grass.set_shader_parameter("fade_start", 14.0)
	grass.set_shader_parameter("fade_end", 23.0)
	for kind in ["oat", "bent", "fescue"]:
		var patch := GrassMeshBuilder.meadow_patch(kind)
		patch.surface_set_material(0, grass)
		_patches.append(patch)


func _process(_delta: float) -> void:
	var eye := get_viewport().get_camera_3d().global_position
	var key := Vector2i(floori(eye.x / CELL), floori(eye.z / CELL))
	if key != _last:
		var jump := _last == Vector2i.MAX or key.distance_squared_to(_last) > 2
		_refresh(key)
		_last = key
		if jump:
			_fill(_pending.size())
	# Regular flight exposes 7–13 new cells at a time. Spread the outer
	# ring across frames while its new clumps are still beyond the fade.
	if not _pending.is_empty():
		_fill(1)


## Finish the entire ring before showing a new viewpoint. While the main
## thread waits, the terrain and neighbour indices stay read-only. Each
## worker writes only its own cell. Attach the results in the original order.
func _fill(count: int) -> void:
	var cells: Array[Cell] = []
	var missing: Array[Cell] = []
	for i in count:
		var coord: Vector2i = _pending.pop_back()
		var cell := _home.get(coord) as Cell
		if not cell:
			cell = Cell.new(coord)
			missing.append(cell)
			# The home valley is fixed after planting. Outside it, streaming
			# replaces the trees, rocks and logs that determine blocked sites.
			var end := (coord + Vector2i.ONE) * CELL
			if Valley.HOME.has_point(coord * CELL) and Valley.HOME.has_point(end):
				if _home.size() >= CACHE_LIMIT:
					_home.erase(_home.keys()[0])
				_home[coord] = cell
		cells.append(cell)
	if missing.size() > 1:
		var task := WorkerThreadPool.add_group_task(_sample.bind(missing, _land, _patches.size()),
				missing.size(), -1, true, "Alpine grass")
		WorkerThreadPool.wait_for_group_task_completion(task)
	elif missing.size() == 1:
		_sample(0, missing, _land, _patches.size())
	for cell in cells:
		_cells[cell.coord] = _tufts(cell)


func _refresh(key: Vector2i) -> void:
	_pending.clear()
	for coord: Vector2i in _cells.keys():
		var offset := (coord - key).abs()
		if maxi(offset.x, offset.y) > RADIUS:
			if _cells[coord]:
				_cells[coord].queue_free()
			_cells.erase(coord)
	for z in range(key.y - RADIUS, key.y + RADIUS + 1):
		for x in range(key.x - RADIUS, key.x + RADIUS + 1):
			var coord := Vector2i(x, z)
			if not _cells.has(coord):
				_pending.append(coord)


static func _sample(index: int, jobs: Array[Cell], land: Valley, patch_count: int) -> void:
	var cell := jobs[index]
	var coord := cell.coord
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([land.seed, coord, 48])
	var data := PackedFloat32Array()
	for i in 365:
		var x := (coord.x + rng.randf()) * CELL
		var z := (coord.y + rng.randf()) * CELL
		var bank: float = land.bank(x, z)
		if bank < 0.9 or land.blocked(x, z):
			continue
		var y: float = land.height(x, z)
		if y - land.datum(z) > 128:
			continue
		var slope: float = land.slope(x, z)
		if slope > 0.86:
			continue
		var cover: float = land.tree_cover(x, z)
		var size := rng.randf_range(0.48, 1.36) * (1.0 - 0.53 * cover) * smoothstep(0.9, 2.5, bank)
		var yaw := TAU * rng.randf()
		var c := cos(yaw) * 1.34
		var s := sin(yaw) * 1.34
		var dry := clampf(0.33 + 0.21 * sin(x * 0.73 + z) + rng.randf_range(-0.15, 0.15) - 0.25 * cover, 0, 1)
		data.append_array([c, 0, s, x, 0, size, 0, y - 0.039, -s, 0, c, z, dry, rng.randf(), 0, 0.75])
	cell.buffer = data
	cell.patch = rng.randi() % patch_count


func clear_blast(point: Vector3, radius: float) -> void:
	var start := Vector2i(floori((point.x - radius) / CELL), floori((point.z - radius) / CELL))
	var end := Vector2i(floori((point.x + radius) / CELL), floori((point.z + radius) / CELL))
	for z in range(start.y, end.y + 1):
		for x in range(start.x, end.x + 1):
			var key := Vector2i(x, z)
			_cuts.get_or_add(key, []).append(Vector4(point.x, point.y, point.z, radius))
			if _cells.get(key):
				_cells[key].queue_free()
				var cell := _home.get(key) as Cell
				if not cell:
					cell = Cell.new(key)
					_sample(0, [cell], _land, _patches.size())
				_cells[key] = _tufts(cell)


func _tufts(cell: Cell) -> MultiMeshInstance3D:
	var data := cell.buffer
	for mark: Vector4 in _cuts.get(cell.coord, []):
		var point := Vector3(mark.x, mark.y, mark.z)
		for i in range(data.size() - 16, -1, -16):
			var foot := Vector3(data[i + 3], data[i + 7], data[i + 11])
			if foot.distance_squared_to(point) < mark.w * mark.w:
				var tail := data.size() - 16
				for j in 16:
					data[i + j] = data[tail + j]
				data.resize(tail)
	if data.is_empty():
		return null
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_custom_data = true
	batch.mesh = _patches[cell.patch]
	batch.instance_count = data.size() / 16
	batch.buffer = data
	var field := MultiMeshInstance3D.new()
	field.multimesh = batch
	field.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(field)
	return field
