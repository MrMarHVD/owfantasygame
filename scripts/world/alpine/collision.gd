extends RefCounted
## Use the actual riverbed, walkable ledges and arch opening. Group repeated
## props spatially so a single player step tests only nearby trunks and stones.


func build(scene: Node3D, land: RefCounted, ground: ConcavePolygonShape3D) -> void:
	var body := _body(1)
	_add(body, ground, Transform3D.IDENTITY)
	scene.get_node("Ground").add_child(body)
	props(scene, land)


func props(scene: Node3D, land: RefCounted) -> void:
	for part in scene.get_node("Stone").get_children():
		if part is MeshInstance3D and not part.name.begins_with("Scree"):
			_solid(part, 2)
	if scene.has_node("River"):
		_river(scene.get_node("River"))
	_trunks(scene.get_node("Forest"), land.tree_feet)


func _solid(surface: MeshInstance3D, layer: int) -> void:
	var body := _body(layer)
	_add(body, surface.mesh.create_trimesh_shape(), Transform3D.IDENTITY)
	surface.add_child(body)


func _body(layer: int) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	return body


func _add(body: StaticBody3D, shape: Shape3D, transform: Transform3D) -> void:
	var id := body.create_shape_owner(body)
	body.shape_owner_set_transform(id, transform)
	body.shape_owner_add_shape(id, shape)


func _river(river: Node3D) -> void:
	var hulls := {}
	for patch in river.get_children():
		if not patch is MultiMeshInstance3D or patch.visibility_range_end > 0:
			continue
		var batch: MultiMesh = patch.multimesh
		if not hulls.has(batch.mesh):
			hulls[batch.mesh] = batch.mesh.create_convex_shape(true, true)
		var body := _body(2)
		for i in batch.instance_count:
			_add(body, hulls[batch.mesh], batch.get_instance_transform(i))
		patch.add_child(body)


func _trunks(forest: Node3D, trees: PackedVector4Array) -> void:
	var shapes := {}
	var tiles := {}
	for tree in trees:
		var tile := Vector2i(floori(tree.x / 32), floori(tree.z / 32))
		if not tiles.has(tile):
			tiles[tile] = _body(2)
		var radius := maxi(1, roundi(tree.w * 40))
		if not shapes.has(radius):
			var trunk := CylinderShape3D.new()
			trunk.radius = radius / 40.0
			trunk.height = clampf(radius, 2.5, 12)
			shapes[radius] = trunk
		var shape: CylinderShape3D = shapes[radius]
		var center := Vector3(tree.x, tree.y + shape.height * 0.5 - 0.25, tree.z)
		_add(tiles[tile], shape, Transform3D(Basis.IDENTITY, center))
	for body: StaticBody3D in tiles.values():
		forest.add_child(body)
