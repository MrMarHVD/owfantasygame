extends MeshInstance3D
## Cascades of ripe redcurrants beneath folded sprays of woodland leaves.
## Only the fruit is removed by browsing. Each clump grows back independently.

const BUNCHES := 8
const BERRIES := 11
var _fruit := MultiMeshInstance3D.new()


class Canes extends ForestFlora:
	func grow(seed_value: int, clusters: PackedVector3Array) -> ArrayMesh:
		_rng.seed = seed_value
		for i in BUNCHES:
			var outward := Vector3.RIGHT.rotated(Vector3.UP, i * 2.4 + _rng.randf_range(-.22, .22))
			var side := outward.cross(Vector3.UP)
			var base := outward * .065 + Vector3.DOWN * .065
			var mid := outward * .13 + Vector3.UP * _rng.randf_range(.29, .41)
			var tip := outward * _rng.randf_range(.18, .46) + Vector3.UP * _rng.randf_range(.63, .79)
			var phase := _rng.randf()
			var bark := Color(.73, .46, .32)
			for axis: Vector3 in [side, outward]:
				_stem(base, mid, axis, .011, .006, phase, bark)
				_stem(mid, tip, axis, .006, .003, phase, bark)
				_stem(tip, tip + Vector3.DOWN * .113, axis, .002, .001, phase, bark)
			clusters.append(tip)
			for j in 5:
				var start := mid.lerp(tip, j * .25)
				var radial := outward.rotated(Vector3.UP, signf(j % 2 - .5) * 1.13)
				var length := _rng.randf_range(.21, .34)
				var leaf := Color(.92, 1, .76).lerp(Color(.74, .69, .41), _rng.randf())
				for k in 3:
					var t := k * .5
					var stem := radial + Vector3.UP * (.66 - t + j * .076)
					_strip(start + stem * t * length, stem.normalized(), radial.cross(Vector3.UP),
							length * .43, BRAMBLE, t, Color(leaf * (.56 + .44 * t), .61 + .35 * t),
							_wind(start, phase))
		# Keep woody shoots stationary so fruit and stems stay in contact.
		return _finish(65.0, true)


func plant(seed_value: int) -> void:
	var tips := PackedVector3Array()
	mesh = Canes.new().grow(seed_value, tips)
	visibility_range_end = 65.0
	var berry := SphereMesh.new()
	berry.radius = .014
	berry.height = .029
	berry.radial_segments = 8
	berry.rings = 4
	var skin := StandardMaterial3D.new()
	skin.vertex_color_use_as_albedo = true
	skin.roughness = .34
	berry.material = skin
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.mesh = berry
	batch.instance_count = tips.size() * BERRIES
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for i in batch.instance_count:
		var j := i % BERRIES
		var offset := Vector3.RIGHT.rotated(Vector3.UP, j * 2.4) * (.023 - .0011 * j)
		var center := tips[floori(float(i) / BERRIES)] + offset + Vector3.DOWN * (.02 + .009 * j)
		var size := rng.randf_range(.86, 1.16)
		batch.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * size), center))
		batch.set_instance_color(i, Color(.25, .006, .014).lerp(Color(.83, .082, .026), rng.randf()))
	_fruit.multimesh = batch
	_fruit.visibility_range_end = 36.0
	add_child(_fruit)


func ripe() -> bool:
	return _fruit.visible


func browse() -> void:
	var batch := _fruit.multimesh
	if batch.visible_instance_count < 0:
		batch.visible_instance_count = batch.instance_count
	batch.visible_instance_count -= 2 * BERRIES
	if batch.visible_instance_count == 0:
		_fruit.hide()
		await get_tree().create_timer(90.0, false).timeout
		batch.visible_instance_count = batch.instance_count
		_fruit.show()
