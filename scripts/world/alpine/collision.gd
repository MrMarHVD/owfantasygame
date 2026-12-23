extends RefCounted
## Use the actual riverbed, walkable ledges and arch opening. Group repeated
## props spatially so a single player step tests only nearby trunks and stones.


func build(scene: Node3D, land: RefCounted) -> void:
	# Only an affected patch has to rebuild its collision after excavation.
	for patch: MeshInstance3D in scene.get_node("Ground").get_children():
		_solid(patch, 1)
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
	if layer == 1:
		if not surface.is_in_group(&"blast_ground_mesh"):
			surface.add_to_group(&"blast_ground_mesh")
		body.name = "AlpineGround"
		body.add_to_group(&"blast_managed")
	var shape := CollisionShape3D.new()
	shape.shape = surface.mesh.create_trimesh_shape()
	body.add_child(shape)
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
	var stones := preload("res://scripts/world/study_rubble.gd").new()
	stones.name = "Riverbed"
	stones.collision_layer = 2
	stones.collision_mask = 0
	river.add_child(stones)
	for patch in river.get_children():
		if not patch is MultiMeshInstance3D:
			continue
		patch.reparent(stones, false)
		if patch.visibility_range_end > 0:
			continue
		var batch: MultiMesh = patch.multimesh
		if not hulls.has(batch.mesh):
			hulls[batch.mesh] = batch.mesh.create_convex_shape(true, true)
		for i in batch.instance_count:
			var shape := CollisionShape3D.new()
			shape.shape = hulls[batch.mesh]
			shape.transform = batch.get_instance_transform(i)
			stones.add_rock(shape)


func _trunks(forest: Node3D, trees: PackedVector4Array) -> void:
	var shapes := {}
	var tiles := {}
	for tree in trees:
		var tile := Vector2i(floori(tree.x / 32), floori(tree.z / 32))
		if not tiles.has(tile):
			tiles[tile] = _body(2)
			tiles[tile].add_to_group(&"blast_managed")
			tiles[tile].set_meta(&"trunk_tile", tile)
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
