class_name HighroadLane
extends Node3D
## The cart track is a shallow dressing over HighroadTerrain's collision.
## Coordinates match the terrain grid, even where the road bends.

const TRACK := preload("res://assets/shaders/highroad_lane.gdshader")
const SOIL := preload("res://assets/textures/terrain/forest_ground_04_diff_2k.jpg")
const SOIL_NORMAL := preload("res://assets/textures/terrain/forest_ground_04_nor_gl_2k.jpg")
const TURF := preload("res://assets/textures/terrain/leafy_grass_diff_2k.jpg")
const TURF_NORMAL := preload("res://assets/textures/terrain/leafy_grass_nor_gl_2k.jpg")
const GRAIN := preload("res://assets/textures/player/detail_noise.tres")
const HALF_ROW := 15
const ROW := 2 * HALF_ROW + 1
const START := 45.25
const END := 335.0
const SECTOR := 29.0
const SHINGLE := [&"cobble", &"cobble_dark", &"slate", &"sand", &"cobble_dark"]


func build() -> void:
	var soil := ShaderMaterial.new()
	soil.shader = TRACK
	soil.set_shader_parameter("soil", SOIL)
	soil.set_shader_parameter("soil_normal", SOIL_NORMAL)
	soil.set_shader_parameter("verge", TURF)
	soil.set_shader_parameter("verge_normal", TURF_NORMAL)
	soil.set_shader_parameter("grain", GRAIN)
	var rng := RandomNumberGenerator.new()
	rng.seed = HighroadPlan.SEED ^ 0xAC4E
	var flora := ForestFlora.new().build_clumps()
	var stone := CityPaint.material()
	var z := START
	while z < END:
		var stop := minf(z + SECTOR, END)
		_dirt(z, stop, soil)
		_paving(z, stop, rng, stone)
		_scatter(z, stop, rng, stone, flora)
		z = stop


## The pair of wheel depressions follows the same wandering axle as the
## shader. Leave a positive gap even beneath the deepest parts of the rut.
static func _lift(dx: float, z: float) -> float:
	var axle := dx - 0.13 * sin(z * 0.42) - 0.06 * sin(z * 1.1)
	var wheel := absf(absf(axle) - 0.96)
	var rut := (1.0 - smoothstep(0.036, 0.21, wheel)) * smoothstep(53.0, 79.0, z)
	var bed := lerpf(0.035, 0.024, smoothstep(58.0, 69.0, z))
	return lerpf(bed - 0.013 * rut, 0.011, smoothstep(2.1, 3.24, absf(dx)))


func _dirt(start: float, stop: float, material: Material) -> void:
	var m := CityMesh.new()
	var previous := 0
	for j in roundi((stop - start) * 4.0) + 1:
		var z := start + j * 0.25
		var center := HighroadPlan.road_x(z)
		var column := roundi(center * 4.0)
		var slope := absf(HighroadPlan.grade(z+0.5) - HighroadPlan.grade(z-0.5))
		var shade := HighroadPlan.canopy(center, z)
		var drainage := (0.23 + 0.77 * shade) * (1.0 - smoothstep(0.035, 0.136, slope))
		var base := m.vertices.size()
		for i in ROW:
			var x := 0.25 * (column + i - HALF_ROW)
			var dx := x - center
			var ground := HighroadTerrain.visual_ground(x, z)
			var retention := drainage * (0.80 + 0.20 * sin(0.89 * z + dx * 0.95))
			m.vertices.append(Vector3(x, ground.w + _lift(dx, z), z))
			m.normals.append(Vector3(ground.x, ground.y, ground.z))
			m.colors.append(Color(retention, shade, 0))
			m.uv.append(Vector2(dx, z))
		if j > 0:
			# Join equal X columns. Repeat the terrain's +X to +Z diagonal
			# so the two surfaces cannot pass through each other on hills.
			var shift := column - previous
			for i in range(maxi(-shift, 0), ROW - 1 - maxi(shift, 0)):
				var c := base + i
				var a := c - ROW + shift
				m.indices.append(a)
				m.indices.append(a + 1)
				m.indices.append(c)
				m.indices.append(a + 1)
				m.indices.append(c + 1)
				m.indices.append(c)
		previous = column
	var node := m.instantiate(self, "Track%d" % start, material)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func _point(dx: float, z: float) -> Vector3:
	var x := HighroadPlan.road_x(z) + dx
	return Vector3(x, HighroadTerrain.visual_height(x, z) + _lift(dx, z), z)


## The town's intact courses gradually give way to missing setts. Beyond
## them, isolated stretches of the old road surface survive under the trees.
func _paving(start: float, stop: float, rng: RandomNumberGenerator, material: Material) -> void:
	var m := CityMesh.new()
	var z := start
	while z < stop:
		var next := minf(z + rng.randf_range(0.224, 0.31), stop)
		if stop - next < 0.14:
			next = stop
		var intact := 1.0 - smoothstep(52.0, 79.0, z)
		var remnant := 0.0
		for site: float in [103.5, 154.3, 202.7, 258.6, 281.1]:
			remnant = maxf(remnant, 0.44 * (1.0 - smoothstep(0.4, 3.0, absf(z - site))))
		var left := -2.25 + 0.12 * sin(z * 1.35)
		while left < 2.1 and intact + remnant > 0.0:
			var right := minf(left + rng.randf_range(0.29, 0.49), 2.31)
			var wear := 0.18 * sin(3.11 * left + z) * sin(1.14 * z)
			if rng.randf() < intact + remnant + wear * smoothstep(51.0, 70.0, z):
				var up := Vector3.UP * lerpf(0.009, 0.020, intact)
				var swatch: StringName = CityStreets.STONES[rng.randi() % CityStreets.STONES.size()]
				CityStreets._stone(m, rng, _point(left, z) + up, _point(left, next) + up,
						_point(right, next) + up, _point(right, z) + up, swatch, 0.0)
			left = right
		z = next
	if not m.vertices.is_empty():
		m.instantiate(self, "Setts%d" % start, material)


func _scatter(start: float, stop: float, rng: RandomNumberGenerator, material: Material,
		flora: Dictionary) -> void:
	var m := CityMesh.new()
	var plants := {"leaf_litter": [], "wood_sorrel": [], "plantain": []}
	for i in roundi((stop - start) * 7.5):
		var z := rng.randf_range(start, stop)
		if rng.randf() > smoothstep(49.0, 73.0, z) * (1.0 - smoothstep(300.0, 323.0, z)):
			continue
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		var dx := side * rng.randf_range(1.52, 2.75)
		if rng.randf() < 0.25:
			dx = rng.randf_range(-0.39, 0.39)
		var root := _point(dx, z)
		var roll := rng.randf()
		if roll < 0.42:
			for k in rng.randi_range(2, 6):
				var size := rng.randf_range(0.016, 0.066) * (1.5 if k == 0 else 0.76)
				var p := _point(dx + rng.randfn(0, 0.12), z + rng.randfn(0, 0.21))
				var mat: StringName = SHINGLE[rng.randi() % SHINGLE.size()]
				m.ball(p, Vector3(size, size * 0.42, size * rng.randf_range(0.52, 1.32)), mat, 5, 2)
		elif roll < 0.61:
			CityStreets._tuft(m, rng, root + Vector3.DOWN * 0.038)
		else:
			var kind := "leaf_litter"
			if roll > 0.88 and absf(dx) > 1.74:
				kind = "wood_sorrel" if rng.randf() < 0.72 else "plantain"
			var ground := HighroadTerrain.visual_ground(root.x, z)
			var tilt := Quaternion(Vector3.UP, Vector3(ground.x, ground.y, ground.z))
			var frame := Basis(tilt) * Basis(Vector3.UP, rng.randf() * TAU)
			frame = frame.scaled(Vector3.ONE * rng.randf_range(0.55, 1.11))
			plants[kind].append(Transform3D(frame, root))
	if not m.vertices.is_empty():
		var node := m.instantiate(self, "Shingle%d" % start, material)
		node.visibility_range_end = 48.0
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for kind: String in plants:
		var poses: Array = plants[kind]
		if poses.is_empty():
			continue
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = flora[kind]
		batch.instance_count = poses.size()
		for i in poses.size():
			batch.set_instance_transform(i, poses[i])
		var node := MultiMeshInstance3D.new()
		node.name = "%s%d" % [kind, start]
		node.multimesh = batch
		node.visibility_range_end = ForestFlora.DISTANCES[kind] + SECTOR
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
