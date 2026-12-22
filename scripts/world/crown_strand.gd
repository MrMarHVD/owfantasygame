extends "res://scripts/highroad/highroad_deadfall.gd"
## Broken wrack lines, salt-worn boughs and the first grass on the dunes.
## Reuse the Highroad splintered timber and wind-driven meadow seed heads.

const Ground := preload("res://scripts/world/crown_ground.gd")
const Plan := preload("res://scripts/world/crown_plan.gd")
const TILE := 48
const LANDING := [
	Vector2(-16, 620), Vector2(-24, 608), Vector2(-27, 610), Vector2(-34, 598),
	Vector2(19, 609), Vector2(22, 632), Vector2(30, 619), Vector2(32, 616),
	Vector2(345, 689), Vector2(337, 677), Vector2(334, 672), Vector2(330, 669),
]

var _dunes: Array[Transform3D] = []
var _occupied: Callable


func dress(parent: Node3D, occupied: Callable) -> void:
	_occupied = occupied
	var timber := ShaderMaterial.new()
	timber.shader = WOOD
	timber.set_shader_parameter("sink_range", Vector2(102, 137))
	timber.set_shader_parameter("bark", preload("res://assets/textures/highroad_village/rough_wood_diff_1k.jpg"))
	timber.set_shader_parameter("relief", preload("res://assets/textures/highroad_village/rough_wood_nor_gl_1k.jpg"))
	timber.set_shader_parameter("moss", preload("res://assets/textures/terrain/leafy_grass_diff_2k.jpg"))
	var tuft := GrassMeshBuilder.meadow_patch("oat")
	var straw := HighroadForestFloor.GRASS_MATERIAL.duplicate() as ShaderMaterial
	straw.set_shader_parameter("color_lush", Color("647543"))
	straw.set_shader_parameter("color_dry", Color("bea05c"))
	straw.set_shader_parameter("color_straw", Color("ceae70"))
	straw.set_shader_parameter("color_tip", Color("d6b977"))
	straw.set_shader_parameter("far_color", Color("a39155"))
	straw.set_shader_parameter("wind_strength", .14)
	straw.set_shader_parameter("far_density_fraction", .75)
	straw.set_shader_parameter("fade_start", 117.)
	straw.set_shader_parameter("fade_end", 164.)
	tuft.surface_set_material(0, straw)
	for z in range(4, 16):
		for x in range(-11, 20):
			var tile := Vector2i(x, z)
			_rng.seed = WorldGen.chunk_seed(tile, 70247)
			_wood = Surface.new()
			_dunes.clear()
			for spot: Vector2 in LANDING:
				if Vector2i((spot / TILE).floor()) == tile:
					_patch(spot, true)
			for i in 53:
				_patch((Vector2(tile) + Vector2(_rng.randf(), _rng.randf())) * TILE, false)
			_emit(parent, tile, timber, tuft)


func _clear(p: Vector2, radius: float) -> bool:
	if absf(p.x) < 13 + radius or Plan.beach(p.x, p.y) < .63 or Plan.path(p.x, p.y) > .01:
		return false
	return not _occupied.call(p.x, p.y, radius)


func _patch(p: Vector2, landmark: bool) -> void:
	if not _clear(p, .54):
		return
	var h := Plan.get_height(p.x, p.y)
	if h < .41 or h > 9:
		return
	var inland := Vector2(Plan.get_height(p.x + 1, p.y) - Plan.get_height(p.x - 1, p.y),
			Plan.get_height(p.x, p.y + 1) - Plan.get_height(p.x, p.y - 1))
	if inland.length() > .7:
		return
	var along := inland.orthogonal().normalized().rotated(_rng.randf_range(-.18, .18))
	if h < 1.27:
		if landmark or _rng.randf() < .16:
			_driftwood(p, along)
		for i in _rng.randi_range(3, 9):
			var q := p + along * _rng.randfn(0, 1.53) + along.orthogonal() * _rng.randfn(0, .31)
			if _clear(q, .44):
				for j in _rng.randi_range(2, 6):
					_wrack(q, along.rotated(_rng.randf_range(-1.2, 1.2)))
	elif landmark or (h > 1.88 and _rng.randf() < .5):
		for j in _rng.randi_range(4, 9):
			var q := p + along * _rng.randfn(0, 1.88) + along.orthogonal() * _rng.randfn(0, .93)
			var size := _rng.randf_range(.81, 1.58)
			for k in _rng.randi_range(4, 10):
				var root := q + Vector2(_rng.randfn(0, .24), _rng.randfn(0, .24)) * size
				if not _clear(root, .24):
					continue
				var y := Plan.get_height(root.x, root.y)
				if y > 1.22:
					var scale := size * _rng.randf_range(.56, 1.26)
					var basis := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * scale)
					_dunes.append(Transform3D(basis, Vector3(root.x, y - .054 * scale, root.y)))


## Trace a curled ribbon into the sand at both ends. Folds stand proud of
## the dry line while the edges twist into one another in the tangle.
func _wrack(p: Vector2, along: Vector2) -> void:
	var tint := Color(.067, .042, .019).lerp(Color(.20, .16, .046), _rng.randf())
	var phase := _rng.randf() * TAU
	var width := _rng.randf_range(.011, .034)
	var length := _rng.randf_range(.2, .81)
	for j in 8:
		var t := j / 7.0
		var angle := t * 9 + phase
		var q := p + along * length * (t - .5) + along.orthogonal() * sin(angle) * .043
		var y := Plan.get_height(q.x, q.y) + sin(PI * t) * (.044 + .021 * sin(angle * 2)) - .009
		var forward := Vector3(along.x, 0, along.y)
		var side := forward.cross(Vector3.UP).rotated(forward, sin(angle * 1.8))
		for s: int in [-1, 1]:
			var point := Vector3(q.x, y, q.y) + side * s * width * (.78 + .28 * sin(angle))
			var k := _wood.add_vertex(point, side.cross(forward), side, Vector2(t, s),
					Vector2(2, 0), tint * (.66 + .29 * sin(PI * t)))
			if j and s == 1:
				_wood.indices.append_array([k-3, k-1, k, k-3, k, k-2])


## A shallow half-buried limb, with the salt-split forks on its upper side.
func _driftwood(p: Vector2, along: Vector2) -> void:
	var r := _rng.randf_range(.066, .15)
	var span := along.rotated(_rng.randf_range(-.47, .47)) * (r * 10)
	if not _clear(p, span.length() + .24):
		return
	var a := Vector3(p.x - span.x, 0, p.y - span.y)
	var b := Vector3(p.x + span.x, 0, p.y + span.y)
	a.y = Plan.get_height(a.x, a.z) + r * .42
	b.y = Plan.get_height(b.x, b.z) + r * .23
	var start := _wood.vertices.size()
	_bough(a, b, r, r * .44, 0, 13)
	for j in _rng.randi_range(2, 5):
		var joint := a.lerp(b, _rng.randf_range(.12, .83))
		var limb := a.direction_to(b).rotated(Vector3.UP, _rng.randf_range(.48, 1.3) * (-1 if j % 2 else 1))
		var end := joint + limb * r * _rng.randf_range(2, 4) + Vector3.UP * r * _rng.randf_range(.6, 1.7)
		_bough(joint, end, r * .4, r * .13, 0, 6)
	for i in range(start, _wood.vertices.size()):
		_wood.colors[i] *= Color(1.16, 1.28, 1.39)


func _emit(parent: Node3D, tile: Vector2i, timber: Material, tuft: Mesh) -> void:
	if not _wood.vertices.is_empty():
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _wood.to_mesh_arrays())
		mesh.surface_set_material(0, timber)
		var wood := MeshInstance3D.new()
		wood.name = "Wrack_%d_%d" % [tile.x, tile.y]
		wood.mesh = mesh
		wood.visibility_range_end = 175
		wood.set_meta(&"rest", _wood.vertices)
		parent.add_child(wood)
	if _dunes.is_empty():
		return
	var grass := MultiMesh.new()
	grass.transform_format = MultiMesh.TRANSFORM_3D
	grass.use_custom_data = true
	grass.mesh = tuft
	grass.instance_count = _dunes.size()
	for i in _dunes.size():
		grass.set_instance_transform(i, _dunes[i])
		grass.set_instance_custom_data(i, Color(_rng.randf_range(.18, .91), _rng.randf(),
				_rng.randf() * .84, .5 if _rng.randf() < .37 else 0))
	var patch := MultiMeshInstance3D.new()
	patch.name = "DuneGrass_%d_%d" % [tile.x, tile.y]
	patch.multimesh = grass
	patch.visibility_range_end = 202
	patch.set_meta(&"rest", _dunes.duplicate())
	parent.add_child(patch)


## Strand batches span tile edges. Settle each visible piece against the
## changed surface using its original pose, even after overlapping blasts.
static func settle(point: Vector3, reach: float, host: Node3D, ground: Ground) -> void:
	if point.z < TILE * 4 - reach - 8.0:
		return
	var center := Vector2(point.x, point.z)
	var span := Vector2.ONE * (reach + 8.0)
	var first := Vector2i(((center - span) / TILE).floor())
	var last := Vector2i(((center + span) / TILE).floor())
	for z in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var patch := host.get_node_or_null("DuneGrass_%d_%d" % [x, z]) as MultiMeshInstance3D
			if patch:
				var stems: Array = patch.get_meta(&"rest")
				for i in stems.size():
					var pose: Transform3D = stems[i]
					var p := pose.origin
					if Vector2(p.x, p.z).distance_to(center) <= reach + 0.5:
						pose.origin.y += ground.height(p.x, p.z) - Plan.get_height(p.x, p.z)
						patch.multimesh.set_instance_transform(i, pose)
			var wood := host.get_node_or_null("Wrack_%d_%d" % [x, z]) as MeshInstance3D
			if not wood or not wood.get_aabb().grow(reach).has_point(point):
				continue
			var points: PackedVector3Array = wood.get_meta(&"rest").duplicate()
			for i in points.size():
				var p := points[i]
				points[i].y += ground.height(p.x, p.z) - Plan.get_height(p.x, p.z)
			var arrays := wood.mesh.surface_get_arrays(0)
			arrays[Mesh.ARRAY_VERTEX] = points
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			mesh.surface_set_material(0, wood.mesh.surface_get_material(0))
			wood.mesh = mesh
