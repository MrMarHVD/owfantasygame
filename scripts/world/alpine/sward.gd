extends Node3D
## Keep the high-density meadow meshes near the inspection camera. A fixed
## random stream per cell reproduces every clump when returning to a view.

const CELL := 8
const RADIUS := 3
const MATERIAL := preload("res://assets/shaders/grass_material.tres")
var _land: RefCounted
var _patches: Array[ArrayMesh] = []
var _cells := {}
var _last := Vector2i.MAX


func plant(land: RefCounted) -> void:
	_land = land
	var grass := MATERIAL.duplicate() as ShaderMaterial
	grass.set_shader_parameter("color_lush", Color("608234"))
	grass.set_shader_parameter("color_dry", Color("a59e44"))
	grass.set_shader_parameter("color_tip", Color("e4c16d"))
	grass.set_shader_parameter("wind_strength", 0.105)
	grass.set_shader_parameter("fade_start", 14.0)
	grass.set_shader_parameter("fade_end", 23.0)
	for kind in ["oat", "bent", "fescue"]:
		var patch := GrassMeshBuilder.meadow_patch(kind)
		patch.surface_set_material(0, grass)
		_patches.append(patch)


func _process(_delta: float) -> void:
	var eye := get_viewport().get_camera_3d().position
	var key := Vector2i(floori(eye.x / CELL), floori(eye.z / CELL))
	if key == _last:
		return
	_last = key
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
				_cells[coord] = _tufts(coord)


func _tufts(coord: Vector2i) -> MultiMeshInstance3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([_land.seed, coord, 48])
	var data := PackedFloat32Array()
	for i in 310:
		var x := (coord.x + rng.randf()) * CELL
		var z := (coord.y + rng.randf()) * CELL
		var bank: float = absf(x - _land.river_x(z)) - _land.width(z)
		if bank < 0.9 or absf(x) > 80 or z < -150 or z > 100:
			continue
		var y: float = _land.height(x, z)
		var slope: float = _land.slope(x, z)
		if slope > 0.86:
			continue
		var cover: float = _land.tree_cover(x, z)
		var size := rng.randf_range(0.48, 1.36) * (1.0 - 0.53 * cover) * smoothstep(0.9, 2.5, bank)
		var yaw := TAU * rng.randf()
		var c := cos(yaw) * 1.34
		var s := sin(yaw) * 1.34
		var dry := clampf(0.33 + 0.21 * sin(x * 0.73 + z) + rng.randf_range(-0.15, 0.15) - 0.25 * cover, 0, 1)
		data.append_array([c, 0, s, x, 0, size, 0, y - 0.039, -s, 0, c, z, dry, rng.randf(), 0, 0.75])
	if data.is_empty():
		return null
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_custom_data = true
	batch.mesh = _patches[rng.randi() % _patches.size()]
	batch.instance_count = data.size() / 16
	batch.buffer = data
	var field := MultiMeshInstance3D.new()
	field.multimesh = batch
	field.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(field)
	return field
