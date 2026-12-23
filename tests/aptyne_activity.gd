extends SceneTree
## godot --headless -s res://tests/aptyne_activity.gd
## Exercise the den poses relative to a rotated chair, with live rig sockets.

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, reason: String) -> void:
	if not ok:
		_failed = true
		push_error(reason)


func _run() -> void:
	var actor := Aptyne.new()
	root.add_child(actor)
	actor.set_physics_process(false)
	actor.position = Vector3(-42, 2, 13)
	actor.rotation.y = 1.92
	var palm := actor.model.get_node("Arm_R/Palm") as Node3D
	var robe := actor.model.get_node("Robe/Eclipse vestments") as MeshInstance3D
	var foot := actor.model.get_node("Character/Skin") as MeshInstance3D
	for kind: StringName in [&"sit", &"write", &"alchemy"]:
		actor.activity = kind
		var previous := actor.model.position.y
		var lift := 0.0
		for i in 72:
			actor._process(1.0 / 60.0)
			lift = maxf(lift, absf(actor.model.position.y - previous))
			previous = actor.model.position.y
		_check(lift < 0.04 and previous < -0.42, "Must lower smoothly onto the seat")
		var seat: Vector2 = robe.get_instance_shader_parameter(&"cloth_seat")
		_check(seat.x == 1.0 and foot.get_instance_shader_parameter(&"cloth_seat") == seat,
				"Feet detached from the seated robe")
		if kind == &"sit":
			_check(actor.to_local(palm.global_position).distance_to(Vector3(-0.13, 0.694, 0.316)) < 0.01,
					"Hands should rest in the lap")
		else:
			_check_work(actor, palm, kind)
		actor.activity = &""
		for i in 45:
			actor._process(1.0 / 60.0)
		_check(actor.model.position.y > 0.1, "Did not resume hovering")
		await process_frame
		_check(not actor.has_node("Quill") and not actor.has_node("Pestle"), "Tool leaked after work")
	actor.free()
	if not _failed:
		print("Seated Aptyne, writing and alchemy passed")
	quit(int(_failed))


func _check_work(actor: Aptyne, hand: Node3D, kind: StringName) -> void:
	var writing := kind == &"write"
	var tool := actor.get_node("Quill" if writing else "Pestle") as Node3D
	var low := Vector3.INF
	var high := -Vector3.INF
	var slip := 0.0
	for i in 360:
		actor._process(1.0 / 60.0)
		var grip := tool.to_global(Vector3.UP * (0.11 if writing else 0.17))
		slip = maxf(slip, hand.global_position.distance_to(grip))
		low = low.min(tool.position)
		high = high.max(tool.position)
	_check(slip < 0.001, "Implement slipped through hand")
	if writing:
		_check(low.y > 0.789 and low.y < 0.795 and high.y > 0.82 and high.x - low.x > 0.14
				and low.z > 0.48 and high.z < 0.60, "Nib must trace the paper and lift between lines")
	else:
		_check(low.y < 0.9 and high.y > 0.95 and high.x - low.x > 0.1
				and low.z > 0.48 and high.z < 0.66, "Pestle must stir and lift above the rim")
