extends SceneTree
## godot --headless --path . -s res://tests/oreic_lab.gd

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failed = true
		push_error(message)


func _run() -> void:
	var first := _layout(1024)
	_check(first == _layout(1024), "Lab must regenerate from its site seed")
	_check(first != _layout(3), "Lab supplies should vary by site")
	quit(int(_failed))


func _layout(site_seed: int) -> int:
	var room := Node3D.new()
	room.position = Vector3(110, -10, -38)
	room.rotation.y = PI / 2
	root.add_child(room)
	var start := Time.get_ticks_usec()
	OreicLab.build(room, site_seed)
	var elapsed := Time.get_ticks_usec() - start
	var station := room.get_node("OreicLab")
	var bodies := station.find_children("*", "StaticBody3D", true, false)
	_check(bodies.size() == 1 and bodies[0].collision_layer == 2, "Furniture collision layer")
	var solids := station.find_children("*", "CollisionShape3D", true, false)
	_check(solids.size() == 3, "Tables and cabinet should collide")
	for part in solids:
		var extent: Vector3 = part.shape.size * 0.5
		var solid := AABB(part.position - extent, part.shape.size).grow(0.34)
		for seat in [Vector3(-2.4, 0, -2), Vector3(2.4, 0, -2), Vector3(3.6, 0, 1.5)]:
			_check(not solid.has_point(seat), "Blocked Aptyne seat")
			_check(not solid.intersects_segment(seat, Vector3(seat.x, 0, 0.3)), "Blocked route to seat")
	var meshes := station.find_children("*", "MeshInstance3D", true, false)
	_check(meshes.size() == 4, "Single batch per finish")
	var triangles := 0
	for node in meshes:
		triangles += node.mesh.surface_get_array_index_len(0) / 3
	_check(triangles < 35000, "Furniture triangle budget")
	var table := station.get_node("Apothecary") as MeshInstance3D
	_check(table.material_override == OreicFurnishings.material(), "Weathered laboratory timber")
	var points: PackedVector3Array = table.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var ledge := AABB(Vector3(2.98, 0.781, -2.675), Vector3(0.42, 0.23, 0.30))
	for point in points:
		if ledge.has_point(point):
			_check(false, "Keys need a clear space on the writing table")
			break
	var bounds := station.get_node("Apothecary").get_aabb() as AABB
	_check(bounds.position.y > -0.01 and bounds.end.y < 3.0 and bounds.position.z > -4.7, "Keep clear of cave walls")
	var seated := false
	for point in points:
		if point.is_equal_approx(Vector3(2.4, 0.48, -2.0)):
			seated = true
			break
	_check(seated, "Writing seat height")
	print("Lab ", site_seed, " built in ", elapsed, " us, ", triangles, " triangles")
	room.free()
	return hash(points)
