extends Node3D
## Keep the entire island's skyline in the tree atlas. Promote those same
## roots to detailed, collidable groves around the camera and player.

const Ground := preload("res://scripts/world/crown_ground.gd")
const Plan := preload("res://scripts/world/crown_plan.gd")
const Rocks := preload("res://scripts/world/crown_rocks.gd")
const Sward := preload("res://scripts/world/crown_sward.gd")
const BlastTimber := preload("res://scripts/world/blast_timber.gd")
const TreeBatch := preload("res://scripts/world/forest_view_batch.gd")
const NEAR := Vector4(-2, -1, 16, 21)
const FAR := Vector4(NEAR.z, NEAR.w, DistantTrees.FOREST_FADE.x, DistantTrees.FOREST_FADE.y)
const SHADOW := Vector4(-2, -1, 46, 64)
const TILE := WorldGen.CHUNK_SIZE
const CELLS := 11
const PITCH := TILE / CELLS
const BLUFF := Vector2(-415, -491)

var _player: Node3D
var _ground: Ground
var _horizon: Dictionary[Vector2i, MultiMeshInstance3D] = {}
var _library := VegetationLibrary.new()
var _sward := Sward.new()
var _groves := {}
var _active: Dictionary[Vector2i, StaticBody3D] = {}
var _view: TreeBatch.View
var _last := Vector2.INF


func setup(player: Node3D, ground: Ground) -> void:
	add_to_group(&"blast_forest")
	_player = player
	_ground = ground
	_ground.excavated.connect(_settle)
	process_priority = 100
	_library.near_trunk_segments = 42
	_library.start_generation()
	_plant_island()
	_library.wait_for_generation()
	_library.is_ready()
	for species in ["oak", "ash", "birch"]:
		_library.bark_materials[species].set_shader_parameter("moss_amount", .58)
	var birch: ShaderMaterial = _library.bark_materials.birch
	birch.set_shader_parameter("birch_white", Color("b4ac99"))
	birch.set_shader_parameter("birch_markings", .68)
	birch.set_shader_parameter("weather_contrast", .78)
	birch.set_shader_parameter("normal_strength", 1.65)
	var sun := get_viewport().find_child("Sun", true, false) as DirectionalLight3D
	_view = TreeBatch.View.new(-sun.global_basis.z if sun else Vector3.ZERO, 0)
	_sward.prepare(_library)
	add_child(_sward)
	_process(0.0)


func _plant_island() -> void:
	var noise := FastNoiseLite.new()
	noise.seed = WorldGen.chunk_seed(Vector2i.ZERO, 9953)
	noise.frequency = .029
	noise.fractal_octaves = 2
	var rng := RandomNumberGenerator.new()
	var sectors := {}
	for j in range(-ceili(Plan.HALF_Z / TILE), ceili(Plan.HALF_Z / TILE)):
		for i in range(-ceili(Plan.HALF_X / TILE), ceili(Plan.HALF_X / TILE)):
			var coord := Vector2i(i, j)
			var origin := WorldGen.chunk_origin(coord)
			var sector := DistantTrees.tile_for(origin)
			var corner := WorldGen.chunk_origin(sector * DistantTrees.TILE_CHUNKS)
			var buffer: PackedFloat32Array = sectors.get_or_add(sector, PackedFloat32Array())
			rng.seed = WorldGen.chunk_seed(coord, 9954)
			for row in CELLS:
				for col in CELLS:
					# Leave at least 2.2 m between neighbouring roots, including
					# those of the next chunk. Vary species in stands across tiles.
					var x := origin.x + (col + rng.randf_range(.19, .81)) * PITCH
					var z := origin.z + (row + rng.randf_range(.19, .81)) * PITCH
					var cover := Plan.canopy(x, z)
					if rng.randf() >= cover * .83 or not _woodland(x, z):
						continue
					var soil := Sward.ground(x, z)
					if soil.y < .77 or soil.w < 3.5:
						continue
					var patch := noise.get_noise_2d(x, z) + rng.randf_range(-.23, .23)
					var pine := smoothstep(-120, 370, -z) + .32 * smoothstep(32, 95, soil.w)
					var kind := 6
					var meadow := x > 180 and z > -260
					if rng.randf() > .09 + .78 * pine - .46 * patch or meadow:
						kind = 0 if patch < -.06 else 2
						if patch > .29 or soil.y < .94 or cover < .36:
							kind = 4
					kind += rng.randi_range(0, 1)
					var size := rng.randf_range(.73, 1.36)
					if kind >= 6:
						size *= 1.0 - .38 * smoothstep(60, 138, soil.w)
					# A wider oak buttress needs more soil on the downhill side.
					var slope := sqrt(1.0 - soil.y * soil.y) / soil.y
					var sink := .055 + slope * (1.32 if kind < 4 else .43)
					var point := Vector3(x, soil.w - size * sink, z)
					var up := Vector3.UP.lerp(Vector3(soil.x, soil.y, soil.z), .15).normalized()
					var basis := Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, rng.randf() * TAU)
					var pose := Transform3D(basis.scaled(Vector3.ONE * size), point - _center(coord))
					var grove: Dictionary = _groves.get_or_add(coord, {})
					grove.get_or_add(kind, []).append(pose)
					_sward.reserve(x, z, size * (.77 if kind < 4 else .41))
					var p := point - corner
					buffer.append_array(PackedFloat32Array([size, 0, 0, p.x, 0, size, 0, p.y,
							0, 0, size, p.z, kind % 4, kind >> 2, FAR.z, FAR.w]))
	var horizon := DistantTrees.new()
	for sector: Vector2i in sectors:
		if not sectors[sector].is_empty():
			_horizon[sector] = horizon._make_tile(sector, {"buffer": sectors[sector]}, FAR.z, FAR.w)
			add_child(_horizon[sector])


func blast(point: Vector3, radius: float) -> bool:
	var local := to_local(point)
	var margin := Vector3(radius + 5, 0, radius + 5)
	var first := WorldGen.chunk_coord_for(local - margin)
	var last := WorldGen.chunk_coord_for(local + margin)
	var struck := false
	for z in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var coord := Vector2i(x, z)
			if not _groves.has(coord):
				continue
			var origin := _center(coord)
			var tile := _horizon[DistantTrees.tile_for(origin)]
			var roots: PackedVector3Array = tile.get_meta(&"roots")
			for kind: int in _groves[coord].keys():
				var trees: Array = _groves[coord][kind]
				var tree: Dictionary = _library.trees[TreeSpecies.TREE_VARIANTS[kind].name]
				for i in range(trees.size() - 1, -1, -1):
					var pose: Transform3D = trees[i]
					var p := pose.origin + origin
					if (p - local).slide(Vector3.UP).length_squared() > (radius + 5) ** 2:
						continue
					pose.origin = p + Vector3.UP * (_ground.height(p.x, p.z) - Plan.get_height(p.x, p.z))
					if not BlastTimber.strike(self, global_transform * pose, tree, point, radius):
						continue
					trees.remove_at(i)
					struck = true
					for index in roots.size():
						if (roots[index] + tile.position).distance_squared_to(p) < .001:
							tile.multimesh.set_instance_transform(index,
									Transform3D(Basis.from_scale(Vector3.ONE * .00001), roots[index]))
							break
					_retire(coord)
				if trees.is_empty():
					_groves[coord].erase(kind)
	return struck


func _retire(coord: Vector2i) -> void:
	if _active.has(coord):
		_active[coord].collision_layer = 0
		_active[coord].hide()
		_active[coord].queue_free()
		_active.erase(coord)
		_last = Vector2.INF
		_view.eye = Vector3.INF


## Retain the original poses for repeated strikes. Rebuild only the groves
## whose trunks actually moved, including their colliders and shadow meshes.
func _settle(point: Vector3, reach: float) -> void:
	if Plan.offset(point.x, point.z) < Sward.ROOT_MARGIN - reach:
		return
	_sward.clear_clumps(point, reach)
	var center := Vector2(point.x, point.z)
	var span := Vector2.ONE * (reach + 0.5)
	var first := Vector2i(((center - span) / TILE).floor())
	var last := Vector2i(((center + span) / TILE).floor())
	for z in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var coord := Vector2i(x, z)
			if not _groves.has(coord):
				continue
			var origin := _center(coord)
			var tile := _horizon[DistantTrees.tile_for(origin)]
			var roots: PackedVector3Array = tile.get_meta(&"roots")
			for trees: Array in _groves[coord].values():
				for pose: Transform3D in trees:
					var p := origin + pose.origin
					if Vector2(p.x, p.z).distance_to(center) > reach + 0.5:
						continue
					var shift := _ground.height(p.x, p.z) - Plan.get_height(p.x, p.z)
					if shift >= 0.0:
						continue
					for index in roots.size():
						if (roots[index] + tile.position).distance_squared_to(p) < 0.001:
							var size := pose.basis.y.length()
							var lower := roots[index] + Vector3.UP * shift
							tile.multimesh.set_instance_transform(index, Transform3D(Basis.from_scale(Vector3.ONE * size), lower))
							break
					_retire(coord)


## Keep the landing open and protect the downhill view across the bowl.
## Set low spruce boughs farther back from the trail than meadow herbs.
static func _woodland(x: float, z: float) -> bool:
	if (z > 330 and absf(x) < 120) or Plan.offset(x, z) < 182:
		return false
	var delta := Vector2(x, z) - BLUFF
	if delta.length_squared() < 300 * 300:
		var downhill := -BLUFF.normalized()
		if delta.length_squared() < 28 * 28 or absf(delta.cross(downhill)) < 20 + .48 * delta.dot(downhill):
			return false
	if Plan.beach(x, z) > .05 or Rocks.occupied(x, z, 1.4):
		return false
	for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		if Plan.path(x + d.x * 4, z + d.y * 4) > .12:
			return false
	return true


func _process(_delta: float) -> void:
	if not _view:
		return
	var camera := get_viewport().get_camera_3d()
	var focus := camera.global_position if camera else _player.global_position
	_sward.update_focus(focus, _player.global_position)
	var point := Vector2(focus.x, focus.z)
	if point.distance_squared_to(_last) > 8 * 8:
		_last = point
		_stream(point)
	if camera and _view.refresh(camera):
		for body: StaticBody3D in _active.values():
			for child in body.get_children():
				if child is TreeBatch:
					child.filter(_view)


static func _center(coord: Vector2i) -> Vector3:
	return WorldGen.chunk_origin(coord) + Vector3(.5, 0, .5) * TILE


func _stream(point: Vector2) -> void:
	var home := Vector2i((point / TILE).floor())
	for coord: Vector2i in _active.keys():
		if point.distance_to((Vector2(coord) + Vector2.ONE * .5) * TILE) > 190:
			_active[coord].queue_free()
			_active.erase(coord)
	for z in range(-3, 4):
		for x in range(-3, 4):
			var coord := home + Vector2i(x, z)
			if _active.has(coord) or not _groves.has(coord):
				continue
			if point.distance_to((Vector2(coord) + Vector2.ONE * .5) * TILE) > 158:
				continue
			var body := StaticBody3D.new()
			body.collision_layer = 2
			body.collision_mask = 0
			body.position = _center(coord)
			add_child(body)
			_active[coord] = body
			for kind: int in _groves[coord]:
				var tree: Dictionary = _library.trees[TreeSpecies.TREE_VARIANTS[kind].name]
				var buffer := PackedFloat32Array()
				for pose: Transform3D in _groves[coord][kind]:
					var b := pose.basis
					var p := pose.origin
					var root := body.position + p
					p.y += _ground.height(root.x, root.z) - Plan.get_height(root.x, root.z)
					buffer.append_array(PackedFloat32Array([b.x.x, b.y.x, b.z.x, p.x,
							b.x.y, b.y.y, b.z.y, p.y, b.x.z, b.y.z, b.z.z, p.z]))
					var shape := CylinderShape3D.new()
					shape.radius = tree.trunk_radius * b.y.length() * .9
					shape.height = tree.height * b.y.length() * .46 + .4
					var trunk := CollisionShape3D.new()
					trunk.shape = shape
					trunk.basis = b.orthonormalized()
					trunk.position = p + trunk.basis.y * (shape.height * .5 - .4)
					body.add_child(trunk)
				_batch(body, tree.woods_near, buffer, NEAR)
				_batch(body, tree.woods_far, buffer, FAR)
				_batch(body, tree.shadow, buffer, SHADOW)


static func _batch(body: StaticBody3D, mesh: Mesh, buffer: PackedFloat32Array, fade: Vector4) -> void:
	var batch := TreeBatch.new()
	batch.multimesh = MultiMesh.new()
	batch.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	batch.multimesh.mesh = mesh
	batch.multimesh.instance_count = buffer.size() / ForestBatch.STRIDE
	batch.multimesh.buffer = buffer
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if fade == SHADOW \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	batch.set_instance_shader_parameter("lod_fade_range", fade)
	body.add_child(batch)
	batch.bounds(buffer, fade)
