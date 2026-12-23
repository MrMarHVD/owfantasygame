extends SceneTree
## godot --headless --fixed-fps 60 -s res://tests/oreic_keys.gd

class Cells extends Node3D:
	var open := [false, false]

	func is_open(index: int) -> bool:
		return open[index]

	func unlock(index: int) -> void:
		open[index] = true


var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, description: String) -> void:
	if not ok:
		_failed = true
		push_error(description)


func _press_g() -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = KEY_G
		event.keycode = KEY_G
		event.pressed = down
		Input.parse_input_event(event)
		Input.flush_buffered_events()


func _keys(lab: Node3D, cells: Cells, site: int) -> OreicKeys:
	var keys := OreicKeys.new()
	root.add_child(keys)
	keys.setup(lab, cells, site)
	return keys


func _run() -> void:
	var player := preload("res://scenes/player/player.tscn").instantiate() as CharacterBody3D
	root.add_child(player)
	player.set_physics_process(false)
	var bag: PlayerInventory = player.get_node("Inventory").bag
	var lab := Node3D.new()
	lab.position = Vector3(700, -24, 30)
	lab.rotation.y = PI / 2
	root.add_child(lab)
	var jail := Cells.new()
	jail.position = Vector3(670, -24, 30)
	jail.rotation.y = -PI / 2
	root.add_child(jail)
	var keys := _keys(lab, jail, 101)
	var desk := lab.to_global(Vector3(3.1, 0, -1.4))
	var left := jail.to_global(Vector3(-2.2, 0, 0.55))
	var right := jail.to_global(Vector3(2.2, 0, 0.55))
	player.global_position = left
	_press_g()
	_check(not jail.is_open(0), "Lock requires a key")
	player.global_position = desk
	while bag.add("helm"):
		pass
	_press_g()
	_check(keys.has_node("CellKeys") and not bag.has_cell_keys(101), "Keep keys on the desk when full")
	bag.remove(PlayerInventory.PACK - 1)
	_press_g()
	_press_g()
	await physics_frame
	_check(bag.quantity("oreic_keys") == 1 and bag.has_cell_keys(101), "One physical key ring")
	keys.free()
	keys = _keys(lab, jail, 101)
	_check(not keys.has_node("CellKeys"), "No new keys on return")
	player.global_position = jail.to_global(Vector3(-2.2, 0, -1.3))
	_press_g()
	_check(not jail.is_open(0), "No interaction from back of door")
	player.global_position = left
	_press_g()
	_check(jail.is_open(0) and not jail.is_open(1), "Open only the near lock")
	player.global_position = right
	_press_g()
	_check(jail.is_open(1), "Ring holds both keys")
	keys.free()
	jail.open = [false, false]
	keys = _keys(lab, jail, 202)
	_press_g()
	_check(not jail.is_open(1), "Different den requires different keys")
	player.global_position = desk
	_press_g()
	_check(bag.quantity("oreic_keys") == 1 and bag.has_cell_keys(202) and bag.has_cell_keys(101),
			"Two dens share one ring when pack is full")
	player.global_position = right
	_press_g()
	_check(jail.is_open(1), "Second pair works")
	print("Oreic keys ", "failed" if _failed else "passed")
	quit(int(_failed))
