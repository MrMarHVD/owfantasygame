extends SceneTree
## godot --headless --fixed-fps 60 -s res://tests/oreic_prisoner.gd
## A rotated jail, two prisoners, one interruption, one rescue and one death.

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(value: bool, message: String) -> void:
	if not value:
		_failed = true
		push_error(message)


func _captive(jail: Node3D, x: float, variant: int) -> OreicPrisoner:
	var actor := OreicPrisoner.new()
	actor.appearance_seed = variant
	actor.position = Vector3(x, 0, -2.35)
	jail.add_child(actor)
	return actor


func _run() -> void:
	var jail := StaticBody3D.new()
	jail.position = Vector3(230, -9, 310)
	jail.rotation.y = PI * 0.5
	root.add_child(jail)
	var floor_shape := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(30, 0.5, 30)
	floor_shape.shape = floor_box
	floor_shape.position.y = -0.25
	jail.add_child(floor_shape)
	var victim := _captive(jail, -2.2, 63)
	var survivor := _captive(jail, 2.2, 112)
	var start := victim.heart()
	_check(start.y - jail.position.y > 1.1 and start.y - jail.position.y < 1.5, "Heart anchor")
	_check(victim._skin != survivor._skin, "Prisoners must not share pallor")
	for i in 70:
		await physics_frame
	_check(start.distance_to(victim.heart()) > 0.005, "Missing cowering animation")
	var route: Array[Vector3] = [jail.to_global(Vector3(2.2, 0, 0.5)), jail.to_global(Vector3(0, 0, 3.5))]
	survivor.drain(0.4)
	survivor.cancel_drain()
	survivor.free_from_cell(route)
	var previous := victim.sheet.get_stat(&"hp")
	for i in 241:
		victim.drain(i / 240.0)
		await physics_frame
		var amount := victim.sheet.get_stat(&"hp")
		_check(amount <= previous, "Drain increased health")
		previous = amount
		if i == 84:
			_check(start.distance_to(victim.heart()) > 0.06, "No pull on chest")
			_check(survivor.position.z > -0.6, "Did not leave cell")
	_check(victim.collapsed and previous == 0.0, "Drain did not finish")
	_check(victim.get_node("Collapse")._bones.size() == 13, "Missing physical joints")
	victim.cancel_drain()
	victim.free_from_cell(route)
	for i in 190:
		await physics_frame
	var chest_height := victim.heart().y - jail.position.y
	print("Fallen heart height ", chest_height)
	_check(chest_height < 0.47 and chest_height > -0.08, "Chest failed to settle on floor")
	_check(not is_instance_valid(survivor), "Rescued prisoner never left")
	quit(int(_failed))
