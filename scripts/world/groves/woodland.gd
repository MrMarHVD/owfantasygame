extends RefCounted
## Ordinary trees set the scale of the old growth. Plant these after the
## large trunks have claimed their ground and before dressing the forest floor.


func build(root: Node3D, land: RefCounted) -> void:
	var trees := Stand.new()
	trees.name = "MixedWoodland"
	root.add_child(trees)
	trees.populate(land)


## Use the Highroad's woody meshes, ivy, collision, shadow casters and
## distance transitions. Only the distribution and footing change here.
class Stand extends HighroadForest:
	const REACH := 154.0
	const OAK := 0
	const ASH := 2
	const BIRCH := 4
	const SPRUCE := 6
	var _patch := FastNoiseLite.new()
	var _veterans: PackedVector4Array

	func populate(land: RefCounted) -> void:
		_veterans = land.tree_feet.duplicate()
		land.veteran_count = _veterans.size()
		library.generate_now()
		for kind in ["oak", "ash", "birch", "spruce"]:
			var bark: ShaderMaterial = library.bark_materials[kind]
			bark.set_shader_parameter("moss_amount", 0.68 if land.magic else 0.51)
			bark.set_shader_parameter("weather_contrast", 0.72)
		library.bark_materials.birch.set_shader_parameter("birch_white", Color("bbb39f"))
		var salt := 8627 if land.magic else 8629
		_patch.seed = WorldGen.chunk_seed(Vector2i.ZERO, salt)
		_patch.frequency = 0.035
		_patch.fractal_octaves = 2
		var count := ceili(REACH / CELL)
		for j in range(-count, count):
			for i in range(-count, count):
				var cell := Vector2i(i, j)
				_rng.seed = WorldGen.chunk_seed(cell, salt + 1)
				# A jitter margin leaves at least two metres between boles.
				var point := Vector2(cell) * CELL + Vector2(_rng.randf_range(1.0, CELL - 1.0),
						_rng.randf_range(1.0, CELL - 1.0))
				if point.length_squared() < REACH * REACH:
					_seedling(land, point)
		_build_groves()
		_groves.clear()
		_veterans.clear()

	func _seedling(land: RefCounted, p: Vector2) -> void:
		var x := p.x
		var z := p.y
		var edge := absf(x - float(land.path_x(z)))
		# Let saplings close the sight line beyond the first bend. A
		# uniform gap along the whole trail cuts a trench to the horizon.
		var verge := lerpf(6.8, 2.5, smoothstep(18.0, 46.0, absf(z - 15.0)))
		if edge < verge or land.blocked(x, z):
			return
		# Leave a break in the canopy for raking light across the trailhead.
		var corridor := absf(x - 0.53 * (z - 22.0))
		var clearing := (1.0 - smoothstep(2.5, 9.0, corridor)) * smoothstep(-39.0, -18.0, z)
		var thicket := _patch.get_noise_2d(x + 120.0, z)
		var density := (0.71 if land.magic else 0.58) + 0.61 * thicket - 0.73 * clearing
		if _rng.randf() > density * smoothstep(verge, verge + 4.0, edge):
			return
		var h: float = land.height(x, z)
		var dx: float = land.height(x + 0.5, z) - land.height(x - 0.5, z)
		var dz: float = land.height(x, z + 0.5) - land.height(x, z - 0.5)
		var slope := Vector2(dx, dz).length()
		if slope > 0.82:
			return
		# The damp hollow favours ash; spruce colonises colder, higher banks.
		var exposure := _patch.get_noise_2d(x, z) + _rng.randf_range(-0.21, 0.21)
		if land.magic:
			exposure -= 0.22 * (1.0 - smoothstep(5.0, 18.0, absf(z + 24.0)))
		else:
			exposure += 0.32
		var species := SPRUCE
		if exposure < -0.22:
			species = OAK
		elif exposure < -0.02:
			species = ASH
		elif exposure < 0.13:
			species = BIRCH
		if slope > 0.29 and species < BIRCH:
			species = BIRCH if land.magic else SPRUCE
		var kind := species + _rng.randi_range(0, 1)
		var tree: Dictionary = library.trees[TreeSpecies.TREE_VARIANTS[kind].name]
		var growth := _rng.randf_range(0.81, 1.37)
		if species == SPRUCE and _rng.randf() < (0.22 if land.magic else 0.42):
			growth = _rng.randf_range(0.49, 0.79)
		var radius: float = tree.trunk_radius * growth
		# Keep the entire flare out of veteran root collars on both sides.
		var foot := radius * 1.36
		for other in _veterans:
			if p.distance_squared_to(Vector2(other.x, other.z)) < (foot + other.w) ** 2:
				return
		var sink := growth * 0.05 + slope * radius * 0.55
		var origin := Vector3(x, h - sink, z)
		var axes := Basis(Vector3.UP, _rng.randf() * TAU)
		axes = Basis(Quaternion(Vector3.UP, Vector3(-dx * 0.09, 1, -dz * 0.09).normalized())) * axes
		var pose := Transform3D(axes.scaled(Vector3.ONE * growth), origin)
		var tile := Vector2i((p / TILE).round())
		var grove: Dictionary = _groves.get_or_add(tile, {})
		grove.get_or_add(kind, []).append(pose)
		land.reserve(x, z, foot)
		if species == SPRUCE:
			land.spruces[p] = true
		tree_count += 1
