class_name HighroadLane
extends Node3D
## The cart track is a shallow dressing over HighroadTerrain's collision.
## Coordinates match the terrain grid, even where the road bends.

const TRACK := preload("res://assets/shaders/highroad_lane.gdshader")
const TRAIL := preload("res://assets/textures/highroad_lane/rocky_trail_02_diff_2k.jpg")
const TRAIL_NORMAL := preload("res://assets/textures/highroad_lane/rocky_trail_02_nor_gl_2k.jpg")
const TRAIL_ARM := preload("res://assets/textures/highroad_lane/rocky_trail_02_arm_1k.jpg")
const SOIL := preload("res://assets/textures/terrain/forest_ground_04_diff_2k.jpg")
const SOIL_NORMAL := preload("res://assets/textures/terrain/forest_ground_04_nor_gl_2k.jpg")
const TURF := preload("res://assets/textures/terrain/leafy_grass_diff_2k.jpg")
const TURF_NORMAL := preload("res://assets/textures/terrain/leafy_grass_nor_gl_2k.jpg")
const GROUND := preload("res://assets/shaders/terrain_material.tres")
const HALF_ROW := 15
const ROW := 2 * HALF_ROW + 1
const START := 45.25
const END := 335.0
const SECTOR := 29.0
const SHINGLE := [&"cobble", &"cobble_dark", &"slate", &"sand", &"cobble_dark"]

# Wheel hollows measured from the centreline (X, Z, half-width, half-length).
# Short, cross-slope pockets on the ascent, longer pools on level ground.
const HOLLOWS := [
	Vector4(-1.68, 69.25, 0.46, 0.54), Vector4(0.92, 72.0, 0.51, 0.35),
	Vector4(-0.91, 91.75, 0.49, 0.34), Vector4(1.28, 115.5, 0.46, 0.37),
	Vector4(-1.20, 132.5, 0.60, 0.69), Vector4(-0.84, 134.25, 0.36, 0.53),
	Vector4(1.45, 186.75, 0.46, 0.29), Vector4(-1.17, 198.25, 0.56, 0.32),
	Vector4(1.11, 210.25, 0.72, 0.42), Vector4(-0.75, 225.5, 0.54, 0.31),
	Vector4(1.17, 228.0, 0.75, 0.43), Vector4(-0.93, 229.0, 0.88, 0.48),
	Vector4(-1.25, 229.75, 0.43, 0.42), Vector4(1.00, 231.75, 0.33, 0.36),
	Vector4(-1.60, 248.75, 0.57, 0.39), Vector4(-1.16, 260.5, 0.53, 0.39),
	Vector4(0.91, 261.0, 0.89, 0.44), Vector4(1.42, 261.5, 0.58, 0.42),
	Vector4(-1.02, 263.75, 0.42, 0.54), Vector4(0.86, 277.25, 0.50, 0.54),
	Vector4(-0.92, 283.25, 0.82, 0.48), Vector4(0.83, 294.5, 0.50, 0.75),
]

var soil := ShaderMaterial.new()
var paving := HighroadTown.create_finish()
var _intact: Dictionary[MeshInstance3D, PackedVector3Array] = {}


func build() -> void:
	soil.shader = TRACK
	soil.set_shader_parameter("trail", TRAIL)
	soil.set_shader_parameter("trail_normal", TRAIL_NORMAL)
	soil.set_shader_parameter("trail_arm", TRAIL_ARM)
	soil.set_shader_parameter("soil", SOIL)
	soil.set_shader_parameter("soil_normal", SOIL_NORMAL)
	soil.set_shader_parameter("verge", TURF)
	soil.set_shader_parameter("verge_normal", TURF_NORMAL)
	soil.set_shader_parameter("grain", GROUND.get_shader_parameter("macro_noise"))
	var rng := RandomNumberGenerator.new()
	rng.seed = HighroadPlan.SEED ^ 0xAC4E
	var flora := ForestFlora.new().build_clumps()
	var stone := CityPaint.material()
	var z := START
	while z < END:
		var stop := minf(z + SECTOR, END)
		_dirt(z, stop, soil)
		_paving(z, stop, rng, paving)
		_scatter(z, stop, rng, stone, flora)
		z = stop


## Sink the road dressing, stones and gravel just below the torn soil.
## Sample the terrain triangles instead of evaluating the analytic bowl
## again on this finer grid. Keep uncut heights for overlapping strikes.
func excavate(terrain: HighroadTerrain, bounds: Rect2) -> void:
	for child in get_children():
		var node := child as MeshInstance3D
		if not node:
			continue
		var box: AABB = node.get_aabb()
		if not bounds.intersects(Rect2(box.position.x, box.position.z, box.size.x, box.size.z)):
			continue
		var arrays: Array = node.mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		if not _intact.has(node):
			_intact[node] = vertices.duplicate()
		var original := _intact[node]
		var changed := false
		for i in vertices.size():
			var p := original[i]
			if not bounds.has_point(Vector2(p.x, p.z)):
				continue
			var depth := HighroadTerrain.visual_height(p.x, p.z) - terrain.ground_height(p.x, p.z)
			if depth > 0.0001:
				vertices[i].y = p.y - depth - minf(0.18, depth * 2.5)
				changed = true
		if changed:
			arrays[Mesh.ARRAY_VERTEX] = vertices
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			node.mesh = mesh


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
		var drainage := (0.26 + 0.74 * shade) * (1.0 - smoothstep(0.04, 0.19, slope))
		var hollows: Array[Vector4] = []
		for pool: Vector4 in HOLLOWS:
			if absf(z - pool.y) <= pool.w * 1.94:
				hollows.append(pool)
		var base := m.vertices.size()
		for i in ROW:
			var x := 0.25 * (column + i - HALF_ROW)
			var dx := x - center
			var ground := HighroadTerrain.visual_ground(x, z)
			var retention := drainage * (0.80 + 0.20 * sin(0.89 * z + dx * 0.95))
			var hollow := 0.0
			var bed := ground.w + _lift(dx, z)
			var level := bed
			for pool in hollows:
				# Scour asymmetrically across the crown. Let adjacent pockets
				# drain into one another through narrow channels in the rut.
				var uv := Vector2((dx - pool.x) / pool.z, (z - pool.y) / pool.w)
				uv.y += uv.x * sin(pool.y) * 0.50
				uv.x += uv.y * sin(4.7 * uv.y + pool.y) * 0.31
				var basin := 0.94 - 0.56 * uv.length_squared() + 0.18 * sin(x * 7.8 + z * 14.6)
				var channel := 0.69 - 0.13 * uv.y * uv.y - 1.92 * absf(dx - signf(pool.x))
				if maxf(basin, channel) > hollow:
					hollow = minf(1.0, maxf(basin, channel))
					level = _point(pool.x, pool.y).y
			bed += clampf(level - bed, -0.006, 0.011) * smoothstep(0.0, 0.65, hollow)
			m.vertices.append(Vector3(x, bed, z))
			m.normals.append(Vector3(ground.x, ground.y, ground.z))
			m.colors.append(Color(retention, shade, hollow))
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
			if 2.31 - right < 0.16:
				right = 2.31
			var wear := 0.18 * sin(3.11 * left + z) * sin(1.14 * z)
			if rng.randf() < intact + remnant + wear * smoothstep(51.0, 70.0, z):
				var lift := lerpf(rng.randf_range(-0.003, 0.015), 0.020, intact)
				# Worn stones settle askew under wagon traffic, letting the
				# track bury a corner or whole edge.
				var tilt := Vector3.UP * (1.0 - intact) * sin(4.3 * left + 2.1 * z) * 0.011
				var up := Vector3.UP * lift
				var first := m.vertices.size()
				var swatch: StringName = CityStreets.STONES[rng.randi() % CityStreets.STONES.size()]
				CityStreets._stone(m, rng, _point(left, z) + up - tilt, _point(left, next) + up,
						_point(right, next) + up + tilt, _point(right, z) + up, swatch, 0.0)
				# Stain joints, carry the soil onto low edges and break up the
				# bright, rectangular footprints of old half-buried setts.
				var weathering := smoothstep(48.0, 68.0, z)
				var wet := HighroadPlan.moisture(HighroadPlan.road_x(z) + left, z)
				var tint := Color("695742").lerp(Color("676742"), rng.randf())
				var patina := weathering * rng.randf_range(0.27, 0.77) * (0.59 + wet)
				var crown := smoothstep(0.001, 0.018, lift)
				for j in range(first, m.vertices.size()):
					var exposure := smoothstep(0.64, 0.995, m.normals[j].y) * crown
					var col := m.colors[j]
					tint.a = col.a
					m.colors[j] = col.lerp(tint, minf(0.94, patina + 0.46 * weathering * (1.0 - exposure)))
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
				var size := rng.randf_range(0.016, 0.055) * (1.5 if k == 0 else 0.76)
				var p := _point(dx + rng.randfn(0, 0.12), z + rng.randfn(0, 0.21))
				var mat: StringName = SHINGLE[rng.randi() % SHINGLE.size()]
				_chip(m, rng, p, size, mat)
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
	# A wash of dark gravel collects in deltas along the lower lips.
	for pool: Vector4 in HOLLOWS:
		if pool.y < start or pool.y >= stop:
			continue
		var bank := signf(HighroadPlan.grade(pool.y - 0.5) - HighroadPlan.grade(pool.y + 0.5))
		var offset := rng.randf_range(-0.52, 0.52) * pool.z
		for i in rng.randi_range(10, 19):
			var dx := pool.x + offset + rng.randfn(0.0, pool.z * 0.33)
			var z := pool.y + bank * pool.w * rng.randfn(0.85, 0.18)
			var mat := &"slate" if rng.randf() < 0.6 else &"cobble_dark"
			_chip(m, rng, _point(dx, z), rng.randf_range(0.016, 0.063), mat)
	if not m.vertices.is_empty():
		var node := m.instantiate(self, "Shingle%d" % start, material)
		node.visibility_range_end = 48.0
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for kind: String in plants:
		var poses: Array = plants[kind]
		if poses.is_empty():
			continue
		var node := HighroadForestFloor.plant_batch(flora[kind], poses)
		node.name = "%s%d" % [kind, start]
		add_child(node)


## Broken shale and gravel. Set the skirt below the ground on all sides.
## Short facets run into a low, offset crown.
static func _chip(m: CityMesh, rng: RandomNumberGenerator, p: Vector3, size: float, mat: StringName) -> void:
	var axes := Basis(Vector3.UP, rng.randf() * TAU)
	var span := size * rng.randf_range(0.44, 0.95)
	var h := size * rng.randf_range(0.20, 0.47)
	var center := p + axes.x * size * rng.randf_range(-0.27, 0.27) + Vector3.UP * h
	var sides := rng.randi_range(4, 7)
	var rim := PackedVector3Array()
	var low := PackedVector3Array()
	for i in sides:
		var angle := TAU * (i + rng.randf_range(-0.20, 0.20)) / sides
		var edge := axes.x * size * cos(angle) + axes.z * span * sin(angle)
		rim.append(p + edge * rng.randf_range(0.62, 0.96) + Vector3.UP * h * rng.randf_range(0.28, 1.04))
		low.append(p + edge + Vector3.DOWN * (0.008 + 0.25 * size))
	for i in sides:
		m.tri(center, rim[i], rim[i - 1], mat)
		m.quad(rim[i - 1], rim[i], low[i], low[i - 1], mat)
