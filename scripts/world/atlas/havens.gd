extends RefCounted
## Open country, dead oak woods and the five small islands. A shared field
## carries the drifts across tile boundaries. The bare trunks carry collision.

const Cover := preload("res://scripts/world/atlas/cover.gd")
const Flora := preload("res://scripts/world/atlas/havens_flora.gd")
const Spires := preload("res://scripts/world/alpine/flowers_spires.gd")
const BEDS := {
	&"dead": [&"leaf_litter", &"leaf_litter", &"silver"],
	&"tarn": [&"reed", &"reed", &"fern", &"reed", &"buttercup"],
	&"heath": [&"heather", &"heather", &"bramble", &"heather", &"silver"],
	&"meadows": [&"buttercup", &"cornflower", &"daisy", &"poppy", &"buttercup"],
	&"islet1": [&"campion", &"rose", &"lupine", &"daisy"],
	&"islet2": [&"wood_sorrel", &"fern", &"leaf_litter"],
	&"islet3": [&"silver", &"heather", &"silver"],
	&"islet4": [&"bramble", &"fern", &"lupine"],
	&"islet5": [&"wood_sorrel", &"campion", &"bramble"],
}
const SNAGS := [&"GnarledOak", &"SilverSnag", &"StormShard", &"BareAsh"]
var _rng := RandomNumberGenerator.new()
var _beds := FastNoiseLite.new()
var _meshes := {}
var _flowers := ShaderMaterial.new()
var _boles := {}


func _init() -> void:
	_beds.seed = WorldGen.chunk_seed(Vector2i.ZERO, 67101)
	_beds.frequency = .097
	_beds.fractal_octaves = 2
	_flowers.shader = preload("res://assets/shaders/foliage_flower.gdshader")
	_flowers.set_shader_parameter("fade_start", 31.)
	_flowers.set_shader_parameter("fade_end", 54.)
	_flowers.set_shader_parameter("wind_strength", .34)


func populate(root: Node3D, coord: Vector2i) -> void:
	_rng.seed = WorldGen.chunk_seed(coord, 41232)
	var corner := Vector2(coord) * WorldGen.CHUNK_SIZE
	var area := Rect2(corner, Vector2.ONE * WorldGen.CHUNK_SIZE)
	var lakes := WorldGen.lakes_in_rect(area)
	var groups := {}
	var blooms := PackedVector3Array()
	var body: StaticBody3D
	for z in 16:
		for x in 16:
			var p := corner + (Vector2(x, z) + Vector2(_rng.randf(), _rng.randf())) * 4.
			var region := WorldGen.atlas.regions.region_at(p.x, p.y)
			if not BEDS.has(region):
				continue
			# One offset candidate in every 8 m cell keeps forks clear of
			# their neighbours and leaves alternating glades and thickets.
			if region == &"dead" and x % 2 == 0 and z % 2 == 0:
				var foot := p + Vector2.ONE * 2.
				if _beds.get_noise_2d(foot.x, foot.y) > -.31 and WorldGen.atlas.regions.region_at(foot.x, foot.y) == &"dead":
					if not body:
						body = StaticBody3D.new()
						body.name = "DeadWood"
						body.collision_layer = 2
						body.collision_mask = 0
						root.add_child(body)
					_snag(body, groups, foot, corner)
			var wind := region == &"heath" or region == &"islet3"
			var sample := Vector2(p.x * .35, p.y + .31 * p.x) if wind else p
			var bed := _beds.get_noise_2d(sample.x, sample.y)
			if _rng.randf() > .51 + .93 * bed and WorldGen.atlas.roads.distance_to(p) > 5.5:
				continue
			var options: Array = BEDS[region]
			var patch := _beds.get_noise_2d(sample.x + 917., sample.y - 41.) + _rng.randf_range(-.15, .15)
			var index := clampi(floori((patch + .5) * options.size()), 0, options.size() - 1)
			var kind: StringName = options[index]
			var count := 3 if region == &"dead" else _rng.randi_range(3, 6)
			if WorldGen.atlas.roads.distance_to(p) < 8.:
				count += 4
			var scale := _rng.randf_range(.92, 1.48)
			for j in count:
				var point := p + Vector2.from_angle(_rng.randf() * TAU) * (.32 * j)
				if not area.has_point(point):
					continue
				if j and WorldGen.atlas.regions.region_at(point.x, point.y) != region:
					continue
				if WorldGen.atlas.roads.reserved(point, .42):
					continue
				var h := WorldGen.get_height(point.x, point.y)
				var plant := kind
				if region == &"tarn":
					# Continue each drift across the waterline without growing
					# tall rushes on dry hills or drowning upland flowers.
					var depth := TerrainSurface.water_plane(point.x, point.y, lakes) - h
					if depth > (.22 if kind == &"reed" else .0):
						continue
					if kind == &"reed" and depth < -.85:
						plant = &"heather" if patch < -.26 else (&"fern" if patch < 0. else &"buttercup")
				if h < WorldGen.SEA_LEVEL + (.18 if plant == &"reed" else 1.8):
					continue
				var yaw := _rng.randf_range(-.41, .41) if wind else _rng.randf() * TAU
				var basis := Basis(Vector3.UP, yaw).scaled(Vector3.ONE * scale * _rng.randf_range(.73, 1.18))
				var origin := Vector3(point.x - corner.x, h, point.y - corner.y)
				groups.get_or_add(plant, []).append(Transform3D(basis, origin))
				if not j and (FloraGenerator.SPECIES.has(plant) or plant in [&"heather", &"rose", &"lupine"]):
					blooms.append(origin)
	_fringes(corner, groups, lakes)
	for kind: StringName in groups:
		var snag := kind in SNAGS
		var fade := Vector2(103, 125) if snag else Vector2.ZERO
		var batch := HighroadForestFloor.plant_batch(_mesh(kind), groups[kind], fade)
		batch.name = kind
		if snag:
			batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		root.add_child(batch)
	if not blooms.is_empty():
		var marks: Dictionary = root.get_meta(&"atlas_marks", {})
		marks[&"flower"] = blooms
		root.set_meta(&"atlas_marks", marks)


func _mesh(kind: StringName) -> ArrayMesh:
	if not _meshes.has(kind):
		if kind in SNAGS:
			_deadwood(kind)
		elif kind in [&"heather", &"reed"]:
			_meshes[kind] = Flora.new().build(kind, _flowers)
		elif FloraGenerator.SPECIES.has(kind):
			_meshes[kind] = FloraGenerator.build_clump(FloraGenerator.SPECIES[kind], 940, _flowers, true)
		elif kind in [&"lupine", &"rose", &"silver"]:
			_meshes.merge(Spires.new().build(_flowers))
		else:
			_meshes.merge(ForestFlora.new().build_clumps())
	return _meshes[kind]


## The high roots and fluted bark come from the normal woodland generator.
## Old storm breaks carry shorter scaffold limbs and no fine crowns.
func _deadwood(kind: StringName) -> void:
	var oak := kind in [&"GnarledOak", &"StormShard"]
	var species := TreeSpecies.OAK.duplicate() if oak else TreeSpecies.ASH.duplicate()
	species.leaf_levels_from = 5
	species.trunk_lean = .13
	species.wobble = [.053, .23, .28, .28]
	species.children = [7, 4, 3] if oak else [9, 4, 3]
	if kind == &"StormShard":
		species.height = Vector2(4., 7.)
		species.children = [4, 2, 2]
		species.trunk_taper = 1.52
	var tree := TreeGenerator.new()
	var data := tree.generate(species, 217 + 77 * SNAGS.find(kind), TreeGenerator.Lod.NEAR)
	var bark := VegetationLibrary.bark_material(species.bark, preload("res://assets/shaders/bark.gdshader"))
	bark.set_shader_parameter("bark_roughness", preload("res://assets/textures/vegetation/Bark001_1K-JPG_Roughness.jpg"))
	bark.set_shader_parameter("weathering", preload("res://assets/textures/vegetation/Bark007_1K-JPG_Color.jpg"))
	bark.set_shader_parameter("tint", Color("675e53") if oak else Color("c4c3c1"))
	bark.set_shader_parameter("weather_contrast", .92)
	bark.set_shader_parameter("moss_amount", .035)
	bark.set_shader_parameter("wind_strength", .09)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data.bark, [], {},
			Mesh.ARRAY_CUSTOM_RG_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	mesh.surface_set_material(0, bark)
	_meshes[kind] = mesh
	var trunk := tree._branches[0]
	_boles[kind] = Vector4(trunk.points[5].x, trunk.points[5].y, trunk.points[5].z, data.trunk_radius)


func _snag(body: StaticBody3D, groups: Dictionary, foot: Vector2, corner: Vector2) -> void:
	if WorldGen.atlas.roads.reserved(foot, 1.82):
		return
	var h := WorldGen.get_height(foot.x, foot.y)
	if h < WorldGen.SEA_LEVEL + 2.8:
		return
	var kind: StringName = SNAGS[_rng.randi() % SNAGS.size()]
	var size := _rng.randf_range(.72, 1.46)
	var basis := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * size)
	# Keep the seeded positions and yaw. Use the upright snag at tight
	# bends where a low fork would project into the walking lane.
	if WorldGen.atlas.roads.reserved(foot, Cover.LOW_REACH[kind] * size - .5):
		kind = &"BareAsh"
	_mesh(kind)
	var origin := Vector3(foot.x - corner.x, h, foot.y - corner.y)
	groups.get_or_add(kind, []).append(Transform3D(basis, origin))
	var bole: Vector4 = _boles[kind]
	var axis := basis * Vector3(bole.x, bole.y, bole.z)
	var shape := CylinderShape3D.new()
	shape.radius = bole.w * size
	shape.height = axis.length() + .44
	var node := CollisionShape3D.new()
	node.shape = shape
	node.position = origin + axis * .5
	node.quaternion = Quaternion(Vector3.UP, axis.normalized())
	body.add_child(node)


## Dense stands follow the contoured edge of each peat pool. Leave patches
## of bare bank between rushes and keep the seed heads above the water.
func _fringes(corner: Vector2, groups: Dictionary, lakes: Array[Dictionary]) -> void:
	for lake in lakes:
		var center: Vector2 = lake.center
		if WorldGen.atlas.regions.region_at(center.x, center.y) != &"tarn":
			continue
		for i in 1200:
			var p := corner + Vector2(_rng.randf(), _rng.randf()) * WorldGen.CHUNK_SIZE
			if p.distance_squared_to(center) > lake.radius * lake.radius or _beds.get_noise_2dv(p) < -.18:
				continue
			var h := WorldGen.get_height(p.x, p.y)
			if h < lake.level - .28 or h > lake.level + .54:
				continue
			var frame := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * _rng.randf_range(1., 1.72))
			groups.get_or_add(&"reed", []).append(Transform3D(frame, Vector3(p.x - corner.x, h, p.y - corner.y)))
