extends RefCounted
## Reusable parts of the Elderwood study. Each tree gets a different foot
## fitted to the ground, with an upright bole and independent crown above.

const Giants := preload("res://scripts/world/groves/giants.gd")
const Trillium := preload("res://scripts/world/groves/flora_whorls.gd")
const VARIANTS := 3
const RADIUS := 4.0
const LENGTH := 8.0
const HEIGHT := 120.0

# Build the individual roots in their own horizontal frame. The final
# grade, reach and clearance are measured in world space in _buttress.
class Bed:
	func height(_x: float, _z: float) -> float:
		return 0.

	func path_x(_z: float) -> float:
		return INF


var _trees := Giants.new()
var _stems: Array[ArrayMesh] = []
var _roots: Array[ArrayMesh] = []
var _contact: Dictionary[ArrayMesh, PackedVector3Array] = {}
var _sprouts: Array[Array] = []
var _plants := {}
var _rng := RandomNumberGenerator.new()
var _ground := WorldGen.HeightSampler.new()
var _groups: Dictionary[ArrayMesh, Array] = {}
var _faces := PackedVector3Array()
var _origin: Vector3


func populate(root: Node3D, coord: Vector2i) -> void:
	_origin = WorldGen.chunk_origin(coord)
	_rng.seed = WorldGen.chunk_seed(coord, 782158)
	var ruin := RuinSites.site(coord)
	var cave := CaveSites.site(coord)
	var marks := PackedVector3Array()
	# Each jittered cell belongs to a single chunk. Keeping half a trunk
	# spacing at the outer edge makes neighbours independent of load order.
	var cell := WorldGen.CHUNK_SIZE / 3.0
	for row in 3:
		for col in 3:
			var jitter := Vector2(_rng.randf(), _rng.randf()) * .54 + Vector2.ONE * .23
			var local := (Vector2(col, row) + jitter) * cell
			var p := Vector2(_origin.x, _origin.z) + local
			if WorldGen.atlas.regions.region_at(p.x, p.y) != &"elderwood":
				continue
			var radius := _rng.randf_range(2.6, 5.05)
			var edge := WorldGen.atlas.roads.distance_to(p)
			if edge < radius * 1.62 + 4.2 or WorldGen.atlas.coast.distance(p.x, p.y) < 17.:
				continue
			if not cave.is_empty() and CaveSites.FOOTPRINT.grow(12).has_point(p - cave.center):
				continue
			if not ruin.is_empty() and p.distance_to(ruin.center) < RuinSites.RADIUS + 11.:
				continue
			if _stems.is_empty():
				_nursery()
			var base := Vector3(local.x, _ground.get_height(p.x, p.y), local.y)
			marks.append(base)
			_grow(base, radius, edge)
	if marks.is_empty():
		return
	var body := StaticBody3D.new()
	body.name = "Redwoods"
	body.collision_layer = 2
	body.collision_mask = 0
	root.add_child(body)
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(_faces)
	_faces.clear()
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	for mesh in _groups:
		_batch(body, mesh, _groups[mesh])
	_groups.clear()
	var chart: Dictionary = root.get_meta(&"atlas_marks", {})
	chart[&"giant"] = marks
	root.set_meta(&"atlas_marks", chart)


func _nursery() -> void:
	_trees._materials(VARIANTS)
	_trees._land = Bed.new()
	_trees._rng.seed = 271828
	_plants = ForestFlora.new().build_clumps()
	_plants.trillium = Trillium.new().build(false)
	for i in VARIANTS:
		_trees._surface = Giants.Surface.new()
		_trees._bole(Vector3.ZERO, HEIGHT, RADIUS, 1.1 + i, i + 7, true)
		_stems.append(_mesh(true))
		_trees._surface = Giants.Surface.new()
		_trees._ferns.clear()
		_trees._root(Vector3.ZERO, Vector3.RIGHT, LENGTH, 1.5, 6.1, true)
		_roots.append(_mesh(false))
		_sprouts.append(_trees._ferns.duplicate())


## Skip whole rings and sectors so the bark grain and knots stay anchored
## across LODs. Physics only needs the first twelve metres and main roots.
func _mesh(stem: bool) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var surface := _trees._surface
	var lods := {}
	for step: int in [2, 4]:
		var indices := PackedInt32Array()
		if stem:
			_grid(indices, Giants.BOLE, step, true)
		else:
			_grid(indices, Giants.RUNNER, step, false)
			_grid(indices, Giants.FORK, step, false, (Giants.RUNNER.x + 1) * (Giants.RUNNER.y + 1))
		lods[.014 if step == 2 else .045] = indices
	var contact := PackedInt32Array()
	_grid(contact, Vector2i(Giants.BOLE.x, 16) if stem else Giants.RUNNER, 4 if stem else 5, stem)
	var points := PackedVector3Array()
	for i in contact:
		points.append(surface.vertices[i])
	_contact[mesh] = points
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surface.to_mesh_arrays(), [], lods)
	mesh.surface_set_material(0, _trees._bark)
	return mesh


static func _grid(indices: PackedInt32Array, size: Vector2i, step: int, stem: bool, first := 0) -> void:
	var rows := size.y
	for j in range(0, rows, step):
		for k in range(0, size.x, step):
			var a := first + j * (size.x + 1) + k
			var b := a + mini(step, size.x - k)
			var c := a + mini(step, rows - j) * (size.x + 1)
			var d := c + b - a
			if stem:
				indices.append_array([a, d, b, a, c, d])
			else:
				indices.append_array([a, d, c, a, b, d])


func _grow(base: Vector3, radius: float, edge: float) -> void:
	var index := _rng.randi_range(0, VARIANTS - 1)
	var height := 70. + radius * _rng.randf_range(10., 16.)
	var turn := _rng.randf() * TAU
	var size := Vector3(radius / RADIUS, height / HEIGHT, radius / RADIUS)
	var axis := Basis(Vector3.UP, turn)
	_place(_stems[index], Transform3D(axis * Basis.from_scale(size), base))
	var crown := Transform3D(axis.scaled(Vector3.ONE * height / 100.), base)
	_place(_trees._limbs[index], crown)
	_place(_trees._needles[index], crown)
	_place(_trees._shadows[index], crown)
	var lobes := index + 7
	for j in lobes:
		var angle := turn + (TAU * j - (1.1 + index)) / lobes
		var ray := Vector3.RIGHT.rotated(Vector3.UP, angle)
		var reach := minf(radius * _rng.randf_range(1.4, 2.35), edge - radius * .8 - 4.2)
		_buttress(base + ray * radius * .8, ray, reach, radius)
		_bed(base + ray * (radius * .8 + reach + .45))


func _buttress(heel: Vector3, ray: Vector3, reach: float, radius: float) -> void:
	var a := _origin + heel
	var b := a + ray * reach
	heel.y = _ground.get_height(a.x, a.z) - .13
	var rise := _ground.get_height(b.x, b.z) - .18 - heel.y
	var run := (ray * reach + Vector3.UP * rise) / LENGTH
	var lift := Vector3.UP * radius * _rng.randf_range(.21, .32)
	var side := ray.cross(Vector3.UP) * radius * _rng.randf_range(.17, .32)
	var pose := Transform3D(Basis(run, lift, side), heel)
	var variant := _rng.randi_range(0, VARIANTS - 1)
	_place(_roots[variant], pose)
	for fern: Transform3D in _sprouts[variant]:
		if _rng.randf() < .6:
			_place(_plants.fern, Transform3D(fern.basis, pose * fern.origin))


func _bed(tip: Vector3) -> void:
	var herb: ArrayMesh = _plants.trillium if _rng.randf() < .24 else _plants.wood_sorrel
	for i in 5:
		var p := tip + Vector3.RIGHT.rotated(Vector3.UP, _rng.randf() * TAU) * _rng.randf_range(.28, 1.68)
		var site := _origin + p
		p.y = _ground.get_height(site.x, site.z)
		var scale := _rng.randf_range(.76, 1.48)
		var basis := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * scale)
		# The widest fronds reach .72 m before wind. Test the jittered site
		# after all draws so skipping a clump never moves the next tree.
		if WorldGen.atlas.roads.reserved(Vector2(site.x, site.z), .8 * scale):
			continue
		_place(_plants.fern if i < 2 else herb, Transform3D(basis, p))


func _place(mesh: ArrayMesh, pose: Transform3D) -> void:
	_groups.get_or_add(mesh, []).append(pose)
	if _contact.has(mesh):
		_faces.append_array(pose * _contact[mesh])


func _batch(parent: Node3D, mesh: ArrayMesh, poses: Array) -> void:
	if mesh in _plants.values():
		parent.add_child(HighroadForestFloor.plant_batch(mesh, poses))
		return
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh
	batch.instance_count = poses.size()
	for i in poses.size():
		batch.set_instance_transform(i, poses[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = batch
	node.visibility_range_end = 135. if mesh in _roots else 225.
	if mesh in _trees._shadows:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	elif mesh in _trees._limbs or mesh in _trees._needles:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
