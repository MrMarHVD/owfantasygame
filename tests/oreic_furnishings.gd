extends SceneTree
## godot --headless --fixed-fps 60 -s res://tests/oreic_furnishings.gd
## Exercise both sides of a door in a rotated room with two visitors.

const KINDS := [&"hall", &"mess", &"archive", &"armory", &"quarters", &"lab", &"jail"]
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		_failed = true


func _run() -> void:
	var finish := OreicFurnishings.material()
	_check(finish.shader != CityPaint.material().shader, "Keep den weathering separate from town")
	_check(finish.shader.get_shader_uniform_list().size() >= 3, "The surface shader must compile")
	for kind: StringName in KINDS:
		var reference := 0
		for i in 3:
			var room := Node3D.new()
			root.add_child(room)
			room.rotation.y = PI / 2
			room.position = Vector3(19, -10, -5)
			var start := Time.get_ticks_usec()
			OreicFurnishings.build(room, 613 + (i >> 1), kind, kind != &"hall")
			var took := Time.get_ticks_usec() - start
			var batch := room.get_node("OreicFurnishings") as MeshInstance3D
			_check(batch.material_override == finish and batch.mesh.get_surface_count() == 1, "Single shared finish")
			var arrays := batch.mesh.surface_get_arrays(0)
			var fingerprint := hash(arrays[Mesh.ARRAY_VERTEX])
			if i == 0:
				reference = fingerprint
			else:
				_check((reference == fingerprint) == (i == 1), "Seed mismatch for " + kind)
			if i == 1:
				print(kind, " vertices ", arrays[Mesh.ARRAY_VERTEX].size(), " build ", took, " µs")
			_check(room.has_node("OreicGate") == (kind != &"hall"), "Gate selection")
			var lights := room.find_children("*", "OmniLight3D", true, false)
			_check(lights.size() == (4 if kind == &"hall" else 2), "Light count")
			await physics_frame
			await physics_frame
			for light in lights:
				if kind == &"jail":
					_check(is_equal_approx(light.position.z, 1.8), "Torches must clear the cell front")
				_check(light.is_processing(), "Visible flame should flicker")
				room.hide()
				_check(not light.is_processing(), "Hidden flame should pause")
				room.show()
			for s in [-1, 0, 1]:
				_check(not _blocked(room, Vector3(-4.4, 0.36, s), Vector3(4.4, 0.36, s)), "Lateral patrol route " + kind)
				_check(not _blocked(room, Vector3(s, 0.36, -4.4), Vector3(s, 0.36, 4.4)), "Long patrol route " + kind)
			if kind == &"lab" and i == 0:
				await _exercise_gate(room)
			room.free()
	quit(int(_failed))


func _blocked(room: Node3D, start: Vector3, end: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(room.to_global(start), room.to_global(end), 2)
	return not room.get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _visitor(room: Node3D, layer: int, z: float) -> CharacterBody3D:
	var visitor := CharacterBody3D.new()
	visitor.collision_layer = layer
	visitor.position = Vector3(0, 1, z)
	var capsule := CollisionShape3D.new()
	capsule.shape = CapsuleShape3D.new()
	visitor.add_child(capsule)
	room.add_child(visitor)
	return visitor


func _closed(room: Node3D) -> bool:
	return _blocked(room, Vector3(0, 1, 3.5), Vector3(0, 1, 6.5))


func _exercise_gate(room: Node3D) -> void:
	_check(_closed(room), "Closed gate should block")
	var npc := _visitor(room, 8, 6.5)
	for frame in 32:
		await physics_frame
	_check(not _closed(room), "Guard should open door from outside")
	var player := _visitor(room, 4, 3.6)
	await physics_frame
	await physics_frame
	npc.position.z = 1.2
	for frame in 98:
		await physics_frame
	_check(not _closed(room), "Keep threshold clear while player remains")
	player.position.z = 9.3
	for frame in 98:
		await physics_frame
	_check(_closed(room), "Restore barrier after everyone leaves")
	player.position.z = 3.2
	for frame in 32:
		await physics_frame
	_check(not _closed(room), "Reopen from inside")
