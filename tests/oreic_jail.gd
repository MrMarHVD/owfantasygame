extends SceneTree
## godot --headless --fixed-fps 60 -s res://tests/oreic_jail.gd

var _failed := false
var _opened: Array[int] = []


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, msg: String) -> void:
	if not condition:
		push_error(msg)
		_failed = true


func _blocked(jail: OreicJail, start: Vector3, end: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(jail.to_global(start), jail.to_global(end), 2)
	return not jail.get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _run() -> void:
	var initial := 0
	for i in 3:
		var jail := OreicJail.new()
		jail.rotation.y = (i - 1) * PI * 0.5
		jail.position = Vector3(616, -12, -325)
		root.add_child(jail)
		var start := Time.get_ticks_usec()
		jail.build(111 if i < 2 else 112)
		var cost := Time.get_ticks_usec() - start
		var mesh := jail.get_node("Stockade").mesh as ArrayMesh
		var vertices := mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array
		var fingerprint := hash(vertices)
		if i == 0:
			initial = fingerprint
		_check((initial == fingerprint) == (i < 2), "Dressing must be seeded")
		_check(jail.find_children("*", "MeshInstance3D", true, false).size() == 3, "Jail batch budget")
		print("Stockade vertices ", vertices.size(), " build ", cost, " µs")
		_opened.clear()
		jail.opened.connect(func(index: int) -> void: _opened.append(index))
		await physics_frame
		await physics_frame
		_check(_blocked(jail, Vector3(-2, 1, -2), Vector3(2, 1, -2)), "Cells must not connect")
		_check(not _blocked(jail, Vector3(-4, 1, 0), Vector3(4, 1, 0)), "Approach must stay clear")
		for door in 2:
			var x := -2.2 if door == 0 else 2.2
			var across := Vector3(x, 1.2, 0)
			_check(not jail.is_open(door), "Cell began unlocked")
			_check(_blocked(jail, across, across + Vector3.FORWARD * 2), "Missing gate blocker")
			jail.unlock(door)
			jail.unlock(door)
			_check(jail.is_open(door), "Key did not unlock gate")
			for frame in 18:
				await physics_frame
			_check(_blocked(jail, across, across + Vector3.FORWARD * 2), "Blocker dropped during animation")
			_check(_opened.size() == door, "Captive started too early")
			for frame in 45:
				await physics_frame
			_check(_opened.size() == door + 1 and _opened[door] == door, "Release event out of sequence")
			for direction: int in [-1, 0, 1]:
				var foot := across + Vector3.RIGHT * direction * 0.78
				_check(not _blocked(jail, foot, foot + Vector3.FORWARD * 2), "Insufficient gate clearance")
		_check(_blocked(jail, Vector3(0.8, 1, 0), Vector3(0.8, 1, -2)), "Fixed bars must stay solid")
		jail.free()
	quit(int(_failed))
