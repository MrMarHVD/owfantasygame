extends SceneTree
## godot --headless --path . -s res://tests/cave_rock.gd
## Touching halls, overlapping chambers and a half-cell alcove. Cast from
## inside the actual collision mesh so a flipped triangle cannot pass.

const ROOMS: Array[Rect2] = [
	Rect2(-2.5, -30, 5, 6),
	Rect2(-6, -42, 12, 12),
	Rect2(6, -38, 5, 4),
	Rect2(9, -41, 12, 10),
	Rect2(7.5, -35.5, 2, 4),
	Rect2(-21, -41, 10, 10),
	Rect2(-11, -38, 5, 4),
	Rect2(-2, -48, 4, 6),
	Rect2(-5, -58, 10, 10),
]

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, reason: String) -> void:
	if not condition:
		push_error(reason)
		_failed = true


func _run() -> void:
	var cave := Node3D.new()
	root.add_child(cave)
	var start := Time.get_ticks_usec()
	CaveRock.build(cave, 132, ROOMS, true)
	var elapsed := Time.get_ticks_usec() - start
	var shell := cave.get_node("CaveRock") as MeshInstance3D
	var faces := shell.mesh.get_faces()
	print("Cave shell, %d triangles in %d us" % [faces.size() / 3, elapsed])
	var arrays := shell.mesh.surface_get_arrays(0)
	var calcite := 0
	for i in arrays[Mesh.ARRAY_VERTEX].size():
		if arrays[Mesh.ARRAY_COLOR][i].g > 0.5:
			calcite += 1
			_check(arrays[Mesh.ARRAY_VERTEX][i].y >= -7.0, "Insufficient clearance below stalactite")
	_check(calcite > 0, "Missing dripstone")
	var repeat := Node3D.new()
	CaveRock.build(repeat, 132, ROOMS, true)
	_check(repeat.get_node("CaveRock").mesh.get_faces() == faces, "Unstable shell")
	repeat.free()
	var natural := Node3D.new()
	CaveRock.build(natural, 5132, ROOMS, false)
	_check(natural.get_node("CaveRock").mesh.get_faces() != faces, "Identical rock formations across seeds")
	natural.free()
	await physics_frame
	await physics_frame
	var space := cave.get_world_3d().direct_space_state
	var center := Vector3(0.01, -9, -36.11)
	for axis in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(center, center + axis * 24, 2))
		if axis == Vector3.BACK:
			_check(hit.is_empty(), "Entrance was sealed")
		else:
			_check(not hit.is_empty() and center.distance_to(hit.position) > 20.6, "Wall missing or dividing rooms")
	for room in ROOMS:
		for sample in [room.get_center(), room.position + Vector2.ONE * 0.5, room.end - Vector2.ONE * 0.5]:
			var point := Vector3(sample.x, -8.3, sample.y)
			var below := space.intersect_ray(PhysicsRayQueryParameters3D.create(point, point + Vector3.DOWN * 3, 1))
			var above := space.intersect_ray(PhysicsRayQueryParameters3D.create(point, point + Vector3.UP * 3, 2))
			_check(not below.is_empty() and is_equal_approx(below.position.y, -10.0), "Missing flat ground")
			_check(not above.is_empty() and above.position.y > -7.0, "Missing or low roof")
	cave.free()
	quit(int(_failed))
