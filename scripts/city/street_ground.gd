extends Node3D
## The street bed and the walkable surface share a single footprint. On the
## pass the latter belongs to HighroadTerrain. Town has its own flat foundation.

const Cut := preload("res://scripts/world/blast_cut.gd")
const Crater := preload("res://scripts/world/blast_crater.gd")
const EXTENT := 68
const SIDE := 2 * EXTENT + 1

var _tiles: Dictionary[MeshInstance3D, CityStreets.Setts] = {}
var _bed: MeshInstance3D
var _ground: MeshInstance3D
var _floor: CollisionShape3D
var _grid := CityMesh.new()
var _heights := PackedFloat32Array()


func _ready() -> void:
	add_to_group(&"blast_terrain")


func register(node: MeshInstance3D, mesh: CityMesh) -> void:
	node.add_to_group(&"blast_managed")
	if mesh is CityStreets.Tile:
		_tiles[node] = mesh.setts
	elif node.name == &"Streets":
		_bed = node
	else:
		_ground = node
		var body := node.get_child(0)
		body.add_to_group(&"blast_managed")
		_floor = body.get_child(0)
		_build_grid()


func blast_material(_point: Vector3) -> StringName:
	return &"stone"


func excavate(point: Vector3, radius: float) -> bool:
	if radius <= 0.0:
		return false
	var p := to_local(point)
	var center := Vector2(p.x, p.z)
	if _ground:
		if maxf(absf(p.x), absf(p.z)) > EXTENT:
			return false
		var ray := PhysicsRayQueryParameters3D.create(point + Vector3.UP * .4, point - Vector3.UP * .4, 1)
		if get_world_3d().direct_space_state.intersect_ray(ray).get("collider") != _floor.get_parent():
			return false
		_lower(center, radius)
	else:
		if center.length_squared() > 62.0 * 62.0:
			return false
		var lowered := false
		for land in get_tree().get_nodes_in_group(&"blast_terrain"):
			if land is HighroadTerrain and land.get_world_3d() == get_world_3d():
				lowered = land.excavate(point, radius, true)
				break
		if not lowered:
			return false
		# Moss, flower heads and gutter stones beside the gate.
		var gutter := get_node_or_null("../../StreetGardens/Gutters") as MeshInstance3D
		if gutter:
			Cut.cut(gutter, to_global(Vector3(p.x, 0, p.z)), radius)
			for child in gutter.get_children():
				if child is MeshInstance3D:
					Cut.cut(child, to_global(Vector3(p.x, 0, p.z)), radius)
	# Even an impact at the bottom of an existing hollow tears its rim
	# from the original street level. Clip the thin mortar under the setts.
	var surface := Vector3(p.x, 0, p.z)
	Cut.cut(_bed, to_global(surface), radius)
	for tile in _tiles:
		if tile.mesh and tile.get_aabb().grow(radius).has_point(surface):
			_tiles[tile].lift(tile, center, radius)
	return true


## Match the original 136 m collision box using one-metre height samples.
## Preserve the original distant meadow beyond the walkable district.
func _build_grid() -> void:
	_heights.resize(SIDE * SIDE)
	for z in range(-EXTENT, EXTENT + 1):
		for x in range(-EXTENT, EXTENT + 1):
			var k := _grid.vertices.size()
			_grid.vertices.append(Vector3(x, -.06, z))
			_grid.normals.append(Vector3.UP)
			_grid.colors.append(CityMesh._swatches[&"grass"])
			if x < EXTENT and z < EXTENT:
				_grid.indices.append_array([k, k + 1, k + SIDE, k + 1, k + SIDE + 1, k + SIDE])
	for i in 4:
		_grid.frame.basis = Basis(Vector3.UP, i * PI / 2)
		_grid.quad(Vector3(-330, -.06, 330), Vector3(330, -.06, 330),
				Vector3(EXTENT, -.06, EXTENT), Vector3(-EXTENT, -.06, EXTENT), &"grass")


func _lower(center: Vector2, radius: float) -> void:
	# Colour all three corners of exposed triangles as torn earth. The paint
	# shader decodes alpha as a material ID, so a mixed triangle grows turf.
	var rim := Vector2.ONE * (radius + 1.42)
	var start := Vector2i((center - rim).floor()).max(-Vector2i.ONE * EXTENT)
	var stop := Vector2i((center + rim).ceil()).min(Vector2i.ONE * EXTENT)
	for z in range(start.y, stop.y + 1):
		for x in range(start.x, stop.x + 1):
			var k := (z + EXTENT) * SIDE + x + EXTENT
			var offset := Vector2(x, z) - center
			if offset.length_squared() > rim.x * rim.x:
				continue
			var y := minf(_heights[k], -Crater.depth(offset, radius))
			_heights[k] = y
			_grid.vertices[k].y = y - .06 * smoothstep(-.15, 0., y)
			var grain := float(hash(Vector2i(x, z)) & 255) / 255.0
			_grid.colors[k] = CityMesh._swatches[&"soil"].darkened(minf(-y * .38, .5) + grain * .15)
	for z in range(maxi(-EXTENT + 1, start.y - 1), mini(EXTENT, stop.y + 2)):
		for x in range(maxi(-EXTENT + 1, start.x - 1), mini(EXTENT, stop.x + 2)):
			var k := (z + EXTENT) * SIDE + x + EXTENT
			_grid.normals[k] = Vector3(_heights[k - 1] - _heights[k + 1], 2.,
					_heights[k - SIDE] - _heights[k + SIDE]).normalized()
	var shape := HeightMapShape3D.new()
	shape.map_width = SIDE
	shape.map_depth = SIDE
	shape.map_data = _heights
	_floor.position = Vector3.ZERO
	_floor.shape = shape
	_ground.mesh = _grid.to_mesh()
