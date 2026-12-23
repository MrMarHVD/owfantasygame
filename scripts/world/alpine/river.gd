extends RefCounted
## A glacial stream. Channel coordinates follow each bend, and stones leave
## persistent trails of aerated water that animate with the current.

const CURRENT := preload("river_current.gdshader")
const STONE := preload("river_stone.gdshader")
const SCULPTS := [
	preload("res://assets/models/vegetation/rock_boulder_b.glb"),
	preload("res://assets/models/vegetation/rock_boulder_a.glb"),
	preload("res://assets/models/vegetation/rock_round.glb"),
	preload("res://assets/models/vegetation/rock_stone_a.glb"),
	preload("res://assets/models/vegetation/rock_stone_b.glb"),
]
const COLUMNS := 48
const BANK := 1.12  # Extend a little way under the shoreline.
const PATCH := 40

var _land: RefCounted
var _lane := 0
var _random := RandomNumberGenerator.new()
var _meshes: Array[Mesh] = []
var _batches := {}
var _wakes: Array[Vector3] = []  # Channel fraction, z, radius.


func build(parent: Node3D, land: RefCounted) -> void:
	_land = land
	_random.seed = land.seed ^ 0x676C6163
	_meshes.clear()
	_batches.clear()
	_wakes.clear()
	_meshes = sculpts()
	_scatter()
	_finish(parent, _channel(-500, 240, 0))
	_spray(parent, -75.8)
	_spray(parent, -31.8)
	_mirror(parent, -9.0)


static func sculpts() -> Array[Mesh]:
	var result: Array[Mesh] = []
	for sculpt: PackedScene in SCULPTS:
		var model := sculpt.instantiate()
		var rock := model as MeshInstance3D
		if not rock:
			rock = model.find_children("*", "MeshInstance3D")[0]
		result.append(rock.mesh)
		model.free()
	return result


## A reach owns its riffles and bars. Both ends lie in an undisturbed
## pool so independent meshes meet with matching displacement and foam.
func reach(land: RefCounted, key: Vector2i, step: int, meshes: Array[Mesh]) -> ArrayMesh:
	_land = land
	var area: Rect2i = land.bounds(key)
	_lane = land.basin(area.get_center().x)
	_meshes = meshes
	_random.seed = WorldGen.chunk_seed(key, land.seed + 6781)
	if step <= 4:
		for i in range(6, area.size.y - 10, 4):
			var z := area.position.y + i + _random.randf_range(-1, 1)
			var steep := _drop(z) > .21
			for j in (3 if steep else 1):
				var bank := _side() * _random.randf_range(.76, 1.19)
				if steep or _random.randf() < .28:
					bank = _random.randf_range(-.8, .8)
				var r := _random.randf_range(.55, 1.68)
				_stone(bank, z, r)
				for k in _random.randi_range(1, 3):
					_stone(bank + _random.randfn(0, .14), z + _random.randfn(0, .7), r * _random.randf_range(.24, .59))
			var margin := _side() * _random.randf_range(.89, 1.18)
			for j in _random.randi_range(13, 28):
				_stone(_random.randfn(margin, .089), z + _random.randfn(0, 1.18),
						.055 + .37 * pow(_random.randf(), 3), true)
		_apron(land.chute(key.y, _lane).y)
	return _channel(area.position.y, area.end.y, step)


func attach(parent: Node3D, mesh: ArrayMesh, row: int, close: bool) -> void:
	_finish(parent, mesh)
	if close:
		var toe: float = _land.chute(row, _lane).y
		_spray(parent, toe)
		_mirror(parent, toe + 14)


func _finish(parent: Node3D, mesh: ArrayMesh) -> void:
	_place_stones(parent)
	var current := ShaderMaterial.new()
	current.shader = CURRENT
	current.set_shader_parameter("wind", preload("res://assets/textures/water/wind.png"))
	var surface := MeshInstance3D.new()
	surface.name = "GlacialCurrent"
	surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	surface.mesh = mesh
	surface.material_override = current
	parent.add_child(surface)


func _mirror(parent: Node3D, z: float) -> void:
	var mirror := ReflectionProbe.new()
	mirror.name = "BankReflections"
	mirror.position = Vector3(_land.river_x(z, _lane), _land.water(z, _lane) + 0.85, z)
	mirror.size = Vector3(34.0, 10.0, 41.0)
	mirror.update_mode = ReflectionProbe.UPDATE_ONCE
	mirror.blend_distance = 4.0
	mirror.max_distance = 34.0
	mirror.mesh_lod_threshold = 4.0
	mirror.enable_shadows = false
	mirror.intensity = 0.87
	parent.add_child(mirror)


## Upward spray at the foot of each chute falls back under gravity.
func _spray(parent: Node3D, z: float) -> void:
	var droplet := SphereMesh.new()
	droplet.radius = 0.031
	droplet.height = 0.105
	droplet.radial_segments = 5
	droplet.rings = 2
	var ice := StandardMaterial3D.new()
	ice.albedo_color = Color("d2eef2")
	ice.emission_enabled = true
	ice.emission = Color("70909a")
	ice.roughness = 0.15
	droplet.material = ice
	var spray := CPUParticles3D.new()
	spray.name = "CascadeSpray%d" % int(-z)
	spray.position = Vector3(_land.river_x(z, _lane), _land.water(z, _lane) + 0.06, z)
	spray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spray.visibility_range_end = 80.0
	spray.mesh = droplet
	spray.use_fixed_seed = true
	spray.seed = _random.randi()
	spray.amount = 370
	spray.lifetime = 0.96
	spray.preprocess = 1.0
	spray.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	spray.emission_box_extents = Vector3(_land.width(z, _lane) * 0.86, 0.08, 0.57)
	spray.direction = Vector3(0.0, 0.94, 0.34)
	spray.spread = 49.0
	spray.gravity = Vector3.DOWN * 9.8
	spray.initial_velocity_min = 1.6
	spray.initial_velocity_max = 5.1
	spray.scale_amount_min = 0.44
	spray.scale_amount_max = 1.0
	spray.particle_flag_align_y = true
	parent.add_child(spray)

	# A denser, drifting veil catches the light over the plunge pool.
	var vapour := FogVolume.new()
	vapour.name = "Spindrift%d" % int(-z)
	vapour.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
	vapour.position = spray.position + Vector3(0.0, 0.57, 0.0)
	vapour.size = Vector3(_land.width(z, _lane) * 2.2, 4.8, 6.0)
	var mist := ShaderMaterial.new()
	mist.shader = preload("river_spray.gdshader")
	mist.set_shader_parameter("weather", preload("res://assets/shaders/daylight_noise.tres"))
	vapour.material = mist
	parent.add_child(vapour)


func _drop(z: float) -> float:
	return _land.water(z - 0.5, _lane) - _land.water(z + 0.5, _lane)


func _scatter() -> void:
	# Break up the first riffle with a staggered line of partly drowned stones.
	_stone(-0.84, -3.6, 0.78)
	_stone(-0.67, -4.2, 0.52)
	_stone(-0.42, -8.9, 1.08)
	_stone(0.32, -11.4, 1.37)
	_stone(0.51, -12.1, 0.62)
	_stone(-0.73, -18.7, 1.65)
	for reach in range(-492, 236, 4):
		var z := reach + _random.randf_range(-1.8, 1.8)
		var near := z > -175.0 and z < 105.0
		var rapid := _drop(z) > 0.30
		if (not near and not rapid and _random.randf() < 0.7) or absf(z + 10.0) < 12.0:
			continue
		for i in (3 if rapid else 1):
			var bank := _random.randf_range(0.76, 1.14) * _side()
			if rapid or _random.randf() < 0.23:
				bank = _random.randf_range(-0.7, 0.7)
			var radius := _random.randf_range(0.56, 1.68)
			_stone(bank, z, radius)
			if near:
				for j in _random.randi_range(1, 3):
					var offset := _random.randf_range(0.75, 1.45) * radius
					_stone(bank + _side() * offset / _land.width(z, _lane),
							z + _random.randf_range(-radius, radius), radius * _random.randf_range(0.3, 0.6))

	# Low clusters projecting out of the banks break up the waterline.
	for i in 75:
		var z := _random.randf_range(-32, 4)
		var side := _side()
		var size := _random.randf_range(0.26, 1.26)
		var bank := side * _random.randf_range(.87, 1.32)
		_stone(bank, z, size)
		for j in 5:
			_stone(bank + _random.randfn(0, .065), z + _random.randfn(0, size), size * _random.randf_range(.13, .59), true)

	# Gravel bars. Draw small stones in pockets on the dry bank and into
	# the shallows, leaving intermittent stretches of exposed sand.
	for reach in range(-154, 94, 3):
		var bank := _side() * _random.randf_range(0.92, 1.13)
		for i in _random.randi_range(7, 21):
			var z := _random.randfn(reach, 1.45)
			var radius := 0.055 + 0.29 * pow(_random.randf(), 3.0)
			_stone(_random.randfn(bank, 0.086), z, radius, true)

	# Tumbled rock below both chutes. The rougher aprons concentrate at
	# the bends where the current throws material out onto the bank.
	for toe in [-76.0, -32.0]:
		_apron(toe)


func _apron(toe: float) -> void:
	_stone(0.24, toe + 0.45, 1.16)
	_stone(0.44, toe - 0.3, 0.89)
	_stone(-0.64, toe - 2.7, 1.37)
	for i in 20:
		var bank := _side() * _random.randf_range(0.89, 1.35)
		var z := _random.randf_range(toe - 4.0, toe + 14.0)
		var size := _random.randf_range(0.38, 1.20)
		_stone(bank, z, size)
		for j in 7:
			_stone(bank + _random.randfn(0, .09), z + _random.randfn(0, size),
					size * _random.randf_range(.09, .45), true)


func _side() -> float:
	return -1.0 if _random.randf() < 0.5 else 1.0


func _stone(bank: float, z: float, radius: float, gravel := false) -> void:
	var x: float = _land.river_x(z, _lane) + bank * _land.width(z, _lane)
	var bed: float = _land.height(x, z)
	var level: float = _land.water(z, _lane)
	var kind := _random.randi_range(3, 4) if gravel else _random.randi_range(0, 2)
	var box := _meshes[kind].get_aabb()
	var size := radius * 2.0 / box.size.x
	var rise := size * _random.randf_range(0.74, 1.21)
	# In deep pools elongate the buried root of a large erratic so that it
	# reaches the bed. Small stones stay submerged.
	if not gravel and radius > 0.72:
		rise = maxf(rise, (level - bed + radius * _random.randf_range(0.18, 0.68)) / box.end.y)
	# Waterworn bank stones are broad and low, with shoulders polished
	# by the spring flood. Keep the reaches between drops open to view.
	if not gravel and absf(bank) > 0.83 and _drop(z) < 0.1:
		rise = minf(rise, (maxf(level - bed, 0.0) + radius * 0.74) / box.end.y)
	if bed + rise * box.end.y < level - 0.62:
		return
	var basis := Basis(Vector3.UP, _random.randf_range(0.0, TAU))
	basis *= Basis(Vector3.RIGHT, _random.randf_range(-0.22, 0.22))
	basis = basis.scaled_local(Vector3(size, rise, size * _random.randf_range(0.78, 1.26)))
	var key := Vector2i(kind, floori(z / PATCH))
	if not _batches.has(key):
		_batches[key] = []
	var transform := Transform3D(basis, Vector3(x, bed, z))
	var custom := Color(level - bed, _drop(z), _random.randf(), _random.randf())
	_batches[key].append([transform, custom])
	if bed >= level - radius and radius > 0.16:
		_land.register_rock(transform.origin, radius)
	if not gravel and absf(bank) < 1.03 and bed + rise * box.end.y > level - 0.08:
		_wakes.append(Vector3(bank, z, radius))


func _place_stones(parent: Node3D) -> void:
	var material := ShaderMaterial.new()
	material.shader = STONE
	material.set_shader_parameter("granite", preload("res://assets/textures/terrain/mossy_rock_diff_2k.jpg"))
	material.set_shader_parameter("relief", preload("res://assets/textures/terrain/mossy_rock_nor_gl_2k.jpg"))
	for key: Vector2i in _batches:
		var stones: Array = _batches[key]
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.use_custom_data = true
		batch.mesh = _meshes[key.x]
		batch.instance_count = stones.size()
		for i in stones.size():
			batch.set_instance_transform(i, stones[i][0])
			batch.set_instance_custom_data(i, stones[i][1])
		var patch := MultiMeshInstance3D.new()
		patch.name = "RiverStones_%d_%d" % [key.x, key.y]
		patch.multimesh = batch
		patch.material_override = material
		if key.x >= 3:
			patch.visibility_range_end = 68.0
			patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(patch)


func _channel(start: float, end: float, spacing: int) -> ArrayMesh:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var flow := PackedVector2Array()
	var turbulence := PackedVector2Array()
	var indices := PackedInt32Array()
	var z := start
	var ledges := FastNoiseLite.new()
	ledges.seed = _land.seed + 71
	ledges.frequency = 0.44
	ledges.fractal_octaves = 3
	while true:
		var width: float = _land.width(z, _lane)
		var x: float = _land.river_x(z, _lane)
		var y: float = _land.water(z, _lane)
		var grade := _drop(z)
		# A continuous phase coordinate speeds the current down steep ledges.
		var travel := z + .58 * (y + .012 * z)
		var rapid := smoothstep(0.04, 0.34, grade)
		# The boiling pool persists a few metres past the actual drop.
		var boil := maxf(rapid, 0.82 * smoothstep(0.04, 0.34, _drop(z - 3.0)))
		var wake := _wake_row(z, width)
		var fade := smoothstep(0, 5, minf(z - start, end - z))
		for i in COLUMNS + 1:
			var bank := (2.0 * i / COLUMNS - 1.0) * BANK
			wake[i] *= fade
			var a := points.size()
			var offset := width * bank
			var lift := 0.0
			var split := 0.0
			if boil > 0.0 or wake[i] > 0.0:
				# Submerged ledges split the sheet into chutes and standing
				# waves. Taper to the terrain's waterline at both margins.
				var inside := 1.0 - smoothstep(0.62, 0.98, absf(bank))
				var eject := ledges.get_noise_2d(offset, z * 0.68)
				var shelf := sin(z * 1.58 + offset * 0.33 + 1.77 * eject)
				var broken := clampf(shelf * 1.48, -1.0, 1.0)
				lift = (0.31 * broken + 0.46 * eject) * rapid
				lift += (0.18 + eject * 0.26) * wake[i]
				lift *= inside
				split = eject * inside * (0.45 * wake[i] + 0.31 * boil)
			points.append(Vector3(x + offset, y + lift, z))
			flow.append(Vector2(bank * 7.0 + split, travel - lift * 0.43))
			turbulence.append(Vector2(wake[i], boil))
			if i < COLUMNS and z < end:
				var b := a + COLUMNS + 1
				indices.append_array([a, a + 1, b, a + 1, b + 1, b])
		if z >= end:
			break
		var step := 0.25 if z >= -176.0 and z < 104.0 else 1.0
		if (z >= -92 and z < -72) or (z >= -42 and z < -28):
			step = 0.125
		if spacing > 0:
			step = (.125 if grade > .18 else .25) if spacing == 1 else (1.0 if spacing == 4 else 4.0)
		z = minf(end, z + step)
	# Reconstruct the true surface normals across the broken profile.
	var stride := COLUMNS + 1
	for k in points.size():
		var col := k % stride
		var east := points[k + int(col < COLUMNS)] - points[k - int(col > 0)]
		var ahead := k + stride if k + stride < points.size() else k
		var behind := k - stride if k >= stride else k
		var south := points[ahead] - points[behind]
		normals.append(south.cross(east).normalized())
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = flow
	arrays[Mesh.ARRAY_TEX_UV2] = turbulence
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## A bow wave upstream splits into two downstream jets along the flanks.
func _wake_row(z: float, width: float) -> PackedFloat32Array:
	var result := PackedFloat32Array()
	result.resize(COLUMNS + 1)
	for rock in _wakes:
		var along := (z - rock.y) / rock.z
		if along < -1.55 or along > 5.2:
			continue
		var length_fade := smoothstep(-1.55, -0.63, along) * (1.0 - smoothstep(0.5, 5.2, along))
		var jet := maxf(0.0, 0.76 + minf(0.0, along) * 0.54 - maxf(0.0, along) * 0.11)
		for i in COLUMNS + 1:
			var bank := (2.0 * i / COLUMNS - 1.0) * BANK
			var across := absf(bank - rock.x) * width / rock.z
			var strength := length_fade * (1.0 - smoothstep(0.09, 0.82, absf(across - jet)))
			result[i] = maxf(strength, result[i])
	return result
