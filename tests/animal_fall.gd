extends SceneTree
## godot --headless --path . -s res://tests/animal_fall.gd
## Step the live animal controller directly so catch-up frames and terrain
## streaming cannot change the comparison between 30 Hz and 60 Hz.

var _failed := false
var _steps := 0
var _micros := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		_failed = true


func _run() -> void:
	for species in ["cattle", "horse", "sheep", "wolf"]:
		for side in [-1, 0, 1]:
			var slow := _fall(species, side, 30)
			var fast := _fall(species, side, 60)
			for i in slow.size():
				_check(slow[i].distance_to(fast[i]) < .003, species + " changed with tick rate")
	print("Mean active fall tick: ", _micros / _steps, " us")
	quit(1 if _failed else 0)


func _fall(species: String, side: int, hz: int) -> PackedVector3Array:
	var animal := load("res://scenes/characters/wild_%s.tscn" % species).instantiate() as HerdAnimal
	root.add_child(animal)
	animal.position = Vector3(-33, 0, -200) if side > 0 else Vector3(2, 0, -227)
	animal.start(animal.position, 15, animal)
	animal.rotation.y = 0.0
	animal._ground()
	var model := animal.model as AnimalModel
	var rig := model._rig
	var body := rig.find_bone("Body")
	var neck := rig.find_bone("Neck")
	var knee := rig.find_bone("ElbowL" if species == "wolf" else "KneeL")
	var hock := rig.find_bone("StifleL" if species == "wolf" else "HockL")
	if side < 0:
		animal.state = &"walk"
	elif side > 0:
		animal.state = &"sniff" if species == "wolf" else &"graze"
	animal._speed = animal.walk_speed if side < 0 else 0.0
	for frame in 78:
		model.update_pose(animal.state, 1.0 / 60, animal._speed)
	var start := rig.get_bone_pose(body)
	var neck_start := rig.get_bone_pose_rotation(neck)
	var fighter := animal.combatant
	if side == 0:
		# Lethal status tick without any incoming weapon contact.
		fighter.sheet.stats.add_to_base_value(&"hp", -fighter.sheet.get_stat(&"hp"))
	else:
		var attacker := Combatant.new()
		var move := Combatant.MOVES[0].duplicate() as MoveDef
		move.damage = fighter.sheet.get_stat(&"hp")
		fighter.has_blood = false
		fighter.receive_strike(attacker, move, Vector3.LEFT * side, animal.to_global(start.origin))
		attacker.free()
	_check(animal.state == &"death" and rig.get_bone_pose(body) == start, species + " discontinuous handoff")
	var history := PackedVector3Array()
	var peak_front := 0.0
	var peak_rear := 0.0
	var neck_turn := 0.0
	var min_muzzle := INF
	var max_twist := 0.0
	for tick in range(1, hz * 2 + 1):
		var before := Time.get_ticks_usec()
		animal._physics_process(1.0 / hz)
		_micros += Time.get_ticks_usec() - before
		_steps += 1
		var pose := rig.get_bone_pose(body)
		peak_front = maxf(peak_front, rig.get_bone_pose_rotation(knee).get_angle())
		peak_rear = maxf(peak_rear, rig.get_bone_pose_rotation(hock).get_angle())
		neck_turn = maxf(neck_turn, neck_start.angle_to(rig.get_bone_pose_rotation(neck)))
		if species == "wolf" and side > 0 and tick <= hz / 3:
			var nose := model.to_global(model.muzzle_position())
			min_muzzle = minf(min_muzzle, nose.y - WorldGen.get_height(nose.x, nose.z))
			var right := rig.get_bone_pose(neck).basis.x
			max_twist = maxf(max_twist, right.angle_to(Vector3.RIGHT))
		if species == "cattle" and side > 0 and tick == hz * 2 / 15:
			_check(peak_front > peak_rear + .08, "Cattle must shift weight before the hind legs fold")
		if tick == hz / 6:
			_check(pose.origin.y < start.origin.y - .04, species + " paused before dropping")
		if tick % (hz / 30) == 0:
			history.append(pose.origin)
			history.append(rig.get_bone_global_pose(knee).origin)
			history.append(model.head_position())
	if species == "wolf" and side > 0:
		_check(min_muzzle > .025, "Sniffing wolf buried the muzzle during collapse")
		_check(max_twist < .3, "Sniffing wolf twisted its neck across the pitch boundary")
	_check(peak_front > .75 and peak_rear > .75 and neck_turn > .12, species + " rigid limb or neck")
	var end := rig.get_bone_pose(body)
	if side != 0:
		_check(end.basis.y.x * side > .92, species + " wrong impact side")
	var head := model.to_global(model.head_position())
	var clearance := head.y - WorldGen.get_height(head.x, head.z)
	_check(clearance > .035 and clearance < .38, species + " head clearance %.3f" % clearance)
	if species == "cattle":
		var tail := rig.get_bone_global_pose(rig.find_bone("Tail"))
		var tip := rig.to_global(tail * Vector3(.084, -1.061, -.11))
		var gap := tip.y - WorldGen.get_height(tip.x, tip.z)
		_check(gap > -.01 and gap < .09, "Cow tail clearance %.3f" % gap)
	var settled := rig.get_bone_global_pose(rig.find_bone("Head"))
	animal._physics_process(.25)
	_check(not animal.is_physics_processing(), species + " still processing after settling")
	_check(settled.is_equal_approx(rig.get_bone_global_pose(rig.find_bone("Head"))), species + " drift")
	animal.free()
	return history
