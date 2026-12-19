extends SceneTree
## godot --headless --fixed-fps 60 -s res://tests/villager_fear.gd

const State := Villager.Fear.State
const SCENE := preload("res://scenes/characters/villager.tscn")
var _failed := false
var _stage := Node3D.new()


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		_failed = true


func _box(at: Vector3, size: Vector3, layer: int) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = at
	body.collision_layer = layer
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	collider.shape = box
	body.add_child(collider)
	_stage.add_child(body)
	return body


func _run() -> void:
	root.add_child(_stage)
	var floor_body := _box(Vector3.DOWN, Vector3(48, 2, 48), 1)
	var attacker := CharacterBody3D.new()
	attacker.position = Vector3.FORWARD * 2.0
	_stage.add_child(attacker)
	var actor := SCENE.instantiate() as Villager
	_stage.add_child(actor)
	await physics_frame
	await physics_frame
	actor.combatant.attacked.emit(attacker.position, attacker)
	for frame in 60:
		await physics_frame
	_check(actor.fear.state == State.RUN and actor.position.z > 2.5, "Run away from a nearby attacker")
	_check(actor.velocity.length() > 3.0, "Flight should be faster than walking")
	actor.free()

	# A wall straight ahead requires turning a corner and approaching quietly.
	attacker.position = Vector3.FORWARD * 6.0
	var wall := _box(Vector3(0, 1, 1.5), Vector3(1.6, 2, .3), 2)
	actor = SCENE.instantiate() as Villager
	_stage.add_child(actor)
	await physics_frame
	await physics_frame
	actor.combatant.attacked.emit(attacker.position, attacker)
	var sneaked := false
	for frame in 360:
		await physics_frame
		if actor.fear.state == State.SNEAK and actor.get_real_velocity().length() > .5:
			sneaked = actor.animator.get("parameters/sneak/blend_amount") > .5 or sneaked
		if actor.fear.state == State.COWER:
			break
	_check(sneaked, "Approach cover using the sneak gait")
	_check(actor.fear.state == State.COWER and actor.position.z > 1.65, "Cower behind the wall")
	for frame in 42:
		await physics_frame
	_check(actor.get_node("CollisionShape3D").shape.height < 1.3, "Crouch below standing hit height")
	var hiding := actor.position
	attacker.position = hiding + Vector3.RIGHT * 1.2
	for frame in 100:
		await physics_frame
	_check(actor.position.distance_to(hiding) > 1, "Leave cover if the attacker rounds the corner")
	actor.free()
	wall.free()
	floor_body.free()

	# No route off a small ledge. Stay down, then get up once the threat is gone.
	_box(Vector3.DOWN, Vector3(3, 2, 3), 1)
	actor = SCENE.instantiate() as Villager
	_stage.add_child(actor)
	await physics_frame
	await physics_frame
	attacker.position = Vector3.FORWARD * 1.5
	actor.combatant.attacked.emit(attacker.position, attacker)
	for frame in 60:
		await physics_frame
	_check(actor.fear.state == State.COWER and actor.position.length() < .1, "Cower when cornered")
	attacker.free()
	for frame in 840:
		await physics_frame
	_check(actor.is_on_floor() and actor.fear.state == State.CALM, "Stay on the ledge and calm down")
	_check(actor.get_node("CollisionShape3D").shape.height > 1.79, "Stand back up")
	_stage.free()
	print("Villager fear ", "FAILED" if _failed else "passed")
	quit(int(_failed))
