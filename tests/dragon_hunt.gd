extends SceneTree
## godot --headless --fixed-fps 60 -s res://tests/dragon_hunt.gd

class Explorer extends CharacterBody3D:
	var creative_mode := false

var _stage := Node3D.new()
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failed = true
		push_error(message)


func _box(point: Vector3, size: Vector3, layer: int) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.position = point
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	body.add_child(shape)
	_stage.add_child(body)
	return body


func _actor(point: Vector3, faction: StringName) -> Explorer:
	var body := Explorer.new()
	body.collision_layer = 4 if faction == &"" else 8
	body.position = point
	var shape := CollisionShape3D.new()
	shape.shape = CapsuleShape3D.new()
	shape.position.y = 1
	body.add_child(shape)
	var sheet := CharacterSheet.new()
	var fighter := Combatant.new()
	fighter.name = "Combatant"
	fighter.faction = faction
	body.add_child(sheet)
	body.add_child(fighter)
	_stage.add_child(body)
	fighter.setup(sheet)
	if faction == &"":
		body.add_to_group(&"player")
	return body


func _run() -> void:
	root.add_child(_stage)
	_box(Vector3.DOWN * 0.5, Vector3(300, 1, 300), 1)
	var dragon := RedDragon.new()
	_stage.add_child(dragon)
	var explorer := _actor(Vector3(0, 0, -20), &"")
	explorer.creative_mode = true
	var covered := _actor(Vector3(23, 0, 0), &"skeleton")
	var wall := _box(Vector3(14, 4, 0), Vector3(1, 10, 8), 2)
	await create_timer(0.4).timeout
	_check(dragon.target == null, "Creative observer and hidden enemy should be ignored")
	wall.free()
	await create_timer(0.3).timeout
	_check(dragon.target == covered, "Acquire visible skeleton")
	covered.get_node("Combatant").action = &"death"
	explorer.creative_mode = false
	await create_timer(0.3).timeout
	_check(dragon.target == explorer, "Reacquire a player behind the dragon after a death")
	await create_timer(4.0).timeout
	_check(explorer.has_node("Burning"), "Turn and burn the unaffiliated player")
	explorer.free()
	covered.free()
	dragon.free()

	dragon = RedDragon.new()
	_stage.add_child(dragon)
	var knight := _actor(Vector3(-40, 0, 89), &"knight")
	await create_timer(3.0).timeout
	_check(dragon.position.length() < 0.1 and knight.has_node("Burning"), "Strike a distant knight from rest")
	knight.free()
	dragon.free()

	dragon = RedDragon.new()
	_stage.add_child(dragon)
	knight = _actor(Vector3(0, 0, 106), &"knight")
	await create_timer(6.5).timeout
	_check(dragon.position.z > 5.0 and knight.has_node("Burning"), "Walk into range before breathing fire")
	knight.free()
	dragon.free()

	dragon = RedDragon.new()
	_stage.add_child(dragon)
	var rival := RedDragon.new()
	rival.position = Vector3(0, 0, 25)
	rival.rotation.y = PI
	_stage.add_child(rival)
	await create_timer(2.4).timeout
	_check(dragon.target == rival and rival.target == dragon, "Rival dragons can target each other")
	_check(rival.combatant.sheet.get_stat(&"hp") < RedDragon.HEALTH, "Dragon breath harms another dragon")
	rival.free()
	dragon.free()

	dragon = RedDragon.new()
	_stage.add_child(dragon)
	var animal := preload("res://scenes/characters/wild_sheep.tscn").instantiate() as HerdAnimal
	_stage.add_child(animal)
	animal.start(Vector3.ZERO, 143, dragon)
	animal.set_physics_process(false)
	animal.position = Vector3(4, 0, 2)
	var hp := animal.combatant.sheet.get_stat(&"hp")
	await create_timer(0.8).timeout
	_check(dragon.target == animal and dragon.state == &"takeoff", "Take off to attack nearby wildlife")
	var last := dragon.position
	var speed := 0.0
	var previous := dragon.rotation.y
	var turn := 0.0
	for frame in 22 * Engine.physics_ticks_per_second:
		await physics_frame
		speed = maxf(speed, last.distance_to(dragon.position) * Engine.physics_ticks_per_second)
		turn = maxf(turn, absf(angle_difference(previous, dragon.rotation.y)) * Engine.physics_ticks_per_second)
		previous = dragon.rotation.y
		last = dragon.position
	_check(animal.combatant.sheet.get_stat(&"hp") < hp, "Air pass must intersect the victim")
	_check(speed < 24 and turn < 1.8, "Bank and turn continuously through the attack")
	_check(dragon.position.y < 0.1, "Touch down after the pass")
	print("Dragon hunt peak speed ", speed, " turn ", turn)
	dragon.free()
	animal.free()

	dragon = RedDragon.new()
	dragon.start_airborne = true
	dragon.position.y = 34
	var skeleton := _actor(Vector3(0, 0, 40), &"skeleton")
	_stage.add_child(dragon)
	await create_timer(8.8).timeout
	_check(skeleton.get_node("Combatant").sheet.get_stat(&"hp") < 1000, "Airborne spawn finds a fire pass")
	_stage.free()
	await process_frame
	quit(int(_failed))
