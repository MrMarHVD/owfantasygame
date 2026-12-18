extends SceneTree
## godot --headless --fixed-fps 60 -s res://tests/humanoid_ragdoll.gd
## Exercise real partner poses, contacts, Jolt constraints and a spell death.

var _rig: Skeleton3D
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		_failed = true


func _at(bone: String) -> Vector3:
	return _rig.global_transform * _rig.get_bone_global_pose(_rig.find_bone(bone)).origin


func _bend(upper: String, lower: String, end: String) -> float:
	var middle := _at(lower)
	return rad_to_deg(_at(upper).direction_to(middle).angle_to(middle.direction_to(_at(end))))


func _run() -> void:
	for offset in [Vector3.BACK, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.ZERO]:
		await _fall(offset, 0)
	await _fall(Vector3.BACK, 12)
	quit(1 if _failed else 0)


func _fall(offset: Vector3, degrees: float) -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(30, 1, 30)
	shape.shape = box
	shape.position.y = -0.5
	ground.add_child(shape)
	ground.rotation_degrees.z = degrees
	stage.add_child(ground)
	var partner := load("res://scenes/characters/sparring_partner.tscn").instantiate() as CharacterBody3D
	stage.add_child(partner)
	var player := load("res://scenes/player/player.tscn").instantiate() as CharacterBody3D
	player.position.z = 2.45
	stage.add_child(player)
	player.set_physics_process(false)
	partner.target = player
	_rig = partner.get_node("Model/Skeleton3D")
	var rival := partner.get_node("Combatant") as Combatant
	for i in 12:
		await physics_frame
	if degrees > 0:
		rival.request_attack(&"heavy")
		for i in 25:
			await physics_frame
	var head := _at("Head")
	var sword := _rig.get_node("SwordHand/Longsword") as Node3D
	var knee := _bend("LeftUpperLeg", "LeftLowerLeg", "LeftFoot")
	var elbow := _bend("LeftUpperArm", "LeftLowerArm", "LeftHand")
	if offset == Vector3.ZERO:
		rival.sheet.stats.set_base_value(&"hp", 230.0)
		SpellRules.hit(player.combatant.sheet, rival, preload("res://data/spells/fireball.tres"))
		_check(rival.action != &"death", "Survive initial blast")
		for i in 45:
			await physics_frame
			head = _at("Head")
			if rival.action == &"death":
				break
	else:
		rival.sheet.stats.add_to_base_value(&"hp", -900)
		var move := Combatant.HEAVY if degrees > 0 else Combatant.MOVES[0]
		rival.receive_strike(player.combatant, move, offset, _at("Chest"))
	await physics_frame
	_check(rival.action == &"death" and not partner.is_physics_processing(), "Stop AI after death")
	_check(partner.get_node("CollisionShape3D").disabled, "Remove standing collision")
	_check(_at("Head").distance_to(head) < 0.02, "Preserve the animated pose at impact")
	_check(sword.get_parent() is RigidBody3D, "Release the blade")
	var max_knee := 0.0
	var max_elbow := 0.0
	var normal := ground.global_basis.y
	for i in 240:
		await physics_frame
		if i == 10 and offset != Vector3.ZERO and degrees == 0:
			_check((_at("Head") - head).dot(-offset) > 0.07, "React in the direction of the blow")
		max_knee = maxf(max_knee, absf(_bend("LeftUpperLeg", "LeftLowerLeg", "LeftFoot") - knee))
		max_elbow = maxf(max_elbow, absf(_bend("LeftUpperArm", "LeftLowerArm", "LeftHand") - elbow))
	var height := _at("Head").dot(normal)
	var hip_height := _at("Hips").dot(normal)
	print("offset=", offset, " incline=", degrees, " head=", height, " hip=", hip_height,
			" knee travel=", max_knee, " elbow travel=", max_elbow)
	_check(max_knee > 20 and max_elbow > 12, "Both arms and legs articulate during collapse")
	_check(height > 0.04 and height < 0.34 and hip_height > 0.08 and hip_height < 0.4,
			"Head and hips settle above the surface")
	_check(absf(sword.global_position.dot(normal)) < 0.12, "Dropped sword rests on ground")
	var resting := _at("Head")
	for i in 30:
		await physics_frame
	_check(resting.distance_to(_at("Head")) < 0.012, "No sustained drift after settling")
	stage.free()
