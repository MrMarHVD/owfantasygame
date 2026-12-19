class_name HighroadRocks
extends Node3D
## Offset from road, station, footprint radius and exposed height. Shorter
## buttresses lead into the stacked beds at the steep cut under the peak.
const CRAGS := [
	Vector4(9.0, 277, 2.3, 1.6), Vector4(15, 273, 4.1, 3.6),
	Vector4(11, 257, 3.5, 3.8), Vector4(14, 251, 4.9, 5.2),
	Vector4(8.3, 248, 1.8, 1.5), Vector4(14, 244, 3.7, 2.3),
	Vector4(-13, 224, 4.0, 3.8), Vector4(-9, 219, 2.9, 4.0),
	Vector4(-14, 216, 4.1, 5.9), Vector4(-10, 211, 2.8, 2.6),
	Vector4(-8, 207, 1.6, 1.0),
	Vector4(9, 191, 2.0, 1.6), Vector4(12, 188, 3.1, 3.7),
	Vector4(12, 183, 4.4, 6.8), Vector4(18, 181, 5.3, 9.2),
	Vector4(9.8, 178, 3.7, 7.1), Vector4(16, 175, 5.2, 10.5),
	Vector4(10, 172, 3.1, 4.3), Vector4(13, 168, 3.9, 2.3),
	Vector4(-11, 172, 2.5, 1.4),
	Vector4(-12, 131, 3.8, 2.6), Vector4(-10, 125, 2.8, 3.2),
	Vector4(-17, 123, 4.7, 4.4), Vector4(-8, 121, 1.5, 1.3),
	Vector4(13, 120, 3.7, 2.6), Vector4(10, 115, 3.3, 3.7),
	Vector4(9, 111, 2.3, 1.1), Vector4(-11, 99, 2.8, 1.6),
]

const SURFACE := preload("res://assets/shaders/highroad_rocks.gdshader")
const CLEAR := 4.8

## xyz = terrain contact, w = radius used to weather the underlying soil.
var stone_feet := PackedVector4Array()
var surface := ShaderMaterial.new()

var _line := PackedFloat32Array()
var _rng := RandomNumberGenerator.new()
var _vertices := PackedVector3Array()
var _colors := PackedColorArray()
var _indices := PackedInt32Array()
var _lod := PackedInt32Array()
var _shells := {}
var _joint := FastNoiseLite.new()
var _edge := FastNoiseLite.new()
var _plants := {}
var _bramble: Array[Transform3D] = []
var _ferns: Array[Transform3D] = []
var _sorrel: Array[Transform3D] = []


static func occupied(x: float, z: float) -> bool:
	for site: Vector4 in CRAGS:
		var span := site.z * 1.6 + 0.5
		if absf(z - site.y) > span:
			continue
		var dx := x - HighroadPlan.road_x(site.y) - site.x
		if dx * dx + (z - site.y) ** 2 <= span * span:
			return true
	return false


func build(plants: Dictionary = {}) -> void:
	# Tabulate the stationary road curve at 25 cm intervals for vertex placement.
	for i in 4 * 320:
		_line.append(HighroadPlan.road_x(i * .25))
	_joint.seed = HighroadPlan.SEED
	_joint.frequency = 0.48
	_joint.fractal_octaves = 3
	_edge.seed = 2785
	_edge.frequency = 2.15
	_edge.fractal_octaves = 2
	surface.shader = SURFACE
	surface.set_shader_parameter("fracture", preload("res://assets/textures/highroad/fracture.png"))
	surface.set_shader_parameter("macro_noise", HighroadTerrain.GROUND.get_shader_parameter("macro_noise"))
	surface.set_shader_parameter("stone", preload("res://assets/textures/terrain/mossy_rock_diff_2k.jpg"))
	surface.set_shader_parameter("relief", preload("res://assets/textures/terrain/mossy_rock_nor_gl_2k.jpg"))
	surface.set_shader_parameter("rough", preload("res://assets/textures/terrain/mossy_rock_rough_2k.jpg"))
	_plants = ForestFlora.new().build_clumps() if plants.is_empty() else plants
	# Keep scree and vegetation in short reaches for culling on the bends.
	for reach in range(96, 288, 32):
		for solid in [true, false]:
			for site: Vector4 in CRAGS:
				if site.y < reach or site.y >= reach + 32:
					continue
				_rng.seed = hash([HighroadPlan.SEED, site, solid])
				var x := HighroadPlan.road_x(site.y) + site.x
				var center := Vector3(x, HighroadTerrain.visual_height(x, site.y), site.y)
				if solid:
					_spur(center, site.z, site.w, signf(site.x))
				else:
					_talus(center, site.z, signf(site.x))
			if not _vertices.is_empty():
				_batch(reach, solid)
		_plant("bramble", _bramble)
		_plant("fern", _ferns)
		_plant("wood_sorrel", _sorrel)


## Expose a sloping sedimentary bed. The foot of a cliff can be well below
## the terrain at its centre, especially along the east bank of the pass.
func _spur(center: Vector3, radius: float, height: float, side: float) -> void:
	var face := Vector3(-side, 0, 0)
	var foot := center + face * radius
	var ground := minf(center.y, HighroadTerrain.visual_height(foot.x, foot.z))
	var top := center.y + height
	var base := ground - minf(radius, 1.6)
	var dip := Vector3(.15 * side, 0, -.24 + .07 * sin(center.z * .14))
	var strike := _rng.randf_range(-.48, .48)
	var peak := center.z > 166 and center.z < 187 and side > 0
	var depth := top - base
	var levels := clampi(ceili(depth / (radius * 1.15)), 1, 5)
	# A continuous heart of bedrock supports the broken shoulder. The
	# entire mass inclines away from the road where the cliff is high.
	var heart := center - face * .09 * radius
	heart.y = base + .45 * depth
	_slab(heart, Vector3(.96 * radius, .56 * depth, radius), strike, dip, side, 10 if peak else 6)
	var old := base
	for i in levels:
		var t := (i + 1.0) / levels
		var roof := top if i == levels - 1 else lerpf(base, top, t + _rng.randf_range(-.24, .24) / levels)
		var retreat := t * t * .33
		var r := radius * (1.0 - retreat)
		var seat := center - face * (retreat - .15) * radius
		seat.z += _rng.randf_range(-.14, .14) * radius
		seat.y = (old + roof) * .5
		var size := Vector3(r, (roof - old) * .66, r * _rng.randf_range(.74, 1.06))
		_slab(seat, size, strike + _rng.randf_range(-.24, .24), dip, side, 10 if peak else 6)
		old = roof - radius * .12

	# The inclined joints cut across bedding. Their sheared-off faces
	# leave splinters in the fracture and pockets for plants.
	for i in 3 + levels:
		var fraction := i / (levels + 4.0)
		var w := radius * _rng.randf_range(.27, .46)
		var point := center + face * radius * lerpf(.94, .55, fraction)
		point.z += radius * _rng.randf_range(-.66, .66)
		point.y = lerpf(ground, top, fraction)
		var thickness := _rng.randf_range(.86, 2.14)
		var size := Vector3(w, w * thickness, w * _rng.randf_range(.72, 1.32))
		var turn := strike + _rng.randf_range(-.52, .52)
		_slab(point, size, turn, dip, side, 8 if peak else 4)
		if peak:
			var shard := point + face * size.x * .66
			shard.z += w * _rng.randf_range(-.64, .64)
			shard.y -= size.y * .23
			var split := Vector3(.42, .86, .52) if i % 3 else Vector3(.71, .32, .78)
			_slab(shard, size * split, turn, dip, side, 6)

	# The fallen blocks have turned on their sides and left a ragged fan
	# of scales below them. Embed them in the actual triangulated bank.
	for i in (7 if peak else 3):
		var w := radius * _rng.randf_range(.12, .35)
		var point := center + face * _rng.randf_range(.78, 1.17) * radius
		point.z += _rng.randf_range(-1, 1) * radius
		point.x = side * maxf(point.x * side, side * HighroadPlan.road_x(point.z) + CLEAR + w)
		point.y = HighroadTerrain.visual_height(point.x, point.z)
		var size := Vector3(w, w * _rng.randf_range(.55, 1.48), w * _rng.randf_range(.67, 1.55))
		var tilt := Vector3(_rng.randf_range(-.6, .6), 0, _rng.randf_range(-.68, .68))
		_slab(point, size, _rng.randf_range(-1.4, 1.4), tilt, side, 6 if peak else 4)


func _talus(center: Vector3, radius: float, side: float) -> void:
	for i in 20:
		var width := _rng.randf_range(.045, .22) if i > 3 else _rng.randf_range(.2, .46)
		var z := center.z + _rng.randf_range(-1.65, 1.65) * radius
		var x := HighroadPlan.road_x(z) + side * (CLEAR + width * 1.55 + _rng.randf_range(0, 2.6))
		var point := Vector3(x, HighroadTerrain.visual_height(x, z), z)
		var dip := Vector3(_rng.randf_range(-.52, .52), 0, _rng.randf_range(-.52, .52))
		var size := width * Vector3(1, _rng.randf_range(.25, .94), _rng.randf_range(.51, 1.37))
		_slab(point, size, _rng.randf() * TAU, dip, side, 2)


## Cache a welded grid for each resolution, with a second set of indices
## for distant views. The radial cuts vary independently across the boulders.
class Shell:
	var rays := PackedVector3Array()
	var top := PackedInt32Array()
	var indices := PackedInt32Array()
	var lod := PackedInt32Array()

	func _init(steps: int) -> void:
		var welded := {}
		for face: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD]:
			var u := Vector3.RIGHT if face.y else Vector3.UP
			var v := u.cross(face)
			var grid := PackedInt32Array()
			for row in steps + 1:
				for col in steps + 1:
					var key := Vector3i(face * steps + u * (2 * col - steps) + v * (2 * row - steps))
					if not welded.has(key):
						welded[key] = rays.size()
						rays.append(Vector3(key) / steps)
					grid.append(welded[key])
			_grid(grid, steps, 1, indices)
			if steps > 2:
				_grid(grid, steps, 2, lod)
				if face == Vector3.UP:
					top = grid

	func _grid(grid: PackedInt32Array, steps: int, stride: int, out: PackedInt32Array) -> void:
		var row_step := (steps + 1) * stride
		for row in range(0, steps, stride):
			for col in range(0, steps, stride):
				var i := row * (steps + 1) + col
				var a := grid[i]
				var b := grid[i + stride]
				var c := grid[i + row_step]
				var d := grid[i + row_step + stride]
				out.append_array([a, b, c, c, b, d])


## Clip the shell against oblique fracture planes, then weather the edges.
func _slab(origin: Vector3, size: Vector3, yaw: float, dip: Vector3, side: float,
		steps: int, on_face := false) -> void:
	# Loose chips sit on vertices that have already been set back.
	var foot_x := origin.x if on_face else _setback(origin.x, origin.z, side)
	var soil := HighroadTerrain.visual_height(foot_x, origin.z)
	if size.x >= .06 and absf(origin.y - soil) < size.y * 1.2:
		stone_feet.append(Vector4(foot_x, soil, origin.z, sqrt(size.x * size.z)))
	var axes := Basis(Vector3.UP, yaw)
	axes.x.y = dip.dot(axes.x)
	axes.z.y = dip.dot(axes.z)
	axes.y.x = _rng.randf_range(-.16, .19) if size.y < size.x * 1.8 else side * .11
	axes.y.z = _rng.randf_range(-.18, .18)
	var axes_scaled := axes * Basis.from_scale(size)
	var warm := _rng.randf_range(.09, .91)
	var joints := PackedVector3Array()
	for i in 7:
		var angle := (i + _rng.randf_range(-.35, .35)) * TAU / 7.0
		var tilt := _rng.randf_range(-.8, .95)
		var cut := Vector3(sin(angle), tilt, cos(angle)).normalized()
		joints.append(cut * _rng.randf_range(.85, 1.27))
	var seam := Vector3(_rng.randf_range(-.56, .56), 1, _rng.randf_range(-.45, .45))
	var line := _rng.randf_range(-.7, .7)
	if not _shells.has(steps):
		_shells[steps] = Shell.new(steps)
	var shell: Shell = _shells[steps]
	var first := _vertices.size()
	for ray in shell.rays:
		var clip := 1.0
		for plane in joints:
			clip = maxf(clip, ray.dot(plane))
		var d := ray / clip
		var q := origin + axes_scaled * d
		var shape := _joint.get_noise_3dv(q)
		var frost := _edge.get_noise_3dv(q)
		var split := 1.0 - smoothstep(.025, .21, absf(seam.dot(d) - line + .11 * shape))
		var loss := .16 * shape + .1 * frost - .20 * split
		var p := origin + axes_scaled * (d * (1.0 + loss))
		if not on_face:
			p.x = _setback(p.x, p.z, side)
		var lift := p.y - HighroadTerrain.visual_height(p.x, p.z)
		_vertices.append(p)
		var shade := (.87 + .13 * d.y) * (1.0 - .33 * split)
		_colors.append(Color(shade, warm, clampf(lift, 0, 1)))
	for index in shell.indices:
		_indices.append(index + first)
	for index in shell.lod:
		_lod.append(index + first)
	if steps > 2:
		_ledge(shell.top, steps, first)


## Compress a protruding corner progressively near the verge.
func _setback(x: float, z: float, side: float) -> float:
	var i := floori(4 * z)
	var bound := side * lerpf(_line[i], _line[i+1], 4 * z - i) + CLEAR
	var distance := x * side - bound
	return side * (bound + 1.5 * exp(distance / 1.5 - 1.0)) if distance < 1.5 else x


func _ledge(grid: PackedInt32Array, steps: int, first: int) -> void:
	if _rng.randf() < .23:
		return
	var i := _rng.randi_range(1, steps - 1)
	var j := (steps + 1) * _rng.randi_range(1, steps - 1)
	var p := _vertices[first + grid[i + j]]
	if HighroadTerrain.visual_height(p.x, p.z) > p.y + .09:
		return
	for k in _rng.randi_range(1, 3):
		var point := p.lerp(_vertices[first + grid[i + j + 1]], _rng.randf() * .67)
		var size := _rng.randf_range(.36, .82)
		var plant := Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * size), point)
		if _rng.randf() < .48:
			_ferns.append(plant)
		else:
			_sorrel.append(plant)


## Search from the road for exposed vertices. A staggered grid over the
## face keeps chips off the buried sides and out of the interior joints.
func _dress(reach: int, normals: PackedVector3Array) -> void:
	var front := {}
	var pitch := 1.13 if reach == 160 else 1.57
	for i in _vertices.size():
		if _colors[i].b < .12:
			continue
		var p := _vertices[i]
		var side := signf(p.x - _line[int(4 * p.z)])
		var normal := normals[i].normalized()
		if normal.x * side > -.11 or normal.y < -.34:
			continue
		var key := Vector3i(int(p.y / pitch + .29 * p.z), int(p.z / pitch), int(side))
		var last: int = front.get(key, -1)
		if last < 0 or (p.x - _vertices[last].x) * side < 0:
			front[key] = i
	_rng.seed = hash([HighroadPlan.SEED, reach, "spall"])
	for key: Vector3i in front:
		var index: int = front[key]
		var point := _vertices[index]
		var n := normals[index].normalized()
		var side := float(key.z)
		var humid := _joint.get_noise_3dv(point * .42)
		if n.y > .04 and humid > -.13 and _rng.randf() < .50:
			# Pockets of wet soil sustain full fronds. Reduce the footprint
			# over the exposed lips where only a small root mat can persist.
			var scale := _rng.randf_range(.48, 1.04) * lerpf(.76, 1.0, smoothstep(.1, .6, n.y))
			var lean := Basis(Quaternion(Vector3.UP, Vector3.UP.lerp(n, .44).normalized()))
			var turn := lean * Basis(Vector3.UP, _rng.randf() * TAU)
			if humid > .04:
				var spill := Basis(Quaternion(Vector3.UP, Vector3(-side, -.46, n.z).normalized()))
				_bramble.append(Transform3D(spill.scaled(Vector3.ONE * scale * 1.29), point))
				if humid > .15:
					_bramble.append(Transform3D(turn.scaled(Vector3.ONE * scale * 1.36), point))
			_ferns.append(Transform3D(turn.scaled(Vector3.ONE * scale), point))
			_sorrel.append(Transform3D(turn.scaled(Vector3.ONE * scale), point))
		if _rng.randf() > .39:
			continue
		var tilt := Vector3(.15 * side, 0, _rng.randf_range(-.37, -.11))
		var yaw := _rng.randf_range(-.43, .43)
		var w := _rng.randf_range(.18, .47)
		var flake := Vector3(.33, .43, 1.27) if _rng.randf() < .57 else Vector3(.5, 1.52, .54)
		var chip := point
		for j in _rng.randi_range(2, 4):
			_slab(chip, flake * w, yaw, tilt, side, 2, true)
			chip += Vector3(0, .32, _rng.randf_range(-.29, .29)) * w
			w *= _rng.randf_range(.54, .94)


func _normals(normals: PackedVector3Array, start: int) -> void:
	normals.resize(_vertices.size())
	for i in range(start, _indices.size(), 3):
		var a := _indices[i]
		var b := _indices[i+1]
		var c := _indices[i+2]
		var n := (_vertices[c] - _vertices[a]).cross(_vertices[b] - _vertices[a]).normalized()
		normals[a] += n
		normals[b] += n
		normals[c] += n


func _batch(reach: int, solid: bool) -> void:
	var normals := PackedVector3Array()
	_normals(normals, 0)
	if solid:
		var last := _indices.size()
		_dress(reach, normals)
		_normals(normals, last)
	for i in normals.size():
		normals[i] = normals[i].normalized()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_INDEX] = _indices
	var mesh := ArrayMesh.new()
	var lods := {0.096: _lod} if solid else {}
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], lods)
	mesh.surface_set_material(0, surface)
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.name = ("Outcrop" if solid else "Talus") + str(reach)
	add_child(view)
	if solid:
		var body := StaticBody3D.new()
		body.collision_layer = 2
		body.collision_mask = 0
		var shape := CollisionShape3D.new()
		shape.shape = mesh.create_trimesh_shape()
		body.add_child(shape)
		view.add_child(body)
	else:
		view.visibility_range_end = 48.0
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_vertices.clear()
	_indices.clear()
	_lod.clear()
	_colors.clear()


func _plant(kind: String, placements: Array[Transform3D]) -> void:
	if placements.is_empty():
		return
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = _plants[kind]
	batch.instance_count = placements.size()
	for i in placements.size():
		batch.set_instance_transform(i, placements[i])
	var view := MultiMeshInstance3D.new()
	view.multimesh = batch
	view.visibility_range_end = ForestFlora.DISTANCES[kind] + 3.0
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)
	placements.clear()
